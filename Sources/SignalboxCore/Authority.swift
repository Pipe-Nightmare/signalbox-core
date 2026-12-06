import Foundation

/// All times belong to the worker's supplied local monotonic clock domain.
public struct AttemptPolicy: Codable, Sendable, Equatable {
    public let heartbeatIntervalNanoseconds: UInt64
    public let staleAfterNanoseconds: UInt64
    public let unavailableAfterNanoseconds: UInt64
    public let authorizationNanoseconds: UInt64
    public init(heartbeatIntervalNanoseconds: UInt64 = 10_000_000_000,
                staleAfterNanoseconds: UInt64 = 30_000_000_000,
                unavailableAfterNanoseconds: UInt64 = 60_000_000_000,
                authorizationNanoseconds: UInt64 = 90_000_000_000) {
        self.heartbeatIntervalNanoseconds = heartbeatIntervalNanoseconds
        self.staleAfterNanoseconds = staleAfterNanoseconds
        self.unavailableAfterNanoseconds = unavailableAfterNanoseconds
        self.authorizationNanoseconds = authorizationNanoseconds
    }
    public var isValid: Bool {
        heartbeatIntervalNanoseconds > 0 && staleAfterNanoseconds >= heartbeatIntervalNanoseconds &&
            unavailableAfterNanoseconds > staleAfterNanoseconds && authorizationNanoseconds > 0
    }
}

public struct AttemptIdentity: Codable, Sendable, Hashable {
    public let run: RunIdentity
    public let partitionID: String
    public let generation: UInt64
    public init(run: RunIdentity, partitionID: String, generation: UInt64) {
        self.run = run; self.partitionID = partitionID; self.generation = generation
    }
}
public struct AttemptAssignment: Codable, Sendable, Equatable {
    public let identity: AttemptIdentity
    public let owner: QualifiedProcessIdentity
    public init(identity: AttemptIdentity, owner: QualifiedProcessIdentity) {
        self.identity = identity; self.owner = owner
    }
}
public enum AttemptAvailability: String, Codable, Sendable { case fresh, stale, unavailable }
public enum AttemptAdmission: String, Codable, Sendable { case accepting, paused, draining }
public enum AttemptOutcome: String, Codable, Sendable {
    /// Success is an authority-eligible completion marker, not validated result or gate proof.
    case succeeded, testFailed, infrastructureInconclusive, neverStarted
}
public enum AttemptPhase: String, Codable, Sendable { case assigned, running, finished }
public enum AttemptCleanup: String, Codable, Sendable { case unconfirmed, confirmed }
public enum AttemptEndReason: String, Codable, Sendable {
    case reported, authorizationExpired, workerDisconnected, controllerChanged, invalidated
}
public enum AttemptRejection: String, Codable, Sendable {
    case invalidPolicy, clockRegressed, admissionStopped, wrongController, invalidAssignment
    case duplicateAssignment, generationNotIncreasing, retryNotAllowed, workerUnavailable
    case workerQuarantined, workerBusy, unknownAttempt, staleAttempt, notActive, notRunning
    case alreadyRunning, cleanupWhileActive, wrongCleanupOwner, cleanupAlreadyConfirmed
    case invalidControllerChange
}

/// Inputs describe observations/decisions. No case performs a process or lease effect.
public enum AttemptAction: Codable, Sendable, Equatable {
    case heartbeat(MachineIdentity)
    case disconnect(MachineIdentity)
    case reconcile(MachineIdentity)
    case assign(AttemptAssignment)
    case start(AttemptIdentity)
    case renew(AttemptIdentity)
    case complete(AttemptIdentity, AttemptOutcome)
    case invalidate(AttemptIdentity)
    case cleanupUnconfirmed(AttemptIdentity)
    case cleanupConfirmed(AttemptIdentity, QualifiedProcessIdentity)
    case controllerChanged(ControllerIdentity)
    case admission(AttemptAdmission)
    case tick
}
public struct AttemptEvent: Codable, Sendable, Equatable {
    public let atNanoseconds: UInt64
    public let action: AttemptAction
    public init(atNanoseconds: UInt64, action: AttemptAction) {
        self.atNanoseconds = atNanoseconds; self.action = action
    }
}
