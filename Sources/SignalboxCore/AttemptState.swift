import Foundation

public struct AttemptRecord: Codable, Sendable, Equatable {
    public let assignment: AttemptAssignment
    public let assignedAtNanoseconds: UInt64
    public internal(set) var renewedAtNanoseconds: UInt64
    public internal(set) var phase: AttemptPhase
    public internal(set) var outcome: AttemptOutcome?
    public internal(set) var endReason: AttemptEndReason?
    public internal(set) var cleanup: AttemptCleanup
    public var isActive: Bool { phase != .finished }
}
public struct AttemptWorkerState: Codable, Sendable, Equatable {
    public let machine: MachineIdentity
    public internal(set) var lastHeartbeatNanoseconds: UInt64?
    public internal(set) var connected: Bool
    public internal(set) var quarantined: Bool
    public internal(set) var availability: AttemptAvailability
}
public struct AttemptSnapshot: Codable, Sendable, Equatable {
    public let controller: ControllerIdentity
    public let atNanoseconds: UInt64
    public let admission: AttemptAdmission
    public let attempts: [AttemptRecord]
    public let workers: [AttemptWorkerState]
    public var drainComplete: Bool { admission == .draining && !attempts.contains(where: \.isActive) }
}
public struct AttemptTransition: Codable, Sendable, Equatable {
    public let event: AttemptEvent
    public let snapshot: AttemptSnapshot
    public let rejection: AttemptRejection?
}

/// Pure reducer. Services must journal before dispatch and supply actual owned-cleanup evidence.
/// Local admission tickets/deadlines are deliberately absent and cannot be cancelled here.
public struct AttemptAuthority: Sendable {
    public private(set) var controller: ControllerIdentity
    public let policy: AttemptPolicy
    private var now: UInt64 = 0
    private var admission: AttemptAdmission = .accepting
    private var attempts: [AttemptRecord] = []
    private var workers: [AttemptWorkerState] = []

    public init(controller: ControllerIdentity, policy: AttemptPolicy = AttemptPolicy()) throws {
        guard policy.isValid else { throw AttemptRejection.invalidPolicy }
        self.controller = controller; self.policy = policy
    }
    public var snapshot: AttemptSnapshot {
        AttemptSnapshot(controller: controller, atNanoseconds: now, admission: admission,
            attempts: attempts, workers: workers)
    }
    public mutating func apply(_ action: AttemptAction, clock: any MonotonicClock) -> AttemptTransition {
        apply(AttemptEvent(atNanoseconds: clock.nowNanoseconds(), action: action))
    }
    public mutating func apply(_ event: AttemptEvent) -> AttemptTransition {
        guard event.atNanoseconds >= now else {
            return AttemptTransition(event: event, snapshot: snapshot, rejection: .clockRegressed)
        }
        now = event.atNanoseconds
        // Expiration precedes renewal/completion at the exact deadline; no late revival.
        for index in attempts.indices where attempts[index].isActive &&
            now - attempts[index].renewedAtNanoseconds >= policy.authorizationNanoseconds {
            finish(index, outcome: .infrastructureInconclusive, reason: .authorizationExpired)
            quarantine(attempts[index].assignment.owner.machine)
        }
        refreshWorkers()
        let rejection = reduce(event.action)
        refreshWorkers()
        return AttemptTransition(event: event, snapshot: snapshot, rejection: rejection)
    }
    private mutating func finish(_ index: Int, outcome: AttemptOutcome, reason: AttemptEndReason) {
        attempts[index].phase = .finished; attempts[index].outcome = outcome; attempts[index].endReason = reason
    }
    private mutating func quarantine(_ machine: MachineIdentity) {
        if let index = workers.firstIndex(where: { $0.machine == machine }) { workers[index].quarantined = true }
    }
    private mutating func refreshWorkers() {
        for index in workers.indices {
            let age = workers[index].lastHeartbeatNanoseconds.map { now - $0 }
            workers[index].availability = !workers[index].connected || age == nil || age! >= policy.unavailableAfterNanoseconds
                ? .unavailable : age! >= policy.staleAfterNanoseconds ? .stale : .fresh
            if workers[index].availability == .unavailable && attempts.contains(where: {
                $0.assignment.owner.machine == workers[index].machine && $0.cleanup == .unconfirmed
            }) { workers[index].quarantined = true }
        }
    }
    private func currentIndex(_ identity: AttemptIdentity) -> Result<Int, AttemptRejection> {
        guard identity.run.controller == controller else { return .failure(.wrongController) }
        guard let index = attempts.firstIndex(where: { $0.assignment.identity == identity })
        else { return .failure(.unknownAttempt) }
        guard !attempts.contains(where: {
            $0.assignment.identity.run.runID == identity.run.runID &&
                $0.assignment.identity.partitionID == identity.partitionID &&
                $0.assignment.identity.generation > identity.generation
        }) else { return .failure(.staleAttempt) }
        return .success(index)
    }
    private mutating func reduce(_ action: AttemptAction) -> AttemptRejection? {
        switch action {
        case .tick: return nil
        case .admission(let mode): admission = mode; return nil
        case .heartbeat(let machine):
            if let index = workers.firstIndex(where: { $0.machine == machine }) {
                workers[index].lastHeartbeatNanoseconds = now; workers[index].connected = true
            } else {
                workers.append(AttemptWorkerState(machine: machine, lastHeartbeatNanoseconds: now,
                    connected: true, quarantined: false, availability: .fresh))
            }
            return nil
        case .reconcile(let machine):
            guard let index = workers.firstIndex(where: { $0.machine == machine }), workers[index].availability == .fresh
            else { return .workerUnavailable }
            guard !attempts.contains(where: { $0.assignment.owner.machine == machine && $0.cleanup == .unconfirmed })
            else { return .workerBusy }
            workers[index].quarantined = false; return nil
        case .disconnect(let machine):
            if let index = workers.firstIndex(where: { $0.machine == machine }) {
                workers[index].connected = false; workers[index].quarantined = true
            } else {
                workers.append(AttemptWorkerState(machine: machine, connected: false,
                    quarantined: true, availability: .unavailable))
            }
            for index in attempts.indices where attempts[index].isActive && attempts[index].assignment.owner.machine == machine {
                finish(index, outcome: .infrastructureInconclusive, reason: .workerDisconnected)
            }
            return nil
        case .controllerChanged(let next):
            guard next.machine == controller.machine, next.epoch > controller.epoch else { return .invalidControllerChange }
            controller = next
            for index in attempts.indices where attempts[index].isActive {
                finish(index, outcome: .infrastructureInconclusive, reason: .controllerChanged)
                quarantine(attempts[index].assignment.owner.machine)
            }
            return nil
        case .assign(let assignment):
            let id = assignment.identity
            guard admission == .accepting else { return .admissionStopped }
            guard id.run.controller == controller else { return .wrongController }
            guard !id.partitionID.isEmpty, id.generation > 0, assignment.owner.processID > 0 else { return .invalidAssignment }
            if attempts.contains(where: { $0.assignment.identity == id }) { return .duplicateAssignment }
            if let previous = attempts.last(where: {
                $0.assignment.identity.run.runID == id.run.runID && $0.assignment.identity.partitionID == id.partitionID
            }) {
                guard id.generation > previous.assignment.identity.generation else { return .generationNotIncreasing }
                guard previous.outcome == .infrastructureInconclusive || previous.outcome == .neverStarted else { return .retryNotAllowed }
            }
            guard let worker = workers.first(where: { $0.machine == assignment.owner.machine }), worker.availability == .fresh
            else { return .workerUnavailable }
            guard !worker.quarantined else { return .workerQuarantined }
            guard !attempts.contains(where: {
                $0.assignment.owner.machine == worker.machine && $0.cleanup == .unconfirmed
            }) else { return .workerBusy }
            attempts.append(AttemptRecord(assignment: assignment, assignedAtNanoseconds: now, renewedAtNanoseconds: now,
                phase: .assigned, cleanup: .unconfirmed))
            return nil
        case .cleanupConfirmed(let identity, let owner):
            // Old epochs/generations can be cleaned up, but can never regain result authority.
            guard let index = attempts.firstIndex(where: { $0.assignment.identity == identity }) else { return .unknownAttempt }
            guard attempts[index].assignment.owner == owner else { return .wrongCleanupOwner }
            guard !attempts[index].isActive else { return .cleanupWhileActive }
            guard attempts[index].cleanup != .confirmed else { return .cleanupAlreadyConfirmed }
            attempts[index].cleanup = .confirmed
            if !attempts.contains(where: { $0.assignment.owner.machine == owner.machine && $0.cleanup == .unconfirmed }),
               let worker = workers.firstIndex(where: { $0.machine == owner.machine }) {
                workers[worker].quarantined = false
            }
            return nil
        case .cleanupUnconfirmed(let identity):
            guard let index = attempts.firstIndex(where: { $0.assignment.identity == identity }) else { return .unknownAttempt }
            guard attempts[index].cleanup != .confirmed else { return .cleanupAlreadyConfirmed }
            quarantine(attempts[index].assignment.owner.machine); return nil
        case .start(let identity), .renew(let identity), .complete(let identity, _), .invalidate(let identity):
            let index: Int
            switch currentIndex(identity) {
            case .failure(let error): return error
            case .success(let value): index = value
            }
            guard attempts[index].isActive else { return .notActive }
            switch action {
            case .start:
                guard attempts[index].phase == .assigned else { return .alreadyRunning }
                attempts[index].phase = .running
            case .renew: attempts[index].renewedAtNanoseconds = now
            case .complete(_, let outcome):
                if outcome == .succeeded || outcome == .testFailed {
                    guard attempts[index].phase == .running else { return .notRunning }
                }
                if outcome == .neverStarted && attempts[index].phase != .assigned { return .alreadyRunning }
                finish(index, outcome: outcome, reason: .reported)
            case .invalidate:
                finish(index, outcome: .infrastructureInconclusive, reason: .invalidated)
                quarantine(attempts[index].assignment.owner.machine)
            default: break
            }
            return nil
        }
    }
}
extension AttemptRejection: Error {}

public struct AttemptFixture: Codable, Sendable, Equatable {
    public let version: Int
    public let controller: ControllerIdentity
    public let policy: AttemptPolicy
    public let events: [AttemptEvent]
    public init(version: Int = 1, controller: ControllerIdentity, policy: AttemptPolicy = AttemptPolicy(), events: [AttemptEvent]) {
        self.version = version; self.controller = controller; self.policy = policy; self.events = events
    }
}
public struct AttemptTranscript: Codable, Sendable, Equatable {
    public let version: Int
    public let mode: String
    public let provenance: FixtureProvenance
    public let timeline: [AttemptTransition]
    public let snapshot: AttemptSnapshot?
    public let issue: FixtureIssue?
    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}
extension FixtureEnvironment {
    public func replayAttempts(_ url: URL) -> AttemptTranscript {
        func transcript(_ timeline: [AttemptTransition] = [], _ snapshot: AttemptSnapshot? = nil,
                        _ issue: FixtureIssue? = nil) -> AttemptTranscript {
            AttemptTranscript(version: 1, mode: "attempt-fixture",
                provenance: FixtureProvenance(kind: "fixture", path: url.standardizedFileURL.path),
                timeline: timeline, snapshot: snapshot, issue: issue)
        }
        let data: Data
        do { data = try reader.read(url) } catch { return transcript([], nil, .unreadable) }
        let fixture: AttemptFixture
        do { fixture = try JSONDecoder().decode(AttemptFixture.self, from: data) }
        catch { return transcript([], nil, .malformed) }
        guard fixture.version == 1 else { return transcript([], nil, .unsupportedVersion) }
        guard fixture.events.allSatisfy({ $0.atNanoseconds <= clock.nowNanoseconds() })
        else { return transcript([], nil, .clockBeforeObservation) }
        var authority: AttemptAuthority
        do { authority = try AttemptAuthority(controller: fixture.controller, policy: fixture.policy) }
        catch { return transcript([], nil, .malformed) }
        let timeline = fixture.events.map { authority.apply($0) }
        _ = authority.apply(.tick, clock: clock)
        return transcript(timeline, authority.snapshot)
    }
}
