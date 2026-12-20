import Foundation
import Testing
@testable import SignalboxCore

private let machineA = MachineIdentity(installationID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
private let machineB = MachineIdentity(installationID: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!)
private let generationA = UUID(uuidString: "10000000-0000-0000-0000-000000000001")!
private let generationB = UUID(uuidString: "10000000-0000-0000-0000-000000000002")!
private let generationC = UUID(uuidString: "10000000-0000-0000-0000-000000000003")!
private let sourceA = SourceIdentity(machine: machineA, localSourceID: "leases")
private let sourceB = SourceIdentity(machine: machineB, localSourceID: "leases")
private let fixturePath = URL(fileURLWithPath: "/supplied/snapshots.json")

private func values(_ label: String = "known") -> SnapshotValues {
    SnapshotValues(jobs: ["job": .unknown(knownLabel: label)], resources: ["slot":
        ResourceObservation(identity: ResourceIdentity(machine: machineA, poolKind: "ios", localResourceID: "1"), jobKey: "job")])
}
private func event(_ sequence: UInt64, kind: SnapshotEventKind = .full,
                   generation: UUID = generationA, source: SourceIdentity = sourceA,
                   received: UInt64 = 100, observed: UInt64? = 9_000_000_000_000,
                   payload: SnapshotValues = values(), removedJobs: [String] = [],
                   removedResources: [String] = []) -> SnapshotEvent {
    SnapshotEvent(source: source, generation: generation, sequence: sequence,
        observedAtNanoseconds: observed, receivedAtNanoseconds: received, kind: kind,
        values: payload, removedJobs: removedJobs, removedResources: removedResources)
}
private func snapshot(_ reducer: SourceSnapshotReducer, now: UInt64 = 125) -> SourceSnapshot {
    reducer.snapshot(clock: FixedMonotonicClock(nanoseconds: now))
}
private func envelope() -> RunEnvelope {
    let repository = RepositoryIdentity(key: "signalbox-core")
    let item = WorkItemReference(identity: WorkItemIdentity(repository: repository, sourceRevision: "abc",
        kind: "slice", id: "S-02"), title: "A source identifies its exact job")
    let second = WorkItemReference(identity: WorkItemIdentity(repository: repository, sourceRevision: "abc",
        kind: "bug", id: "B-01"), title: "Preserve the second readable title")
    return RunEnvelope(identity: RunIdentity(controller: ControllerIdentity(machine: machineA,
        instanceID: generationA, epoch: 2), runID: generationB), repository: repository,
        branch: "feature", submittedCommit: "submitted", candidateCommit: "candidate", candidateTree: "tree",
        batchMembers: [BatchMember(repository: repository, branch: "feature", submittedCommit: "submitted",
            workItems: [item, second]), BatchMember(repository: repository)], gate: "verify", plan: "all",
        configuration: "Debug", stage: "testing", partitionID: "unit", attemptGeneration: 3)
}

@Test func identitySnapshotScopesRepeatedIdentifiersAndProcessStarts() throws {
    let processes = [
        QualifiedProcessIdentity(machine: machineA, bootGeneration: generationA, processID: 42, startNanoseconds: 1),
        QualifiedProcessIdentity(machine: machineB, bootGeneration: generationA, processID: 42, startNanoseconds: 1),
        QualifiedProcessIdentity(machine: machineA, bootGeneration: generationB, processID: 42, startNanoseconds: 1),
        QualifiedProcessIdentity(machine: machineA, bootGeneration: generationA, processID: 42, startNanoseconds: 2)]
    #expect(Set(processes).count == 4)
    let resources = [ResourceIdentity(machine: machineA, poolKind: "ios", localResourceID: "1"),
        ResourceIdentity(machine: machineB, poolKind: "ios", localResourceID: "1"),
        ResourceIdentity(machine: machineA, poolKind: "build", localResourceID: "1")]
    #expect(Set(resources).count == 3)
    let items = [WorkItemIdentity(repository: RepositoryIdentity(key: "core"), sourceRevision: "a", kind: "slice", id: "S-02"),
        WorkItemIdentity(repository: RepositoryIdentity(key: "control"), sourceRevision: "a", kind: "slice", id: "S-02"),
        WorkItemIdentity(repository: RepositoryIdentity(key: "core"), sourceRevision: "b", kind: "slice", id: "S-02")]
    #expect(Set(items).count == 3)
    #expect(sourceA != sourceB)
    #expect(try JSONDecoder().decode([QualifiedProcessIdentity].self, from: JSONEncoder().encode(processes)) == processes)
    let run = envelope().identity
    #expect(run != RunIdentity(controller: ControllerIdentity(machine: machineA, instanceID: generationA, epoch: 3), runID: run.runID))
    #expect(run != RunIdentity(controller: ControllerIdentity(machine: machineB, instanceID: generationA, epoch: 2), runID: run.runID))
}

@Test func identitySnapshotRetainsEnvelopeTitlesAndLinkEvidence() throws {
    let supplied = envelope()
    let explicit = JobCorrelation.explicit(supplied)
    let inferred = JobCorrelation.inferred(supplied)
    let unknown = JobCorrelation.unknown(knownLabel: "legacy runner")
    #expect(explicit != inferred)
    #expect(inferred != unknown)
    #expect(supplied.batchMembers[0].workItems.map(\.title) == ["A source identifies its exact job", "Preserve the second readable title"])
    #expect(supplied.batchMembers[1].workItems.isEmpty)
    #expect(supplied.batchMembers[1].branch == nil)
    #expect(supplied.batchMembers[1].submittedCommit == nil)
    let minimal = RunEnvelope(identity: supplied.identity, repository: supplied.repository)
    #expect(minimal.branch == nil && minimal.candidateTree == nil && minimal.stage == nil)
    #expect(minimal.plan == nil && minimal.partitionID == nil && minimal.attemptGeneration == nil)
    #expect(minimal.batchMembers.isEmpty)
    for value in [explicit, inferred, unknown] {
        #expect(try JSONDecoder().decode(JobCorrelation.self, from: JSONEncoder().encode(value)) == value)
    }
    let unknownJSON = String(decoding: try JSONEncoder().encode(unknown), as: UTF8.self)
    #expect(!unknownJSON.contains("runID") && !unknownJSON.contains("S-"))
    #expect(try JSONDecoder().decode(RunEnvelope.self, from: JSONEncoder().encode(supplied)) == supplied)
}

@Test func identitySnapshotInitialDeltaRequiresFullAndSourcesRemainIndependent() {
    var reducer = SourceSnapshotReducer(source: sourceA)
    #expect(snapshot(reducer).status == .unknown)
    #expect(snapshot(reducer).ageNanoseconds == nil)
    reducer.apply(event(1, source: sourceB))
    #expect(snapshot(reducer).values.jobs.isEmpty)
    reducer.apply(event(1, kind: .delta))
    #expect(snapshot(reducer).snapshotRequired)
    #expect(snapshot(reducer).sequence == nil)
    reducer.apply(event(1))
    #expect(snapshot(reducer).status == .current)
    #expect(!snapshot(reducer).snapshotRequired)
    #expect(snapshot(reducer).ageNanoseconds == 25)
    // Remote time is intentionally far ahead of local receipt, and is never subtracted.
    #expect(snapshot(reducer).observedAtNanoseconds == 9_000_000_000_000)
}

@Test func identitySnapshotPartialDeltaMergesAndExplicitRemovalIsRequired() {
    var reducer = SourceSnapshotReducer(source: sourceA)
    reducer.apply(event(1))
    reducer.apply(event(2, kind: .delta, received: 110, observed: 1,
        payload: SnapshotValues(jobs: ["second": .unknown(knownLabel: "second title")]),
        removedJobs: ["nonexistent"], removedResources: ["nonexistent"]))
    let merged = snapshot(reducer)
    #expect(merged.values.jobs.count == 2 && merged.values.resources.count == 1)
    #expect(merged.observedAtNanoseconds == 1) // Decreasing remote clocks do not order observations.
    #expect(merged.ageNanoseconds == 15)
    reducer.apply(event(3, kind: .delta, received: 111, payload: values("changed")))
    #expect(snapshot(reducer).values.jobs["job"] == .unknown(knownLabel: "changed"))
    #expect(snapshot(reducer).values.resources["slot"] == values().resources["slot"])
    reducer.apply(event(4, kind: .delta, received: 112, payload: SnapshotValues(),
        removedJobs: ["job", "second"], removedResources: ["slot"]))
    #expect(snapshot(reducer).status == .empty)
    reducer.apply(event(5, received: 113))
    reducer.apply(event(6, received: 114, payload: SnapshotValues()))
    #expect(snapshot(reducer).status == .empty)
    #expect(snapshot(reducer).sequence == 6)
}

@Test(arguments: [UInt64(1), 2, 4])
func identitySnapshotRepeatedLateAndDroppedDeltaPreserveLastValues(badSequence: UInt64) {
    var reducer = SourceSnapshotReducer(source: sourceA)
    reducer.apply(event(2))
    reducer.apply(event(badSequence, kind: .delta, received: 110, payload: values("must not replace")))
    #expect(snapshot(reducer).values == values())
    #expect(snapshot(reducer).sequence == 2)
    #expect(snapshot(reducer).receivedAtNanoseconds == 100)
    #expect(snapshot(reducer).snapshotRequired)
    #expect(snapshot(reducer).status == .unknown)
    reducer.apply(event(3, kind: .delta, received: 111, payload: values("still blocked")))
    #expect(snapshot(reducer).values == values())
    reducer.apply(event(5, received: 112, payload: values("recovered")))
    #expect(snapshot(reducer).values == values("recovered"))
    #expect(!snapshot(reducer).snapshotRequired)
}

@Test func identitySnapshotFullMustCoverPreviouslySeenGap() {
    var reducer = SourceSnapshotReducer(source: sourceA)
    reducer.apply(event(1))
    reducer.apply(event(4, kind: .delta, received: 110))
    reducer.apply(event(3, received: 111, payload: values("old full")))
    #expect(snapshot(reducer).issue == .outOfOrder)
    #expect(snapshot(reducer).values == values())
    reducer.apply(event(4, received: 112, payload: values("healed")))
    #expect(snapshot(reducer).values == values("healed"))
    #expect(!snapshot(reducer).snapshotRequired)
}

@Test func identitySnapshotGenerationChangeRequiresNewFullAndRejectsRetiredGeneration() {
    var reducer = SourceSnapshotReducer(source: sourceA)
    reducer.apply(event(10))
    reducer.apply(event(1, kind: .delta, generation: generationB, received: 110))
    #expect(snapshot(reducer).issue == .generationChanged)
    reducer.apply(event(11, received: 111))
    #expect(snapshot(reducer).generation == generationA)
    #expect(snapshot(reducer).snapshotRequired)
    reducer.apply(event(1, generation: generationB, received: 112, payload: values("restart")))
    #expect(snapshot(reducer).generation == generationB)
    #expect(snapshot(reducer).sequence == 1)
    reducer.apply(event(12, received: 113, payload: values("retired")))
    #expect(snapshot(reducer).values == values("restart"))
    #expect(snapshot(reducer).issue == .outOfOrder)
    reducer.apply(event(2, generation: generationB, received: 114))
    #expect(!snapshot(reducer).snapshotRequired)
}

@Test func identitySnapshotSecondRestartFullHealsPendingGeneration() {
    var reducer = SourceSnapshotReducer(source: sourceA)
    reducer.apply(event(10))
    reducer.apply(event(1, kind: .delta, generation: generationB, received: 110))
    #expect(snapshot(reducer).issue == .generationChanged)
    reducer.apply(event(1, generation: generationC, received: 111, payload: values("second restart")))
    #expect(snapshot(reducer).generation == generationC)
    #expect(snapshot(reducer).values == values("second restart"))
    #expect(!snapshot(reducer).snapshotRequired)
    #expect(snapshot(reducer).issue == nil)
    reducer.apply(event(11, received: 112, payload: values("retired")))
    #expect(snapshot(reducer).issue == .outOfOrder)
    #expect(snapshot(reducer).values == values("second restart"))
}

@Test(arguments: [false, true])
func identitySnapshotRetiresSupersededRestart(deltaBeforeFull: Bool) {
    var reducer = SourceSnapshotReducer(source: sourceA)
    reducer.apply(event(10))
    reducer.apply(event(1, kind: .delta, generation: generationB, received: 110))
    if deltaBeforeFull {
        reducer.apply(event(1, kind: .delta, generation: generationC, received: 111))
    }
    reducer.apply(event(2, generation: generationC, received: 112, payload: values("current")))
    #expect(snapshot(reducer).status == .current)
    reducer.apply(event(3, generation: generationB, received: 113, payload: values("late")))
    let late = snapshot(reducer)
    #expect(late.issue == .outOfOrder)
    #expect(late.snapshotRequired)
    #expect(late.generation == generationC)
    #expect(late.values == values("current"))
    reducer.apply(event(3, generation: generationC, received: 114))
    #expect(snapshot(reducer).status == .current)
}

@Test func identitySnapshotRejectsOldFullReceiptAndSequenceOverflow() {
    var reducer = SourceSnapshotReducer(source: sourceA)
    reducer.apply(event(UInt64.max))
    reducer.apply(event(UInt64.max, received: 110, payload: SnapshotValues()))
    #expect(snapshot(reducer).issue == .outOfOrder)
    #expect(snapshot(reducer).values == values())
    reducer.apply(event(0, kind: .delta, received: 111))
    #expect(snapshot(reducer).snapshotRequired)
    reducer.apply(event(1, generation: generationB, received: 99))
    #expect(snapshot(reducer).generation == generationA)
    #expect(snapshot(reducer).issue == .outOfOrder)
}

@Test(arguments: [SnapshotEventKind.partial, .unreadable])
func identitySnapshotIncompleteReadsRetainKnownValuesAndAge(kind: SnapshotEventKind) {
    var reducer = SourceSnapshotReducer(source: sourceA)
    reducer.apply(event(1))
    reducer.apply(event(2, kind: kind, received: 110, payload: SnapshotValues()))
    let output = snapshot(reducer)
    #expect(output.values == values())
    #expect(output.ageNanoseconds == 25)
    #expect(output.sequence == 1)
    #expect(output.status == (kind == .partial ? .partial : .unavailable))
    #expect(output.snapshotRequired)
}

@Test(arguments: [(UInt64(129), SourceStatus.current), (130, .stale), (159, .stale), (160, .unavailable)])
func identitySnapshotFreshnessUsesLocalReceiptBoundaries(now: UInt64, expected: SourceStatus) {
    var reducer = SourceSnapshotReducer(source: sourceA)
    reducer.apply(event(1))
    let output = reducer.snapshot(clock: FixedMonotonicClock(nanoseconds: now),
        staleAfterNanoseconds: 30, unavailableAfterNanoseconds: 60)
    #expect(output.status == expected)
    #expect(output.values == values())
    #expect(output.ageNanoseconds == now - 100)
}

@Test func identitySnapshotRollbackAndUnknownObservationNeverInventAge() {
    var reducer = SourceSnapshotReducer(source: sourceA)
    reducer.apply(event(1, observed: nil))
    #expect(snapshot(reducer).observedAtNanoseconds == nil)
    #expect(snapshot(reducer).ageNanoseconds == 25)
    let rollback = snapshot(reducer, now: 99)
    #expect(rollback.status == .unknown)
    #expect(rollback.ageNanoseconds == nil)
    #expect(rollback.issue == .clockBeforeReceipt)
    #expect(rollback.values == values())
}

@Test func identitySnapshotUnknownEnvelopeVersionFailsClosed() {
    let known = envelope()
    let future = RunEnvelope(version: 2, identity: known.identity, repository: known.repository)
    for correlation in [JobCorrelation.explicit(future), .inferred(future)] {
        var reducer = SourceSnapshotReducer(source: sourceA)
        reducer.apply(event(1))
        reducer.apply(event(2, payload: SnapshotValues(jobs: ["job": correlation])))
        #expect(snapshot(reducer).issue == .unsupportedEnvelope)
        #expect(snapshot(reducer).values == values())
    }
}

private struct SnapshotReader: FixtureReader {
    let data: Data?
    func read(_ url: URL) throws -> Data {
        guard let data else { throw CocoaError(.fileReadNoSuchFile) }
        return data
    }
}
private actor SnapshotEffectSpy: FixtureTransport, ArtifactExecutor {
    private(set) var calls = 0
    func send(_ data: Data) { calls += 1 }
    func execute(_ request: ArtifactExecutionRequest) { calls += 1 }
}
private func snapshotEnvironment(data: Data?, spy: SnapshotEffectSpy = SnapshotEffectSpy()) -> FixtureEnvironment {
    FixtureEnvironment(clock: FixedMonotonicClock(nanoseconds: 125),
        roots: FixtureRoots(fixtures: fixturePath, artifacts: fixturePath, evidence: fixturePath),
        processIdentity: ProcessIdentity(machineID: "injected", bootID: "boot", processID: 42, startNanoseconds: 1),
        transport: spy, executor: spy, reader: SnapshotReader(data: data))
}

@Test func identitySnapshotReplayIsDeterministicAndEffectFreeWithTimeline() async throws {
    let fixture = SnapshotFixture(sources: [sourceA, sourceA, sourceB], events: [event(1), event(3, kind: .delta)])
    let effects = SnapshotEffectSpy()
    let environment = snapshotEnvironment(data: try JSONEncoder().encode(fixture), spy: effects)
    let first = environment.replaySnapshots(fixturePath)
    #expect(try first.json() == environment.replaySnapshots(fixturePath).json())
    #expect(first.sources.count == 2)
    #expect(first.sources[0].snapshotRequired)
    #expect(first.sources[1].status == .unknown)
    #expect(first.timeline.count == 2)
    #expect(first.timeline[0].status == .current)
    #expect(first.timeline[1].issue == .snapshotRequired)
    #expect(first.provenance.kind == "fixture" && first.provenance.path == fixturePath.path)
    #expect(first.mode == "snapshot-fixture" && first.version == 1 && first.issue == nil)
    #expect(await effects.calls == 0)
    #expect(try JSONDecoder().decode(SnapshotTranscript.self, from: first.json()) == first)
    let implicitSource = SnapshotFixture(sources: [], events: [event(1)])
    #expect(snapshotEnvironment(data: try JSONEncoder().encode(implicitSource)).replaySnapshots(fixturePath).sources.count == 1)
}

@Test func identitySnapshotReplayInputFailuresStayExplicitUnknown() throws {
    #expect(snapshotEnvironment(data: nil).replaySnapshots(fixturePath).issue == .unreadable)
    #expect(snapshotEnvironment(data: Data("{".utf8)).replaySnapshots(fixturePath).issue == .malformed)
    let fixture = SnapshotFixture(version: 2, sources: [], events: [])
    let future = snapshotEnvironment(data: try JSONEncoder().encode(fixture)).replaySnapshots(fixturePath)
    #expect(future.issue == .unsupportedVersion && future.sources.isEmpty)
    let empty = SnapshotFixture(sources: [], events: [])
    let result = snapshotEnvironment(data: try JSONEncoder().encode(empty)).replaySnapshots(fixturePath)
    #expect(result.issue == nil && result.sources.isEmpty && result.timeline.isEmpty)
}
