import Foundation
import Testing
@testable import SignalboxCore

private let controllerMachine = MachineIdentity(installationID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
private let workerA = MachineIdentity(installationID: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!)
private let workerB = MachineIdentity(installationID: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!)
private let controller = ControllerIdentity(machine: controllerMachine,
    instanceID: UUID(uuidString: "00000000-0000-0000-0000-000000000004")!, epoch: 1)
private let nextController = ControllerIdentity(machine: controllerMachine,
    instanceID: UUID(uuidString: "00000000-0000-0000-0000-000000000005")!, epoch: 2)
private let runID = UUID(uuidString: "00000000-0000-0000-0000-000000000006")!
private func id(_ generation: UInt64 = 1, partition: String = "units", controller c: ControllerIdentity = controller) -> AttemptIdentity {
    AttemptIdentity(run: RunIdentity(controller: c, runID: runID), partitionID: partition, generation: generation)
}
private func owner(_ machine: MachineIdentity = workerA, pid: Int32 = 42) -> QualifiedProcessIdentity {
    QualifiedProcessIdentity(machine: machine, bootGeneration: runID, processID: pid, startNanoseconds: 1)
}
private func assignment(_ identity: AttemptIdentity = id(), _ machine: MachineIdentity = workerA) -> AttemptAssignment {
    AttemptAssignment(identity: identity, owner: owner(machine))
}
private func step(_ state: inout AttemptAuthority, _ action: AttemptAction, _ seconds: UInt64 = 0) -> AttemptTransition {
    state.apply(action, clock: FixedMonotonicClock(nanoseconds: seconds * 1_000_000_000))
}
private func ready() throws -> AttemptAuthority {
    var state = try AttemptAuthority(controller: controller)
    #expect(step(&state, .heartbeat(workerA)).rejection == nil)
    #expect(step(&state, .heartbeat(workerB)).rejection == nil)
    return state
}
private struct AttemptReader: FixtureReader {
    let data: Data?
    func read(_ url: URL) throws -> Data {
        guard let data else { throw FixtureOnlyEffects.Disabled.fixtureOnly }; return data
    }
}
private actor AttemptEffects: FixtureTransport, ArtifactExecutor {
    var calls = 0
    func send(_ data: Data) async throws { calls += 1 }
    func execute(_ request: ArtifactExecutionRequest) async throws { calls += 1 }
}
private func environment(_ data: Data?, now: UInt64 = 100_000_000_000, effects: AttemptEffects = AttemptEffects()) -> FixtureEnvironment {
    let root = URL(fileURLWithPath: "/supplied/attempts")
    return FixtureEnvironment(clock: FixedMonotonicClock(nanoseconds: now),
        roots: FixtureRoots(fixtures: root, artifacts: root, evidence: root),
        processIdentity: ProcessIdentity(machineID: "test", bootID: "test", processID: 0, startNanoseconds: 0),
        transport: effects, executor: effects, reader: AttemptReader(data: data))
}

@Suite struct AttemptStateTests {
    @Test func monotonicObservationAndAuthorizationBoundariesAreIndependent() throws {
        var state = try ready()
        #expect(state.policy.heartbeatIntervalNanoseconds == 10_000_000_000)
        #expect(step(&state, .assign(assignment())).rejection == nil)
        #expect(step(&state, .start(id())).rejection == nil)
        for (second, availability): (UInt64, AttemptAvailability) in [(10,.fresh),(29,.fresh),(30,.stale),(59,.stale),(60,.unavailable),(89,.unavailable)] {
            let snapshot = step(&state, .tick, second).snapshot
            #expect(snapshot.workers[0].availability == availability)
            #expect(snapshot.attempts[0].isActive)
        }
        let expired = step(&state, .complete(id(), .succeeded), 90)
        #expect(expired.rejection == .notActive)
        #expect(expired.snapshot.attempts[0].endReason == .authorizationExpired)
        #expect(expired.snapshot.workers[0].quarantined)
        #expect(step(&state, .renew(id()), 91).rejection == .notActive)
        #expect(step(&state, .tick, 90).rejection == .clockRegressed)
        #expect(state.snapshot.atNanoseconds == 91_000_000_000)
    }
    @Test func timelyRenewalAndCustomDurationNeverOverflow() throws {
        var state = try ready()
        _ = step(&state, .assign(assignment()))
        #expect(step(&state, .renew(id()), 89).rejection == nil)
        #expect(step(&state, .tick, 178).snapshot.attempts[0].isActive)
        #expect(step(&state, .tick, 179).snapshot.attempts[0].endReason == .authorizationExpired)
        let policy = AttemptPolicy(heartbeatIntervalNanoseconds: 1, staleAfterNanoseconds: 2,
            unavailableAfterNanoseconds: 3, authorizationNanoseconds: 4)
        state = try AttemptAuthority(controller: controller, policy: policy)
        _ = state.apply(AttemptEvent(atNanoseconds: UInt64.max - 4, action: .heartbeat(workerA)))
        _ = state.apply(AttemptEvent(atNanoseconds: UInt64.max - 4, action: .assign(assignment())))
        #expect(state.apply(.tick, clock: FixedMonotonicClock(nanoseconds: UInt64.max - 1)).snapshot.attempts[0].isActive)
        #expect(state.apply(.tick, clock: FixedMonotonicClock(nanoseconds: UInt64.max)).snapshot.attempts[0].endReason == .authorizationExpired)
        for invalid in [AttemptPolicy(heartbeatIntervalNanoseconds: 0), AttemptPolicy(staleAfterNanoseconds: 1),
                        AttemptPolicy(unavailableAfterNanoseconds: 30_000_000_000), AttemptPolicy(authorizationNanoseconds: 0)] {
            #expect(throws: AttemptRejection.invalidPolicy) { try AttemptAuthority(controller: controller, policy: invalid) }
        }
    }
    @Test func generationsFenceDuplicateAndDelayedCompletion() throws {
        var state = try ready()
        _ = step(&state, .assign(assignment()))
        #expect(step(&state, .assign(assignment())).rejection == .duplicateAssignment)
        #expect(step(&state, .assign(assignment(id(2), workerB))).rejection == .retryNotAllowed)
        _ = step(&state, .invalidate(id()))
        #expect(step(&state, .assign(assignment(id(3), workerB))).rejection == nil)
        #expect(step(&state, .assign(assignment(id(2), workerA))).rejection == .generationNotIncreasing)
        #expect(step(&state, .complete(id(), .succeeded)).rejection == .staleAttempt)
        #expect(step(&state, .renew(id())).rejection == .staleAttempt)
        #expect(step(&state, .start(id(3))).rejection == nil)
        #expect(step(&state, .complete(id(3), .succeeded)).rejection == nil)
        #expect(state.snapshot.attempts[0].outcome == .infrastructureInconclusive)
        #expect(state.snapshot.attempts[1].outcome == .succeeded)
        #expect(step(&state, .assign(assignment(id(4)))).rejection == .retryNotAllowed)
    }
    @Test func epochSwitchFencesOldMessagesButAllowsOwnedCleanup() throws {
        var state = try ready()
        _ = step(&state, .assign(assignment()))
        #expect(step(&state, .controllerChanged(controller)).rejection == .invalidControllerChange)
        let foreign = ControllerIdentity(machine: workerB, instanceID: runID, epoch: 9)
        #expect(step(&state, .controllerChanged(foreign)).rejection == .invalidControllerChange)
        #expect(step(&state, .controllerChanged(nextController)).rejection == nil)
        #expect(state.snapshot.attempts[0].endReason == .controllerChanged)
        #expect(step(&state, .complete(id(), .succeeded)).rejection == .wrongController)
        #expect(step(&state, .renew(id())).rejection == .wrongController)
        #expect(step(&state, .assign(assignment())).rejection == .wrongController)
        #expect(step(&state, .assign(assignment(id(2, controller: nextController), workerB))).rejection == nil)
        #expect(step(&state, .cleanupConfirmed(id(), owner())).rejection == nil)
    }
    @Test func pauseAndDrainPreserveWorkWithoutAnyLocalTicketDeadline() throws {
        var state = try ready()
        _ = step(&state, .assign(assignment()))
        _ = step(&state, .start(id()))
        _ = step(&state, .admission(.paused))
        #expect(step(&state, .assign(assignment(id(partition: "other"), workerB))).rejection == .admissionStopped)
        #expect(state.snapshot.attempts[0].isActive)
        #expect(step(&state, .renew(id()), 80).rejection == nil)
        #expect(step(&state, .admission(.draining), 80).snapshot.drainComplete == false)
        #expect(step(&state, .assign(assignment(id(partition: "other"), workerB)), 80).rejection == .admissionStopped)
        #expect(step(&state, .complete(id(), .succeeded), 100).snapshot.drainComplete)
        #expect(step(&state, .tick, 100_000).snapshot.attempts[0].outcome == .succeeded)
        _ = step(&state, .admission(.accepting), 100_000)
        #expect(!state.snapshot.drainComplete)
    }
    @Test func disconnectRequiresExactConfirmedCleanupAndFreshReconciliation() throws {
        var state = try ready()
        _ = step(&state, .assign(assignment()))
        #expect(step(&state, .cleanupConfirmed(id(), owner())).rejection == .cleanupWhileActive)
        _ = step(&state, .disconnect(workerA), 10)
        #expect(state.snapshot.attempts[0].endReason == .workerDisconnected)
        _ = step(&state, .heartbeat(workerA), 10)
        #expect(step(&state, .assign(assignment(id(2))), 10).rejection == .workerQuarantined)
        #expect(step(&state, .reconcile(workerA), 10).rejection == .workerBusy)
        #expect(step(&state, .cleanupUnconfirmed(id()), 10).rejection == nil)
        for wrong in [owner(workerB), owner(pid: 99), QualifiedProcessIdentity(machine: workerA, bootGeneration: controller.instanceID, processID: 42, startNanoseconds: 1),
                      QualifiedProcessIdentity(machine: workerA, bootGeneration: runID, processID: 42, startNanoseconds: 2)] {
            #expect(step(&state, .cleanupConfirmed(id(), wrong), 10).rejection == .wrongCleanupOwner)
        }
        #expect(step(&state, .cleanupConfirmed(id(), owner()), 10).rejection == nil)
        #expect(step(&state, .cleanupConfirmed(id(), owner()), 10).rejection == .cleanupAlreadyConfirmed)
        #expect(step(&state, .cleanupUnconfirmed(id()), 10).rejection == .cleanupAlreadyConfirmed)
        #expect(step(&state, .assign(assignment(id(2))), 10).rejection == nil)
        _ = step(&state, .complete(id(2), .neverStarted), 10)
        _ = step(&state, .cleanupConfirmed(id(2), owner()), 10)
        _ = step(&state, .disconnect(workerA), 10)
        #expect(step(&state, .reconcile(workerA), 10).rejection == .workerUnavailable)
        _ = step(&state, .heartbeat(workerA), 10)
        #expect(step(&state, .reconcile(workerA), 10).rejection == nil)
        #expect(!state.snapshot.workers[0].quarantined)
        _ = step(&state, .disconnect(controllerMachine), 10)
        #expect(state.snapshot.workers.last?.availability == .unavailable)
    }
    @Test func failuresStayFailuresAndUnrelatedCompletionSurvivesLoss() throws {
        var state = try ready()
        _ = step(&state, .assign(assignment()))
        _ = step(&state, .start(id()))
        _ = step(&state, .complete(id(), .testFailed))
        #expect(step(&state, .assign(assignment(id(2), workerB))).rejection == .retryNotAllowed)
        let other = id(partition: "other")
        _ = step(&state, .assign(assignment(other, workerB)))
        _ = step(&state, .start(other))
        _ = step(&state, .complete(other, .succeeded))
        let preserved = state.snapshot.attempts[1]
        _ = step(&state, .disconnect(workerA))
        #expect(state.snapshot.attempts[0].outcome == .testFailed)
        #expect(state.snapshot.attempts[1] == preserved)
        #expect(step(&state, .complete(other, .succeeded)).rejection == .notActive)
    }
    @Test func rejectedTransitionsCannotInventWorkOrCompletion() throws {
        var state = try ready()
        #expect(step(&state, .start(id())).rejection == .unknownAttempt)
        #expect(step(&state, .cleanupUnconfirmed(id())).rejection == .unknownAttempt)
        #expect(step(&state, .cleanupConfirmed(id(), owner())).rejection == .unknownAttempt)
        #expect(step(&state, .reconcile(controllerMachine)).rejection == .workerUnavailable)
        #expect(step(&state, .assign(assignment(id(0)))).rejection == .invalidAssignment)
        #expect(step(&state, .assign(assignment(id(partition: "")))).rejection == .invalidAssignment)
        #expect(step(&state, .assign(AttemptAssignment(identity: id(), owner: owner(pid: 0)))).rejection == .invalidAssignment)
        #expect(step(&state, .assign(assignment(id(), controllerMachine))).rejection == .workerUnavailable)
        _ = step(&state, .assign(assignment()))
        #expect(step(&state, .assign(assignment(id(partition: "other")))).rejection == .workerBusy)
        #expect(step(&state, .complete(id(), .succeeded)).rejection == .notRunning)
        #expect(step(&state, .complete(id(), .testFailed)).rejection == .notRunning)
        _ = step(&state, .start(id()))
        #expect(step(&state, .start(id())).rejection == .alreadyRunning)
        #expect(step(&state, .complete(id(), .neverStarted)).rejection == .alreadyRunning)
        _ = step(&state, .complete(id(), .infrastructureInconclusive))
        #expect(step(&state, .assign(assignment(id(2), workerB))).rejection == nil)
        _ = step(&state, .complete(id(2), .neverStarted))
        _ = step(&state, .cleanupConfirmed(id(2), owner(workerB)))
        #expect(step(&state, .assign(assignment(id(3), workerB))).rejection == nil)
    }
    @Test func fixtureHistoryIsDeterministicAndEffectFree() async throws {
        let events: [AttemptEvent] = [.init(atNanoseconds: 0, action: .heartbeat(workerA)),
            .init(atNanoseconds: 0, action: .assign(assignment())), .init(atNanoseconds: 1, action: .start(id())),
            .init(atNanoseconds: 90_000_000_000, action: .tick),
            .init(atNanoseconds: 89_000_000_000, action: .complete(id(), .succeeded))]
        let data = try JSONEncoder().encode(AttemptFixture(controller: controller, events: events))
        let effects = AttemptEffects(), url = URL(fileURLWithPath: "/supplied/attempts/input.json")
        let env = environment(data, effects: effects), transcript = env.replayAttempts(url)
        #expect(transcript.issue == nil)
        #expect(transcript.timeline[0].snapshot.attempts.isEmpty)
        #expect(transcript.timeline[1].snapshot.attempts[0].phase == .assigned)
        #expect(transcript.timeline[2].snapshot.attempts[0].phase == .running)
        #expect(transcript.timeline[3].snapshot.attempts[0].endReason == .authorizationExpired)
        #expect(transcript.timeline[4].rejection == .clockRegressed)
        #expect(transcript.snapshot?.atNanoseconds == 100_000_000_000)
        #expect(try transcript.json() == env.replayAttempts(url).json())
        #expect(transcript.provenance.path == url.path)
        #expect(await effects.calls == 0)
        #expect(environment(nil).replayAttempts(url).issue == .unreadable)
        #expect(environment(Data("invalid".utf8)).replayAttempts(url).issue == .malformed)
        #expect(environment(data, now: 1).replayAttempts(url).issue == .clockBeforeObservation)
        let unknown = try JSONEncoder().encode(AttemptFixture(version: 2, controller: controller, events: []))
        #expect(environment(unknown).replayAttempts(url).issue == .unsupportedVersion)
        let invalid = try JSONEncoder().encode(AttemptFixture(controller: controller, policy: AttemptPolicy(authorizationNanoseconds: 0), events: []))
        #expect(environment(invalid).replayAttempts(url).issue == .malformed)
        let empty = try JSONEncoder().encode(AttemptFixture(controller: controller, events: []))
        #expect(environment(empty).replayAttempts(url).snapshot?.attempts.isEmpty == true)
    }
}
