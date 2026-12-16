import Foundation

public struct ProtocolVersion: Codable, Sendable, Equatable {
    public let major: UInt16
    public let minor: UInt16
    public init(major: UInt16 = 1, minor: UInt16 = 0) { self.major = major; self.minor = minor }
}

public struct AttemptReference: Codable, Sendable, Equatable {
    public let run: RunIdentity
    public let partitionID: String
    public let generation: UInt64
    public init(run: RunIdentity, partitionID: String, generation: UInt64) {
        self.run = run; self.partitionID = partitionID; self.generation = generation
    }
}

public struct PartitionCommand: Codable, Sendable, Equatable {
    public let attempt: AttemptReference
    /// Opaque immutable artifact reference, never a path, build recipe or command line.
    public let artifactID: String
    public init(attempt: AttemptReference, artifactID: String) {
        self.attempt = attempt; self.artifactID = artifactID
    }
}

/// A closed vocabulary. These values describe requests; decoding performs no effect.
public enum ControlOperation: Codable, Sendable, Equatable {
    case capabilities(WorkerCapabilities)
    case heartbeat(sequence: UInt64)
    case requestSnapshot(SourceIdentity)
    case executePartition(PartitionCommand)
    case cancelAttempt(AttemptReference)
    case pause, drain
    case readinessContext(ReadinessContext)
    case readinessSnapshot(ReadinessSnapshot)
    case admissionRequest(AdmissionRequest)
    case admissionResponse(AdmissionResponse)
    case presentController(ControllerIdentity)
    case renewAttempt(AttemptIdentity, sequence: UInt64)
    case invalidateAttempt(AttemptIdentity)
    case productOffer(ProductOffer)
    case productAcknowledgement(ProductAcknowledgement)
    case unitOrder(UnitOrder)
    case evidenceOffer(EvidenceOffer)
    case evidenceAcknowledgement(EvidenceAcknowledgement)
    /// Worker → controller, minor 7 (B-04): the ordered attempt ended before any test ran.
    case attemptRefused(AttemptRefusalReport)

    public enum Kind: String, Codable, Sendable, CaseIterable {
        case capabilities, heartbeat, requestSnapshot, executePartition, cancelAttempt, pause, drain, readinessContext, readinessSnapshot, admissionRequest, admissionResponse
        case presentController, renewAttempt, invalidateAttempt
        case productOffer, productAcknowledgement, unitOrder
        case evidenceOffer, evidenceAcknowledgement
        case attemptRefused
    }
    public var kind: Kind {
        switch self {
        case .capabilities: .capabilities
        case .heartbeat: .heartbeat
        case .requestSnapshot: .requestSnapshot
        case .executePartition: .executePartition
        case .cancelAttempt: .cancelAttempt
        case .pause: .pause
        case .drain: .drain
        case .readinessContext: .readinessContext
        case .readinessSnapshot: .readinessSnapshot
        case .admissionRequest: .admissionRequest
        case .admissionResponse: .admissionResponse
        case .presentController: .presentController
        case .renewAttempt: .renewAttempt
        case .invalidateAttempt: .invalidateAttempt
        case .productOffer: .productOffer
        case .productAcknowledgement: .productAcknowledgement
        case .unitOrder: .unitOrder
        case .evidenceOffer: .evidenceOffer
        case .evidenceAcknowledgement: .evidenceAcknowledgement
        case .attemptRefused: .attemptRefused
        }
    }
}

public struct ControlFrame: Codable, Sendable, Equatable {
    public let version: ProtocolVersion
    public let requestID: UUID
    public let operation: ControlOperation
    public init(version: ProtocolVersion = ProtocolVersion(), requestID: UUID, operation: ControlOperation) {
        self.version = version; self.requestID = requestID; self.operation = operation
    }
}

public enum FrameRejection: String, Error, Codable, Sendable {
    case truncatedHeader, emptyPayload, oversized, lengthMismatch, malformed, unsupportedMajor, unsupportedMinor
}

/// One complete control frame: UInt32 big-endian byte length followed by UTF-8 JSON.
/// Stream owners must inspect the header before allocating payload storage. Artifact chunks
/// use a separate service-owned stream; they cannot occupy this bounded control channel.
public enum ControlFrameCodec {
    /// One frame may carry one product manifest at the native owners' 4 MiB metadata bound (B-03): a
    /// `productOffer` embeds the whole manifest, and a real app-hosted unit product's is about 204 KB.
    /// The extra 64 KiB is the former whole-frame bound, left for the offer's session and evidence.
    public static let maximumPayloadBytes = 4 * 1024 * 1024 + 65_536

    public static func payloadLength(header: Data) throws -> Int {
        guard header.count == 4 else { throw FrameRejection.truncatedHeader }
        let count = header.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        guard count > 0 else { throw FrameRejection.emptyPayload }
        guard count <= maximumPayloadBytes else { throw FrameRejection.oversized }
        return Int(count)
    }

    public static func encode(_ frame: ControlFrame) throws -> Data {
        guard frame.version.major == 1 else { throw FrameRejection.unsupportedMajor }
        try validateExtension(frame)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let payload = try encoder.encode(frame)
        guard payload.count <= maximumPayloadBytes else { throw FrameRejection.oversized }
        let count = UInt32(payload.count)
        return Data([UInt8(count >> 24), UInt8((count >> 16) & 255),
                     UInt8((count >> 8) & 255), UInt8(count & 255)]) + payload
    }

    public static func decode(_ bytes: Data) throws -> ControlFrame {
        guard bytes.count >= 4 else { throw FrameRejection.truncatedHeader }
        let count = try payloadLength(header: Data(bytes.prefix(4)))
        guard bytes.count - 4 == count else { throw FrameRejection.lengthMismatch }
        let payload = Data(bytes.dropFirst(4))
        let frame: ControlFrame
        do {
            frame = try JSONDecoder().decode(ControlFrame.self, from: payload)
            // Codable otherwise silently ignores unknown keys. Require the entire shape,
            // including nested payloads, to belong to the declared schema.
            let original = try JSONSerialization.jsonObject(with: payload) as? NSDictionary
            let canonical = try JSONSerialization.jsonObject(with: JSONEncoder().encode(frame)) as? NSDictionary
            guard original == canonical else { throw FrameRejection.malformed }
        } catch { throw FrameRejection.malformed }
        guard frame.version.major == 1 else { throw FrameRejection.unsupportedMajor }
        try validateExtension(frame)
        return frame
    }

    private static func validateExtension(_ frame: ControlFrame) throws {
        switch frame.operation {
        case .readinessContext, .readinessSnapshot:
            guard frame.version.minor >= 1 else { throw FrameRejection.unsupportedMinor }
        case .admissionRequest(let request):
            guard frame.version.minor >= 2 else { throw FrameRejection.unsupportedMinor }
            try request.validate()
        case .admissionResponse(let response):
            guard frame.version.minor >= 2 else { throw FrameRejection.unsupportedMinor }
            try response.validate()
        case .evidenceOffer(let offer):
            guard frame.version.minor >= 6 else { throw FrameRejection.unsupportedMinor }
            try offer.validate()
        case .evidenceAcknowledgement:
            guard frame.version.minor >= 6 else { throw FrameRejection.unsupportedMinor }
        case .attemptRefused(let report):
            guard frame.version.minor >= 7 else { throw FrameRejection.unsupportedMinor }
            try report.validate()
        case .unitOrder(let order):
            guard frame.version.minor >= 5 else { throw FrameRejection.unsupportedMinor }
            try order.validate()
        case .productOffer(let offer):
            guard frame.version.minor >= 4 else { throw FrameRejection.unsupportedMinor }
            try offer.validate()
        case .productAcknowledgement:
            guard frame.version.minor >= 4 else { throw FrameRejection.unsupportedMinor }
        case .presentController, .renewAttempt, .invalidateAttempt:
            guard frame.version.minor >= 3 else { throw FrameRejection.unsupportedMinor }
            if case .renewAttempt(_, sequence: 0) = frame.operation { throw FrameRejection.malformed }
            switch frame.operation {
            case .renewAttempt(let attempt, _), .invalidateAttempt(let attempt):
                guard attempt.generation > 0, !attempt.partitionID.isEmpty else { throw FrameRejection.malformed }
            default: break
            }
        default: break
        }
        if case .readinessSnapshot(let snapshot) = frame.operation,
           snapshot.inReplyTo != nil && snapshot.event.kind != .full { throw FrameRejection.malformed }
    }

    /// This checks a supplied controller pin, not attempt freshness or execution eligibility.
    public static func authorize(_ bytes: Data, approval: ControllerApproval,
                                 peer: PresentedController) throws -> ControlFrame {
        if let rejection = approval.rejection(for: peer) { throw rejection }
        let frame = try decode(bytes)
        // Requests carrying run authority must name the actual presented controller epoch.
        let controller: ControllerIdentity?
        switch frame.operation {
        case .executePartition(let command): controller = command.attempt.run.controller
        case .cancelAttempt(let attempt): controller = attempt.run.controller
        case .admissionRequest(let request): controller = request.binding.attempt.run.controller
        case .presentController(let identity): controller = identity
        case .evidenceOffer(let offer): controller = offer.receipt.attempt.run.controller
        case .evidenceAcknowledgement(let reply): controller = reply.session.controller
        case .attemptRefused(let report): controller = report.attempt.run.controller
        case .unitOrder(let order): controller = order.binding.attempt.run.controller
        case .productOffer(let offer): controller = offer.session.controller
        case .productAcknowledgement(let reply): controller = reply.session.controller
        case .renewAttempt(let attempt, _), .invalidateAttempt(let attempt): controller = attempt.run.controller
        default: controller = nil
        }
        if let controller, controller != peer.identity { throw TrustRejection.controllerMismatch }
        return frame
    }
}

public struct ProtocolFixtureCase: Codable, Sendable, Equatable {
    public let approval: ControllerApproval
    public let peer: PresentedController
    public let frame: Data
    public init(approval: ControllerApproval, peer: PresentedController, frame: Data) {
        self.approval = approval; self.peer = peer; self.frame = frame
    }
}

public struct ProtocolFixture: Codable, Sendable, Equatable {
    public let version: Int
    public let cases: [ProtocolFixtureCase]
    public init(version: Int = 1, cases: [ProtocolFixtureCase]) { self.version = version; self.cases = cases }
}

/// Redacted by construction: no identity, public pin, request ID, arbitrary text or raw bytes.
public struct ProtocolInspection: Codable, Sendable, Equatable {
    public let index: Int
    public let operation: ControlOperation.Kind?
    public let capabilities: WorkerCapabilities?
    public let frameRejection: FrameRejection?
    public let trustRejection: TrustRejection?
}

public struct ProtocolTranscript: Codable, Sendable, Equatable {
    public let version: Int
    public let mode: String
    public let provenance: FixtureProvenance
    public let cases: [ProtocolInspection]
    public let issue: FixtureIssue?
    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

extension FixtureEnvironment {
    public func replayProtocol(_ url: URL) -> ProtocolTranscript {
        let provenance = FixtureProvenance(kind: "fixture", path: url.standardizedFileURL.path)
        func transcript(_ cases: [ProtocolInspection] = [], issue: FixtureIssue? = nil) -> ProtocolTranscript {
            ProtocolTranscript(version: 1, mode: "protocol-fixture", provenance: provenance, cases: cases, issue: issue)
        }
        let data: Data
        do { data = try reader.read(url) } catch { return transcript(issue: .unreadable) }
        let fixture: ProtocolFixture
        do { fixture = try JSONDecoder().decode(ProtocolFixture.self, from: data) }
        catch { return transcript(issue: .malformed) }
        guard fixture.version == 1 else { return transcript(issue: .unsupportedVersion) }
        let cases = fixture.cases.enumerated().map { index, input in
            do {
                let frame = try ControlFrameCodec.authorize(input.frame, approval: input.approval, peer: input.peer)
                let capabilities: WorkerCapabilities?
                if case .capabilities(let value) = frame.operation { capabilities = value } else { capabilities = nil }
                return ProtocolInspection(index: index, operation: frame.operation.kind, capabilities: capabilities,
                    frameRejection: nil, trustRejection: nil)
            } catch let reason as TrustRejection {
                return ProtocolInspection(index: index, operation: nil, capabilities: nil,
                    frameRejection: nil, trustRejection: reason)
            } catch {
                return ProtocolInspection(index: index, operation: nil, capabilities: nil,
                    frameRejection: error as? FrameRejection ?? .malformed, trustRejection: nil)
            }
        }
        return transcript(cases)
    }
}
