import Foundation
import Testing
@testable import SignalboxCore

private let hostA = MachineIdentity(installationID: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!)
private let hostB = MachineIdentity(installationID: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!)
private let token = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
private let inspectionURL = URL(fileURLWithPath: "/supplied/presentation.json")
private func run(_ machine: MachineIdentity = hostA) -> RunIdentity {
    RunIdentity(controller: ControllerIdentity(machine: machine, instanceID: token, epoch: 1), runID: token)
}
private func resource(_ host: MachineIdentity = hostA, pool: String = "simulator", id: String = "01") -> ResourceIdentity {
    ResourceIdentity(machine: host, poolKind: pool, localResourceID: id)
}
private func envelope(_ machine: MachineIdentity = hostA, version: Int = 1,
                      stage: String? = "testing", items: [WorkItemReference] = []) -> RunEnvelope {
    RunEnvelope(version: version, identity: run(machine), repository: RepositoryIdentity(key: "core"),
        batchMembers: [BatchMember(repository: RepositoryIdentity(key: "core"), workItems: items)],
        stage: stage, partitionID: "partition-1", attemptGeneration: 2)
}
private func source(_ machine: MachineIdentity = hostA, localID: String = "leases",
                    jobs: [String: JobCorrelation] = [:], resources: [String: ResourceObservation] = [:],
                    unreadable: Bool = false, now: UInt64 = 125) -> SourceSnapshot {
    let id = SourceIdentity(machine: machine, localSourceID: localID)
    var reducer = SourceSnapshotReducer(source: id)
    reducer.apply(SnapshotEvent(source: id, generation: token, sequence: 1, receivedAtNanoseconds: 100,
        kind: .full, values: SnapshotValues(jobs: jobs, resources: resources)))
    if unreadable {
        reducer.apply(SnapshotEvent(source: id, generation: token, sequence: 2,
            receivedAtNanoseconds: 110, kind: .unreadable))
    }
    return reducer.snapshot(clock: FixedMonotonicClock(nanoseconds: now))
}
private func observed(_ host: MachineIdentity = hostA, pool: String = "simulator", job: String? = "parent") -> ResourceObservation {
    ResourceObservation(identity: resource(host, pool: pool), process: QualifiedProcessIdentity(machine: host,
        bootGeneration: token, processID: 42, startNanoseconds: 1), jobKey: job)
}
private struct PresentationReader: FixtureReader {
    let data: Data?
    func read(_ url: URL) throws -> Data {
        guard let data else { throw CocoaError(.fileReadNoSuchFile) }; return data
    }
}
private actor PresentationEffects: FixtureTransport, ArtifactExecutor {
    private(set) var calls = 0
    func send(_ data: Data) { calls += 1 }
    func execute(_ request: ArtifactExecutionRequest) { calls += 1 }
}
private func environment(_ data: Data?, now: UInt64 = 125, effects: PresentationEffects = PresentationEffects()) -> FixtureEnvironment {
    FixtureEnvironment(clock: FixedMonotonicClock(nanoseconds: now),
        roots: FixtureRoots(fixtures: inspectionURL, artifacts: inspectionURL, evidence: inspectionURL),
        processIdentity: ProcessIdentity(machineID: "fixture", bootID: "fixture", processID: 0, startNanoseconds: 0),
        transport: effects, executor: effects, reader: PresentationReader(data: data))
}

@Suite struct PresentationTests {
    @Test func nestedClaimsAndChildrenCountOneGateAndPhysicalResource() {
        let parent = envelope(), child = RunEnvelope(identity: run(), repository: parent.repository,
            stage: "testing", partitionID: "partition-2", attemptGeneration: 3)
        let a = PresentationSource(snapshot: source(jobs: ["parent": .explicit(parent), "child": .inferred(child)],
            resources: ["outer": observed(), "inner": observed(job: "child"),
                        "reservation": observed(pool: "landing-reserved")]),
            resources: ["outer": ResourceSemantics(lease: .occupied), "inner": ResourceSemantics(lease: .occupied),
                        "reservation": ResourceSemantics(kind: .logicalReservation, lease: .occupied)])
        let b = PresentationSource(snapshot: source(hostB, jobs: ["parent": .explicit(parent)],
            resources: ["outer": observed(hostB)]), resources: ["outer": ResourceSemantics(lease: .occupied)])
        let output = PresentationPolicy.project([a, b, a])
        #expect(output.logicalGateCount == 1)
        #expect(output.gates[0].jobs.count == 5)
        #expect(output.resources.count == 3 && output.knownOccupiedResourceCount == 2)
        #expect(output.resources[0].claims.count == 4)
        #expect(output.resources[0].lease == .occupied)
        #expect(output.resources[0].claims.contains { $0.job?.correlation == .inferred(child) })
        #expect(output.resources[1].lease == .unknown && !output.resources[1].hasPhysicalOccupancy)
        #expect(output.resources[2].identity.machine == hostB)
        #expect(output.resources[0].claims[0].observation.process?.processID == 42)
    }
    @Test func contradictoryAndUnannotatedClaimsNeverBecomeAvailable() {
        let value = source(resources: ["a": observed(), "b": observed(), "unknown": observed(pool: "arena")])
        let output = PresentationPolicy.project([PresentationSource(snapshot: value, resources: [
            "a": ResourceSemantics(lease: .available), "b": ResourceSemantics(lease: .occupied)])])
        #expect(output.resources[0].lease == .conflicting)
        #expect(output.resources[0].hasPhysicalOccupancy)
        #expect(output.resources[0].claims.allSatisfy { $0.job == nil })
        #expect(output.resources[1].lease == .unknown && !output.resources[1].hasPhysicalOccupancy)
    }
    @Test func unavailableSourcesRetainValuesAgeAndIndependentDeviceStates() throws {
        let snapshot = source(jobs: ["parent": .explicit(envelope())], resources: ["slot": observed()], unreadable: true)
        let devices = [DeviceObservation(resource: resource(pool: "device"), connection: .attached,
            readiness: .locked, lease: .available, blocker: "Unlock required"),
            DeviceObservation(resource: resource(hostB, pool: "device"), connection: .disconnected,
                readiness: .ready, lease: .occupied), DeviceObservation(resource: resource(pool: "other"))]
        let output = PresentationPolicy.project([PresentationSource(snapshot: snapshot,
            resources: ["slot": ResourceSemantics(lease: .occupied)], devices: devices)])
        #expect(output.sources == [snapshot] && output.sources[0].status == .unavailable)
        #expect(output.sources[0].ageNanoseconds == 25 && output.knownOccupiedResourceCount == 1)
        #expect(output.logicalGateCount == 1)
        #expect(output.devices.map(\.observation) == devices)
        #expect(output.devices[0].observation.lease == .available)
        #expect(output.devices[0].observation.readiness == .locked)
        #expect(output.devices[2].observation.readiness == .unknown)
        #expect(try JSONDecoder().decode(PresentationProjection.self, from: JSONEncoder().encode(output)) == output)
    }
    @Test func queuesRetainKindsLanesBlockersRunnerStateAndOnlyDefinedPositions() {
        let queues = [QueueObservation(kind: .merge, machine: hostA, laneID: "repository", ticketID: "branch-1", jobKey: "parent",
            repository: RepositoryIdentity(key: "core"), branch: "slice/7", ageNanoseconds: 400,
            runnerState: "push failed"),
            QueueObservation(kind: .resource, machine: hostA, laneID: "numbered", ticketID: "n1", jobKey: "absent",
                resource: resource(pool: "build"), blocker: "Held by build 01", position: 2),
            QueueObservation(kind: .resource, machine: hostA, laneID: "landing-reserved", ticketID: "l1", position: 1),
            QueueObservation(kind: .resource, machine: hostA, laneID: "device-exclusive", ticketID: "d1",
                resource: resource(pool: "device"), ageNanoseconds: 240, blocker: "Held by another gate"),
            QueueObservation(kind: .resource, machine: hostA, laneID: "arena", ticketID: "a1", position: 0),
            QueueObservation(kind: .resource, machine: hostA, laneID: "ios-ui", ticketID: "i1", position: -1)]
        let a = PresentationSource(snapshot: source(jobs: ["parent": .explicit(envelope())]), queues: queues)
        let b = PresentationSource(snapshot: source(hostB), queues: [queues[1]])
        let output = PresentationPolicy.project([a, b])
        #expect(output.queues.map(\.observation) == queues + [queues[1]])
        #expect(output.queues.map(\.position) == [nil, 2, 1, nil, nil, nil, 2])
        #expect(output.queues.map(\.invalidPosition) == [false, false, false, false, true, true, false])
        #expect(output.queues[0].job != nil && output.queues[1].job == nil)
        #expect(output.queues[1].source.machine != output.queues[6].source.machine)
        #expect(output.queues[0].observation.runnerState == "push failed")
        #expect(output.queues[6].observation.machine == hostA)
        #expect(output.gates[0].evidence.isEmpty)
    }
    @Test func testsGateLandingAndAcceptanceRemainIndependentSuppliedEvidence() {
        let assessment = ResultCompleteness(verdict: .passed, diagnostics: [], required: [], executedTests: 2, skippedTests: 0)
        let tests = GateEvidenceObservation(run: run(), tests: assessment)
        let gate = GateEvidenceObservation(run: run(), fullGateProof: PresentationProof(reference: "studio:proof"))
        let ancestry = RunnerAncestryObservation(runnerID: "runner", candidateCommit: "candidate",
            remoteCommit: "remote", isVerifiedAncestor: false, proof: PresentationProof(reference: "runner:observation"))
        let landing = GateEvidenceObservation(run: run(), remoteAncestry: ancestry)
        let acceptance = GateEvidenceObservation(run: run(), acceptance: PresentationProof(reference: "greg:review"))
        for value in [tests, gate, landing, acceptance] {
            let output = PresentationPolicy.project([PresentationSource(snapshot: source(), evidence: [value])])
            #expect(output.logicalGateCount == 1 && output.gates[0].jobs.isEmpty)
            #expect(output.gates[0].evidence[0].observation == value)
        }
        #expect(tests.fullGateProof == nil && tests.remoteAncestry == nil && tests.acceptance == nil)
        #expect(gate.tests == nil && gate.remoteAncestry == nil && gate.acceptance == nil)
        #expect(landing.tests == nil && landing.fullGateProof == nil && landing.acceptance == nil)
        #expect(acceptance.tests == nil && acceptance.fullGateProof == nil && acceptance.remoteAncestry == nil)
        let output = PresentationPolicy.project([PresentationSource(snapshot: source(), evidence: [tests, gate]),
            PresentationSource(snapshot: source(hostB), evidence: [landing, acceptance])])
        #expect(output.gates[0].evidence.map(\.observation) == [tests, gate, landing, acceptance])
        #expect(output.gates[0].evidence[2].source.machine == hostB)
        #expect(output.gates[0].evidence[2].observation.remoteAncestry?.isVerifiedAncestor == false)
    }
    @Test func emptyBatchedLongAndUnlinkedLabelsRetainFullIdentity() throws {
        let long = String(repeating: "A readable long title ", count: 40)
        let items = [WorkItemReference(identity: WorkItemIdentity(repository: RepositoryIdentity(key: "core"),
            sourceRevision: "before", kind: "slice", id: "S-07"), title: long),
            WorkItemReference(identity: WorkItemIdentity(repository: RepositoryIdentity(key: "other"),
                sourceRevision: "after", kind: "slice", id: "S-07"), title: "Other repository"),
            WorkItemReference(identity: WorkItemIdentity(repository: RepositoryIdentity(key: "core"),
                sourceRevision: "after", kind: "bug", id: "B-01"), title: nil)]
        let unsupported = SourceSnapshot(source: SourceIdentity(machine: hostA, localSourceID: "future"),
            generation: token, sequence: 1, observedAtNanoseconds: nil, receivedAtNanoseconds: 100,
            ageNanoseconds: 25, status: .unknown, snapshotRequired: true, issue: .unsupportedEnvelope,
            values: SnapshotValues(jobs: ["future": .explicit(envelope(version: 2, stage: "waiting"))]))
        let output = PresentationPolicy.project([PresentationSource(snapshot: source(jobs: [
            "batch": .explicit(envelope(items: items)), "empty": .inferred(envelope(stage: "building")),
            "legacy": .unknown(knownLabel: "Known runner label"),
            "other": .explicit(envelope(hostB, stage: "future-stage"))])),
            PresentationSource(snapshot: unsupported)])
        try #require(output.logicalGateCount == 2 && output.jobs.count == 5)
        #expect(output.jobs[0].label.primaryItem == items[0])
        #expect(output.jobs[0].label.primaryItem?.title == long)
        #expect(output.jobs[0].label.additionalItemCount == 2 && output.jobs[0].stageKey == "stage.testing")
        #expect(output.jobs[1].label.key == "job.repository" && output.jobs[1].stageKey == "stage.building")
        #expect(output.jobs[4].unsupportedEnvelope && output.jobs[4].label.key == "job.unsupported")
        #expect(output.jobs[4].stageKey == "stage.unknown")
        #expect(output.jobs[2].label.key == "job.unlinked" && output.jobs[2].label.knownLabel == "Known runner label")
        #expect(output.jobs[2].label.primaryItem == nil && output.jobs[2].stageKey == "stage.unknown")
        #expect(output.jobs[3].stageKey == "stage.unknown")
        #expect(output.gates[0].jobs.count == 2 && output.gates[1].jobs.count == 1)
        let empty = PresentationPolicy.project([])
        #expect(empty.logicalGateCount == 0 && empty.knownOccupiedResourceCount == 0 && empty.sources.isEmpty)
    }
    @Test func stagesAndRunnerLabelsSupplyNoDerivedAuthority() {
        for (stage, key) in [("testing", "stage.testing"), ("building", "stage.building"),
                             ("waiting", "stage.waiting"), ("future-stage", "stage.unknown")] {
            let output = PresentationPolicy.project([PresentationSource(snapshot: source(jobs: [
                "job": .explicit(envelope(stage: stage))]), queues: [QueueObservation(kind: .merge,
                    machine: hostB, laneID: "remote-runner", ticketID: "ticket", runnerState: "landed")])])
            #expect(output.jobs[0].stageKey == key)
            #expect(output.gates[0].evidence.isEmpty)
            #expect(output.queues[0].observation.machine == hostB)
            #expect(output.queues[0].source.machine == hostA)
        }
    }
    @Test func fixtureReplayIsVersionedDeterministicAndEffectFree() async throws {
        let fixture = PresentationFixture(sources: [PresentationSource(snapshot: source(
            jobs: ["parent": .explicit(envelope())], resources: ["slot": observed()]),
            resources: ["slot": ResourceSemantics(lease: .occupied)])])
        let effects = PresentationEffects(), input = try JSONEncoder().encode(fixture)
        let subject = environment(input, effects: effects)
        let output = subject.replayPresentation(inspectionURL)
        #expect(output.version == 1 && output.mode == "presentation-fixture" && output.issue == nil)
        #expect(output.logicalGateCount == 1 && output.knownOccupiedResourceCount == 1)
        #expect(output.provenance.kind == "fixture" && output.provenance.path == inspectionURL.path)
        #expect(output.receivedAtNanoseconds == 125)
        #expect(try output.json() == subject.replayPresentation(inspectionURL).json())
        #expect(try JSONDecoder().decode(PresentationTranscript.self, from: output.json()) == output)
        #expect(await effects.calls == 0)
    }
    @Test func fixtureFailuresRemainExplicitUncertainAndNeverIdle() throws {
        #expect(environment(nil).replayPresentation(inspectionURL).issue == .unreadable)
        #expect(environment(Data("{".utf8)).replayPresentation(inspectionURL).issue == .malformed)
        let future = PresentationFixture(version: 2, sources: [])
        #expect(environment(try JSONEncoder().encode(future)).replayPresentation(inspectionURL).issue == .unsupportedVersion)
        let fixture = PresentationFixture(sources: [PresentationSource(snapshot: source())])
        let result = environment(try JSONEncoder().encode(fixture), now: 99).replayPresentation(inspectionURL)
        #expect(result.issue == .clockBeforeObservation && result.projection.sources.isEmpty)
        let empty = environment(try JSONEncoder().encode(PresentationFixture(sources: []))).replayPresentation(inspectionURL)
        #expect(empty.issue == nil && empty.logicalGateCount == 0 && empty.projection.sources.isEmpty)
        let unknown = SourceSnapshotReducer(source: SourceIdentity(machine: hostA, localSourceID: "never-read"))
            .snapshot(clock: FixedMonotonicClock(nanoseconds: 125))
        let unknownFixture = PresentationFixture(sources: [PresentationSource(snapshot: unknown)])
        let unknownResult = environment(try JSONEncoder().encode(unknownFixture)).replayPresentation(inspectionURL)
        #expect(unknownResult.issue == nil && unknownResult.projection.sources == [unknown])
        #expect(unknownResult.projection.sources[0].status == .unknown)
        #expect(unknownResult.projection.sources[0].ageNanoseconds == nil)
        #expect(unknownResult.logicalGateCount == 0 && unknownResult.knownOccupiedResourceCount == 0)
    }
}
