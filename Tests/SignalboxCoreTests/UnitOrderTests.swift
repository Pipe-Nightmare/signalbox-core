import Foundation
import Testing
@testable import SignalboxCore

private func id(_ n: Int) -> UUID {
    UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))!
}
private let studio = MachineIdentity(installationID: id(1))
private let worker = MachineIdentity(installationID: id(2))
private let controller = ControllerIdentity(machine: studio, instanceID: id(3), epoch: 7)
private let session = ProductSession(controller: controller, presentationID: id(4), worker: worker)
private let digest = ArtifactDigest(content: Data([1]))
private let environment = ArtifactEnvironment(sdk: "simulator", architecture: "arm64",
    xcodeVersion: "27", xcodeBuild: "A", runtimeIdentifier: "iOS", runtimeBuild: "B",
    modelIdentifier: "phone", verifierVersion: "1")

private func partition(_ kind: WorkKind = .simulatorUnit, test: String = "A") -> ArtifactPartition {
    ArtifactPartition(identifier: "one", kind: kind, bundlePaths: ["Tests"], testIdentifiers: [test])
}
private let residual = ArtifactPartition(identifier: "rest", kind: .simulatorUnit, bundlePaths: ["Tests"],
    testIdentifiers: [], excludedTestIdentifiers: ["A"], isResidual: true)
private func manifest(_ part: ArtifactPartition = partition()) -> ArtifactManifest {
    ArtifactManifest(candidateTree: "tree", plan: "plan", configuration: "Debug", environment: environment,
        xctestrunPath: "run", requiredPaths: [], entries: [
            ArtifactEntry(path: "run", kind: .file, digest: digest), ArtifactEntry(path: "Tests", kind: .directory)
        ], partition: part)
}
private func binding(_ generation: UInt64 = 2, run: UUID = id(5), part: String = "one",
                     machine: MachineIdentity = worker, pool: String = "simulator") -> AdmissionBinding {
    AdmissionBinding(attempt: AttemptIdentity(run: RunIdentity(controller: controller, runID: run),
        partitionID: part, generation: generation), backendAttemptID: id(6),
        resource: ResourceIdentity(machine: machine, poolKind: pool, localResourceID: id(7).uuidString))
}
private func wire(_ operation: ControlOperation, minor: UInt16 = 5, key: UUID = id(8)) throws -> Data {
    try ControlFrameCodec.encode(ControlFrame(version: ProtocolVersion(minor: minor), requestID: key, operation: operation))
}
private struct Fixture {
    let approval: ControllerApproval
    let peer: PresentedController
    let paired: PairedAuthority
    let ack: ProductAcknowledgement
    var receiver = UnitOrderReceiver()
    var admitted = binding()
    var proof: ArtifactRemoteEvidence?
    var build = "A"
    var local = worker
    var declaration = manifest()
    var inventory = manifest().entries

    init() throws {
        let pin = try PublicKeyFingerprint(sha256: String(repeating: "a", count: 64))
        approval = .approved(ControllerPin(machine: studio, instanceID: id(3), fingerprint: pin))
        peer = PresentedController(identity: controller, fingerprint: pin)
        paired = try PairedAuthority(presentation: wire(.presentController(controller), key: id(4)),
                                     approval: approval, peer: peer)
        let evidence = try ArtifactRemoteEvidence(manifestDigest: declaration.digest(), relocationVerified: true)
        proof = evidence
        let offer = ProductOffer(session: session, manifest: declaration, evidence: evidence, byteCount: 1,
                                 packageDigest: digest)
        let transfer = try ProductTransfer(request: wire(.productOffer(offer), key: id(9)), paired: paired,
                                           worker: worker, approval: approval, peer: peer)
        ack = try transfer.acknowledgement(for: evidence.manifestDigest, source: .cacheHit)
    }

    func order(_ target: AdmissionBinding = binding(), receipt: ProductAcknowledgement? = nil,
               tree: String = "tree", plan: String = "plan", config: String = "Debug",
               part: ArtifactPartition = partition()) -> ControlOperation {
        .unitOrder(UnitOrder(binding: target, acknowledgement: receipt ?? ack,
            candidateTree: tree, plan: plan, configuration: config, partition: part))
    }

    mutating func select(_ bytes: Data) throws -> UnitOrderSelection {
        let capabilities = WorkerCapabilities(architecture: "arm64", operatingSystemVersion: "27",
            operatingSystemBuild: "C", xcodeVersion: "27", xcodeBuild: build,
            simulators: [SimulatorCapability(runtimeIdentifier: "iOS", runtimeBuild: "B", modelIdentifiers: ["phone"])],
            verifierVersion: "1", protocolVersion: ProtocolVersion(minor: 5), availableStorageBytes: 128,
            capacities: [ResourceCapacity(poolKind: "simulator", count: 1)], allowedWorkKinds: WorkKind.allCases)
        return try receiver.receive(bytes, paired: paired, worker: local, approval: approval, peer: peer,
            admitted: admitted, acknowledged: ack, manifest: declaration, inventory: inventory,
            environment: environment, evidence: proof, capabilities: capabilities)
    }
}

@Suite struct UnitOrderTests {
    @Test func closedVersionedOperation() throws {
        let f = try Fixture()
        #expect(throws: FrameRejection.unsupportedMinor) { try wire(f.order(), minor: 4) }
        let bytes = try wire(f.order())
        #expect(try ControlFrameCodec.decode(bytes).operation == f.order())
        let text = String(decoding: bytes.dropFirst(4), as: UTF8.self)
        let payload = Data(text.replacingOccurrences(of: #""binding":{"#, with: #""binding":{"owner":1,"#).utf8)
        var length = UInt32(payload.count).bigEndian
        let malformed = withUnsafeBytes(of: &length) { Data($0) } + payload
        #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(malformed) }
        #expect(throws: FrameRejection.oversized) {
            try wire(f.order(tree: String(repeating: "x", count: ControlFrameCodec.maximumPayloadBytes)))
        }
        for invalid in [f.order(binding(0)), f.order(binding(pool: "device")), f.order(binding(machine: studio)),
                        f.order(binding(part: "two")), f.order(binding(part: "rest"), part: residual),
                        f.order(part: partition(.simulatorUI)), f.order(part: partition(.localPointerUI)),
                        f.order(part: partition(.attachedPhysicalDevice))] {
            #expect(throws: FrameRejection.malformed) { try wire(invalid) }
        }
    }

    @Test func selectsOnePartitionAndKeepsResidualLocal() throws {
        var f = try Fixture()
        let plan = [manifest(), manifest(residual)]
        let changed = try wire(f.order(tree: "different"))
        var refusal: ArtifactRejection?
        do { _ = try f.select(changed) } catch let error as ArtifactRejection { refusal = error }
        #expect(refusal == .candidateMismatch)
        let selected = try f.select(wire(f.order()))
        #expect(selected.order.partition == plan[0].partition)
        let local = plan.filter { $0.partition != selected.order.partition }.map(\.partition)
        #expect(local == [residual])
        let json = try JSONSerialization.data(withJSONObject: ["provenance": "fixture",
            "selected": selected.order.partition.identifier, "local": local.map(\.identifier),
            "changedCandidate": try #require(refusal).rawValue], options: [.sortedKeys])
        print("UNIT_ORDER_DEMONSTRATION=" + String(decoding: json, as: UTF8.self))
    }

    @Test func currentReservationAndPresentationOnly() throws {
        var f = try Fixture()
        let bytes = try wire(f.order())
        let old = ControllerIdentity(machine: studio, instanceID: id(3), epoch: 6)
        #expect(throws: TrustRejection.controllerMismatch) {
            try ControlFrameCodec.authorize(bytes, approval: f.approval,
                peer: PresentedController(identity: old, fingerprint: f.peer.fingerprint))
        }
        for stale in [binding(1), binding(run: id(10))] {
            #expect(throws: UnitOrderRejection.staleBinding) { try f.select(wire(f.order(stale))) }
        }
        let stale = ProductSession(controller: controller, presentationID: id(11), worker: worker)
        for reply in [ProductAcknowledgement(session: session, inReplyTo: id(10), manifestDigest: f.ack.manifestDigest, source: .cacheHit),
                      ProductAcknowledgement(session: session, inReplyTo: id(9), manifestDigest: digest, source: .cacheHit)] {
            #expect(throws: UnitOrderRejection.wrongAcknowledgement) { try f.select(wire(f.order(receipt: reply))) }
        }
        let reply = ProductAcknowledgement(session: stale, inReplyTo: id(9), manifestDigest: f.ack.manifestDigest, source: .cacheHit)
        #expect(throws: UnitOrderRejection.wrongSession) { try f.select(wire(f.order(receipt: reply))) }
        f.local = studio
        #expect(throws: UnitOrderRejection.wrongSession) { try f.select(bytes) }
    }

    @Test func rechecksDeclarationAndWorker() throws {
        var f = try Fixture()
        #expect(throws: ArtifactRejection.planMismatch) { try f.select(wire(f.order(plan: "other"))) }
        #expect(throws: ArtifactRejection.configurationMismatch) { try f.select(wire(f.order(config: "Release"))) }
        #expect(throws: ArtifactRejection.partitionMismatch) { try f.select(wire(f.order(part: partition(test: "B")))) }
        let bytes = try wire(f.order())
        f.build = "other"
        #expect(throws: ArtifactRejection.xcodeMismatch) { try f.select(bytes) }
        f.inventory = []
        #expect(throws: ArtifactRejection.missingEntry) { try f.select(bytes) }
        f.declaration = manifest(residual)
        #expect(throws: ArtifactRejection.manifestDigestMismatch) { try f.select(bytes) }
    }

    @Test func oneKeyOneAssignment() throws {
        var f = try Fixture()
        let bytes = try wire(f.order())
        let first = try f.select(bytes)
        let retry = try f.select(bytes)
        #expect(!first.isReplay && retry.isReplay)
        #expect(first.requestID == retry.requestID && first.order == retry.order)
        #expect(throws: UnitOrderRejection.conflictingOrder) { try f.select(wire(f.order(tree: "later"))) }
        #expect(throws: UnitOrderRejection.conflictingOrder) { try f.select(wire(f.order(), key: id(15))) }
        f.proof = nil
        #expect(throws: ArtifactRejection.relocationUnverified) { try f.select(bytes) }
    }

    @Test func legacyExecutionIsNotAnOrder() throws {
        var f = try Fixture()
        let operation = ControlOperation.executePartition(PartitionCommand(attempt:
            AttemptReference(run: binding().attempt.run, partitionID: "one", generation: 2), artifactID: "legacy"))
        let bytes = try wire(operation, minor: 0)
        #expect(try ControlFrameCodec.decode(bytes).operation == operation)
        #expect(throws: UnitOrderRejection.unexpectedOperation) { try f.select(bytes) }
    }
}
