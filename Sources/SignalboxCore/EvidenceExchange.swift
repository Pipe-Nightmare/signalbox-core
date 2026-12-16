import CryptoKit
import Foundation

/// A logical stream, never a destination on the Studio's filesystem.
public struct EvidenceStream: Codable, Equatable, Sendable {
    public let path: String
    public let byteCount: UInt64
    public let digest: ArtifactDigest

    public init(path: String, byteCount: UInt64, digest: ArtifactDigest) {
        self.path = path
        self.byteCount = byteCount
        self.digest = digest
    }
}

/// Reoffer the same frame (including request ID) across reconnects.
/// The bulk channel carries the serialized result followed by the retained log.
public struct EvidenceOffer: Codable, Equatable, Sendable {
    public let orderID: UUID
    public let receipt: ResultReceipt
    public let result: EvidenceStream
    public let log: EvidenceStream

    public init(orderID: UUID, receipt: ResultReceipt, result: EvidenceStream, log: EvidenceStream) {
        self.orderID = orderID
        self.receipt = receipt
        self.result = result
        self.log = log
    }

    func validate() throws {
        guard receipt.version == 1, receipt.attempt.generation > 0,
              ArtifactPathPolicy.isDeclaredRelativePath(result.path), result.path.hasSuffix(".xcresult"),
              ArtifactPathPolicy.isDeclaredRelativePath(log.path), log.path.hasSuffix(".log"),
              result.byteCount > 0, result.byteCount <= 4 << 30, log.byteCount <= 256 << 10,
              log.byteCount > 0 || log.digest == ArtifactDigest(content: Data())
        else { throw FrameRejection.malformed }
    }
}

/// Worker → controller, in place of an evidence offer, for an ordered attempt that ended on the Worker before any
/// test ran because something on that Mac refused it: its execution adapter, or no adapter at all (B-04). Without it
/// the controller hears nothing, renews the attempt until its deadline and holds the Worker's place for it.
/// It names the refusal's category, never a path or a log. `cleanupConfirmed` is the Worker's word that nothing of
/// the attempt is left running and the lease backend took its reservation back; false means the place stays held.
public struct AttemptRefusalReport: Codable, Equatable, Sendable {
    /// The `unitOrder` frame's request identifier.
    public let orderID: UUID
    public let attempt: AttemptIdentity
    /// The Worker executor's refusal code, such as `adapter` or `adapterUnavailable`.
    public let refusal: String
    /// For an adapter refusal, the check its own refused line named, such as `owner`, `roots` or `adapter`.
    public let adapterRefusal: String?
    /// The adapter's path-free reason, such as "authority clock unavailable".
    public let detail: String?
    public let cleanupConfirmed: Bool
    public init(orderID: UUID, attempt: AttemptIdentity, refusal: String, adapterRefusal: String? = nil,
                detail: String? = nil, cleanupConfirmed: Bool) {
        self.orderID = orderID; self.attempt = attempt; self.refusal = refusal; self.adapterRefusal = adapterRefusal
        self.detail = detail; self.cleanupConfirmed = cleanupConfirmed
    }

    func validate() throws {
        func code(_ value: String) -> Bool {
            !value.isEmpty && value.count <= 64 && value.unicodeScalars.allSatisfy { $0.isASCII && CharacterSet.alphanumerics.contains($0) }
        }
        func text(_ value: String) -> Bool {
            !value.isEmpty && value.utf8.count <= 512 && !value.contains("/") &&
                value.unicodeScalars.allSatisfy { $0.isASCII && $0.value >= 0x20 && $0.value < 0x7F }
        }
        guard attempt.generation > 0, !attempt.partitionID.isEmpty, code(refusal),
              adapterRefusal.map(code) ?? true, detail.map(text) ?? true else { throw FrameRejection.malformed }
    }
}

public struct EvidenceAcknowledgement: Codable, Equatable, Sendable {
    public let session: ProductSession
    public let inReplyTo: UUID
    public let offerDigest: ArtifactDigest
    public let offset: UInt64
    public let prefixDigest: ArtifactDigest
}

public enum EvidenceRejection: String, Error, Sendable {
    case mismatch, invalidChunk, digestMismatch, fenced
}

/// Maintain one instance per order on each end. Journal the exact offer and staged
/// bytes before acknowledging. Restore by replaying those bytes, never by setting
/// an offset. The service supplies authenticated sessions and owns all file I/O.
public struct EvidenceExchange: Sendable {
    public let offer: EvidenceOffer
    public let transferID: UUID
    public private(set) var offset: UInt64 = 0
    private let offerDigest: ArtifactDigest
    private var prefix = SHA256()
    private var stream = SHA256()
    private var delivered = false
    public var totalBytes: UInt64 { offer.result.byteCount + offer.log.byteCount }

    /// Use the independently recorded order and product environment on both ends.
    public init(request: Data, orderID: UUID, order: UnitOrder, environment: ArtifactEnvironment) throws {
        let frame = try ControlFrameCodec.decode(request)
        try order.validate()
        guard case .evidenceOffer(let value) = frame.operation, value.orderID == orderID,
              value.receipt.attempt == order.binding.attempt,
              value.receipt.owner.machine == order.binding.resource.machine,
              value.receipt.manifestDigest == order.acknowledgement.manifestDigest,
              value.receipt.candidateTree == order.candidateTree, value.receipt.plan == order.plan,
              value.receipt.configuration == order.configuration, value.receipt.environment == environment,
              Set(value.receipt.bundlePaths).isSubset(of: order.partition.bundlePaths),
              value.receipt.tests.allSatisfy({ order.partition.bundlePaths.contains($0.identity.bundlePath) })
        else { throw EvidenceRejection.mismatch }
        offer = value
        transferID = frame.requestID
        offerDigest = ArtifactDigest(content: request)
    }

    private func check(_ session: ProductSession) throws {
        guard session.worker == offer.receipt.owner.machine,
              session.controller == offer.receipt.attempt.run.controller else { throw EvidenceRejection.mismatch }
    }

    /// Feed the exact bytes sent or staged. Offsets are absolute across both streams.
    /// Reject a bad chunk without advancing either hash or the verified position.
    public mutating func append(path: String, at position: UInt64, bytes: Data,
                                session: ProductSession) throws {
        try check(session)
        let raw = offset < offer.result.byteCount
        let item = raw ? offer.result : offer.log
        let end = raw ? offer.result.byteCount : totalBytes
        guard path == item.path, position == offset, !bytes.isEmpty,
              bytes.count <= ProductTransfer.maximumChunkBytes, UInt64(bytes.count) <= end - offset
        else { throw EvidenceRejection.invalidChunk }
        var next = stream
        next.update(data: bytes)
        let finished = offset + UInt64(bytes.count) == end
        if finished, try Self.digest(next) != item.digest { throw EvidenceRejection.digestMismatch }
        stream = finished ? SHA256() : next
        prefix.update(data: bytes)
        offset += UInt64(bytes.count)
    }

    private static func digest(_ hash: SHA256) throws -> ArtifactDigest {
        try ArtifactDigest(sha256: hash.finalize().map { String(format: "%02x", $0) }.joined())
    }

    private func acknowledgement(_ session: ProductSession) throws -> EvidenceAcknowledgement {
        try check(session)
        return try EvidenceAcknowledgement(session: session, inReplyTo: transferID, offerDigest: offerDigest,
                                           offset: offset, prefixDigest: Self.digest(prefix))
    }

    /// Studio: check the reoffered frame, current peer and live journal before every
    /// acknowledgement. A lost final reply may be repeated without emitting another receipt.
    /// The caller retains the delivery marker with the receipt across process restarts.
    public mutating func checkpoint(request: Data, from session: ProductSession, authority: AttemptSnapshot)
        throws -> (reply: EvidenceAcknowledgement, receipt: ResultReceipt?) {
        guard ArtifactDigest(content: request) == offerDigest else { throw EvidenceRejection.mismatch }
        let reply = try acknowledgement(session)
        let receipt = offer.receipt
        let attempt = receipt.attempt
        let records = authority.attempts.filter { $0.assignment.identity == attempt }
        guard authority.controller == session.controller, records.count == 1, let record = records.first,
              record.assignment.owner == receipt.owner,
              record.phase == .running || (record.phase == .finished && record.endReason == .reported &&
                  (record.outcome == .succeeded || record.outcome == .testFailed)),
              !authority.attempts.contains(where: {
                  let other = $0.assignment.identity
                  return other.run.runID == attempt.run.runID && other.partitionID == attempt.partitionID &&
                      (other.generation > attempt.generation || other.run.controller.epoch > attempt.run.controller.epoch)
              }) else { throw EvidenceRejection.fenced }
        guard offset == totalBytes, !delivered else { return (reply, nil) }
        delivered = true
        return (reply, receipt)
    }

    /// Worker: compare the authenticated reply with the locally replayed prefix.
    /// Only a matching totalBytes confirms delivery. No position confers a verdict.
    public func confirm(_ bytes: Data, paired: PairedAuthority, worker: MachineIdentity,
                        approval: ControllerApproval, peer: PresentedController) throws -> UInt64 {
        let frame = try ControlFrameCodec.authorize(bytes, approval: approval, peer: peer)
        try paired.checkPin(peer)
        let session = ProductSession(controller: paired.controller, presentationID: paired.presentationID, worker: worker)
        guard case .evidenceAcknowledgement(let reply) = frame.operation, reply == (try acknowledgement(session))
        else { throw EvidenceRejection.mismatch }
        return offset
    }
}
