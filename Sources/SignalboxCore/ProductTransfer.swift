import CryptoKit
import Foundation

/// The native owner supplies the presentation request ID and authenticated Worker.
public struct ProductSession: Codable, Sendable, Equatable {
    public let controller: ControllerIdentity
    public let presentationID: UUID
    public let worker: MachineIdentity

    public init(controller: ControllerIdentity, presentationID: UUID, worker: MachineIdentity) {
        self.controller = controller
        self.presentationID = presentationID
        self.worker = worker
    }
}

public struct ProductOffer: Codable, Sendable, Equatable {
    public let session: ProductSession
    public let manifest: ArtifactManifest
    public let evidence: ArtifactRemoteEvidence
    public let byteCount: UInt64
    /// Hash of the complete bulk stream, distinct from the manifest's canonical digest.
    public let packageDigest: ArtifactDigest

    public init(session: ProductSession, manifest: ArtifactManifest, evidence: ArtifactRemoteEvidence,
                byteCount: UInt64, packageDigest: ArtifactDigest) {
        self.session = session
        self.manifest = manifest
        self.evidence = evidence
        self.byteCount = byteCount
        self.packageDigest = packageDigest
    }

    func validate() throws {
        let digest = try manifest.digest()
        guard byteCount > 0, manifest.version == 1, evidence.relocationVerified,
              digest == evidence.manifestDigest,
              ArtifactEligibilityPolicy.declarationFailure(manifest, digest: digest) == nil
        else { throw FrameRejection.malformed }
    }
}

public struct ProductAcknowledgement: Codable, Sendable, Equatable {
    public enum Source: String, Codable, Sendable { case received, cacheHit }
    public let session: ProductSession
    public let inReplyTo: UUID
    public let manifestDigest: ArtifactDigest
    public let source: Source
}

public enum ProductTransferRejection: String, Error, Sendable {
    case mismatch, invalidChunk, digestMismatch, incomplete
}

/// One instance per request on each end of a dedicated authenticated bulk stream.
/// The service checks the record length before allocating, then feeds the same
/// bytes here and to its own sender or staging file. No package is buffered here.
public struct ProductTransfer: Sendable {
    public static let maximumChunkBytes = 65_536
    public let offer: ProductOffer
    public let requestID: UUID
    public private(set) var offset: UInt64 = 0
    private var hash = SHA256()
    private var failed = false

    /// Controller side. Use a fresh request ID for every offer.
    public init(request: Data, session: ProductSession) throws {
        try self.init(frame: ControlFrameCodec.decode(request), session: session)
    }

    private init(frame: ControlFrame, session: ProductSession) throws {
        guard case .productOffer(let value) = frame.operation, value.session == session
        else { throw ProductTransferRejection.mismatch }
        offer = value
        requestID = frame.requestID
    }

    /// Worker side. The session comes from the existing paired presentation, never the offer.
    public init(request: Data, paired: PairedAuthority, worker: MachineIdentity,
                approval: ControllerApproval, peer: PresentedController) throws {
        let frame = try ControlFrameCodec.authorize(request, approval: approval, peer: peer)
        try paired.checkPin(peer)
        try self.init(frame: frame, session: ProductSession(controller: paired.controller,
            presentationID: paired.presentationID, worker: worker))
    }

    public mutating func append(at position: UInt64, bytes: Data) throws {
        guard !failed, position == offset, !bytes.isEmpty, bytes.count <= Self.maximumChunkBytes,
              UInt64(bytes.count) <= offer.byteCount - offset else {
            failed = true
            throw ProductTransferRejection.invalidChunk
        }
        hash.update(data: bytes)
        offset += UInt64(bytes.count)
        if offset == offer.byteCount, hash.finalize().map({ String(format: "%02x", $0) }).joined() != offer.packageDigest.sha256 {
            failed = true
            throw ProductTransferRejection.digestMismatch
        }
    }

    /// Worker calls only after checking the actual inventory or a pinned cache entry.
    public func acknowledgement(for validatedDigest: ArtifactDigest,
                                source: ProductAcknowledgement.Source) throws -> ProductAcknowledgement {
        guard validatedDigest == offer.evidence.manifestDigest else { throw ProductTransferRejection.mismatch }
        guard !failed, offset == (source == .received ? offer.byteCount : 0)
        else { throw ProductTransferRejection.incomplete }
        return ProductAcknowledgement(session: offer.session, inReplyTo: requestID,
                                      manifestDigest: validatedDigest, source: source)
    }

    /// Controller supplies the actual authenticated session for this reply.
    /// Local stream completion alone never returns a confirmation.
    public func confirm(_ bytes: Data, from session: ProductSession) throws -> ProductAcknowledgement {
        let frame = try ControlFrameCodec.decode(bytes)
        guard session == offer.session, case .productAcknowledgement(let reply) = frame.operation,
              reply == (try acknowledgement(for: reply.manifestDigest, source: reply.source))
        else { throw ProductTransferRejection.mismatch }
        return reply
    }
}
