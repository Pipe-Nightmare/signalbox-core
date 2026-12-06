import Foundation

public enum TrustRejection: String, Error, Codable, Sendable {
    case unpaired, pendingApproval, revoked, controllerMismatch, pinMismatch, invalidFingerprint
}

/// Public SHA-256 fingerprint only. Never accepts private keys or pairing secrets.
public struct PublicKeyFingerprint: Codable, Sendable, Equatable {
    public let sha256: String
    public init(sha256: String) throws {
        guard sha256.utf8.count == 64, sha256.utf8.allSatisfy({
            (48...57).contains($0) || (97...102).contains($0)
        }) else { throw TrustRejection.invalidFingerprint }
        self.sha256 = sha256
    }
    public init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        try self.init(sha256: value)
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(sha256)
    }
}

/// A single owner pin. Epoch is deliberately excluded: restart fencing belongs to S-05.
public struct ControllerPin: Codable, Sendable, Equatable {
    public let machine: MachineIdentity
    public let instanceID: UUID
    public let fingerprint: PublicKeyFingerprint
    public init(machine: MachineIdentity, instanceID: UUID, fingerprint: PublicKeyFingerprint) {
        self.machine = machine; self.instanceID = instanceID; self.fingerprint = fingerprint
    }
}

/// Supplied by the service after cryptographic validation; a value proves no TLS handshake.
public struct PresentedController: Codable, Sendable, Equatable {
    public let identity: ControllerIdentity
    public let fingerprint: PublicKeyFingerprint
    public init(identity: ControllerIdentity, fingerprint: PublicKeyFingerprint) {
        self.identity = identity; self.fingerprint = fingerprint
    }
}

/// Only the native approval owner creates/changes this input. Core never approves a peer.
public enum ControllerApproval: Codable, Sendable, Equatable {
    case unpaired, pending, approved(ControllerPin), revoked

    public func rejection(for peer: PresentedController) -> TrustRejection? {
        switch self {
        case .unpaired: return .unpaired
        case .pending: return .pendingApproval
        case .revoked: return .revoked
        case .approved(let pin):
            guard pin.machine == peer.identity.machine, pin.instanceID == peer.identity.instanceID else {
                return .controllerMismatch
            }
            guard pin.fingerprint == peer.fingerprint else { return .pinMismatch }
            return nil
        }
    }
}
