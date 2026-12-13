import Foundation

/// One explicit selection. The frame request ID is its stable order key, including on retry.
/// No lease token, process identity or command line crosses this boundary.
public struct UnitOrder: Codable, Sendable, Equatable {
    public let binding: AdmissionBinding
    public let acknowledgement: ProductAcknowledgement
    public let candidateTree: String
    public let plan: String
    public let configuration: String
    public let partition: ArtifactPartition

    public init(binding: AdmissionBinding, acknowledgement: ProductAcknowledgement,
                candidateTree: String, plan: String, configuration: String, partition: ArtifactPartition) {
        self.binding = binding
        self.acknowledgement = acknowledgement
        self.candidateTree = candidateTree
        self.plan = plan
        self.configuration = configuration
        self.partition = partition
    }

    func validate() throws {
        let session = acknowledgement.session
        guard binding.isValid, binding.attempt.generation > 0,
              binding.resource.machine == session.worker, binding.attempt.run.controller == session.controller,
              binding.attempt.partitionID == partition.identifier,
              partition.kind == .simulatorUnit, !partition.isResidual else { throw FrameRejection.malformed }
    }
}

public enum UnitOrderRejection: String, Error, Sendable {
    case unexpectedOperation, wrongSession, staleBinding, wrongAcknowledgement, conflictingOrder
}

public struct UnitOrderSelection: Sendable, Equatable {
    public let requestID: UUID
    public let order: UnitOrder
    public let isReplay: Bool
}

/// Keep one per controller epoch across connections. Native owners journal accepted keys
/// before dispatch and retain the attempt fence across restarts. Never dispatch a replay.
/// A selection neither reserves a simulator nor extends execution authority.
public struct UnitOrderReceiver: Sendable {
    private var orders: [UUID: UnitOrder] = [:]
    private var attempts: Set<AttemptIdentity> = []

    public init() {}

    /// Supply the current local reservation, actual acknowledgement and trusted manifest
    /// independently of the incoming frame. Recheck even a retry against current evidence.
    public mutating func receive(_ bytes: Data, paired: PairedAuthority, worker: MachineIdentity,
                                 approval: ControllerApproval, peer: PresentedController,
                                 admitted: AdmissionBinding, acknowledged: ProductAcknowledgement,
                                 manifest: ArtifactManifest, inventory: [ArtifactEntry],
                                 environment: ArtifactEnvironment, evidence: ArtifactRemoteEvidence?,
                                 capabilities: WorkerCapabilities) throws -> UnitOrderSelection {
        let frame = try ControlFrameCodec.authorize(bytes, approval: approval, peer: peer)
        try paired.checkPin(peer)
        guard case .unitOrder(let order) = frame.operation else { throw UnitOrderRejection.unexpectedOperation }
        let session = ProductSession(controller: paired.controller, presentationID: paired.presentationID, worker: worker)
        guard order.acknowledgement.session == session else { throw UnitOrderRejection.wrongSession }
        guard order.binding == admitted else { throw UnitOrderRejection.staleBinding }
        guard order.acknowledgement == acknowledged else { throw UnitOrderRejection.wrongAcknowledgement }

        let previous = orders[frame.requestID]
        guard previous.map({ $0 == order }) ?? !attempts.contains(admitted.attempt) else {
            throw UnitOrderRejection.conflictingOrder
        }
        let request = ArtifactEligibilityRequest(manifestDigest: acknowledged.manifestDigest,
            candidateTree: order.candidateTree, plan: order.plan, configuration: order.configuration,
            partition: order.partition, environment: environment, location: .remote, remoteEvidence: evidence)
        let result = try ArtifactEligibilityPolicy.evaluate(manifest: manifest, inventory: inventory,
                                                            request: request, capabilities: capabilities)
        if let rejection = result.rejection { throw rejection }
        orders[frame.requestID] = order
        attempts.insert(admitted.attempt)
        return UnitOrderSelection(requestID: frame.requestID, order: order, isReplay: previous != nil)
    }
}
