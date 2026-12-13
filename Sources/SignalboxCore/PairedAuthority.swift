import Foundation

public enum PairedAuthorityRejection: Error, Sendable, Equatable {
    case unexpectedOperation, replayedRenewal
}

/// One receiver per controller epoch, retained across connections. The service owns
/// the attempt journal and authenticates the peer on every connection. A presentation
/// describes that peer; it never extends a deadline or resets replay protection.
public struct PairedAuthority: Sendable {
    public let controller: ControllerIdentity
    public private(set) var presentationID: UUID
    private let fingerprint: PublicKeyFingerprint
    private var lastRenewal: [AttemptIdentity: UInt64] = [:]

    public init(presentation: Data, approval: ControllerApproval, peer: PresentedController) throws {
        let frame = try ControlFrameCodec.authorize(presentation, approval: approval, peer: peer)
        guard case .presentController(let identity) = frame.operation else {
            throw PairedAuthorityRejection.unexpectedOperation
        }
        controller = identity
        presentationID = frame.requestID
        fingerprint = peer.fingerprint
    }

    func checkPin(_ peer: PresentedController) throws {
        guard peer.fingerprint == fingerprint else { throw TrustRejection.pinMismatch }
    }

    /// Only increasing sequences for this exact assignment can renew it. Invalidation
    /// is unconditional on sequence and is fenced by the existing reducer.
    public mutating func receive(_ bytes: Data, approval: ControllerApproval, peer: PresentedController,
                                 authority: inout AttemptAuthority, clock: any MonotonicClock) throws -> AttemptTransition {
        let frame = try ControlFrameCodec.authorize(bytes, approval: approval, peer: peer)
        guard peer.identity == controller, authority.controller == controller else {
            throw TrustRejection.controllerMismatch
        }
        try checkPin(peer)
        switch frame.operation {
        case .presentController:
            // Reconnect. Observe elapsed local time without renewing any attempt.
            presentationID = frame.requestID
            return authority.apply(.tick, clock: clock)
        case .renewAttempt(let attempt, let sequence):
            guard sequence > lastRenewal[attempt, default: 0] else {
                throw PairedAuthorityRejection.replayedRenewal
            }
            let transition = authority.apply(.renew(attempt), clock: clock)
            if transition.rejection == nil { lastRenewal[attempt] = sequence }
            return transition
        case .invalidateAttempt(let attempt):
            return authority.apply(.invalidate(attempt), clock: clock)
        default:
            throw PairedAuthorityRejection.unexpectedOperation
        }
    }
}
