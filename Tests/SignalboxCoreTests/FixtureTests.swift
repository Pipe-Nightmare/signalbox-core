import Foundation
import Testing
@testable import SignalboxCore

private enum ReadFailure: Error { case unreadable }

private struct MemoryReader: FixtureReader {
    let data: Data?
    func read(_ url: URL) throws -> Data {
        guard let data else { throw ReadFailure.unreadable }
        return data
    }
}

private actor EffectSpy: FixtureTransport, ArtifactExecutor {
    private(set) var sent: [Data] = []
    private(set) var executed: [ArtifactExecutionRequest] = []
    func send(_ data: Data) { sent.append(data) }
    func execute(_ request: ArtifactExecutionRequest) { executed.append(request) }
}

private let fixtureURL = URL(fileURLWithPath: "/supplied/fixtures/studio.json")
private let identity = ProcessIdentity(machineID: "studio-installation", bootID: "boot-1",
    processID: 42, startNanoseconds: 50)
private let roots = FixtureRoots(fixtures: fixtureURL.deletingLastPathComponent(),
    artifacts: URL(fileURLWithPath: "/supplied/artifacts"),
    evidence: URL(fileURLWithPath: "/supplied/evidence"))

private func activeFixture(observed: UInt64 = 100) -> InspectionFixture {
    InspectionFixture(observedAtNanoseconds: observed,
        resources: [FixtureResource(machine: "Studio", label: "simulator-1", jobID: "job-1")],
        jobs: [FixtureJob(id: "job-1", title: "Verify a long, human-readable job title", stage: "testing")])
}

private func environment(data: Data?, now: UInt64 = 125, effects: EffectSpy = EffectSpy()) -> FixtureEnvironment {
    FixtureEnvironment(clock: FixedMonotonicClock(nanoseconds: now), roots: roots,
        processIdentity: identity, transport: effects, executor: effects, reader: MemoryReader(data: data))
}

@Test func suppliedStudioFixtureIsStableAndTruthful() throws {
    let fixture = activeFixture()
    let data = try JSONEncoder().encode(fixture)
    let subject = environment(data: data)
    let first = subject.replay(fixtureURL)
    let second = subject.replay(fixtureURL)
    #expect(first == second)
    #expect(try first.json() == second.json())
    #expect(first.mode == "fixture")
    #expect(first.version == 1)
    #expect(first.state == .active)
    #expect(first.issue == nil)
    #expect(first.resources == fixture.resources)
    #expect(first.jobs == fixture.jobs)
    #expect(first.resources[0].jobID == first.jobs[0].id)
    #expect(first.provenance.kind == "fixture")
    #expect(first.provenance.path == fixtureURL.path)
    #expect(first.freshness.observedAtNanoseconds == 100)
    #expect(first.freshness.receivedAtNanoseconds == 125)
    #expect(first.freshness.ageNanoseconds == 25)
    let json = try #require(JSONSerialization.jsonObject(with: first.json()) as? [String: Any])
    #expect(json["state"] as? String == "active")
    // Process identities are injected context, not leaked into an inspection transcript.
    #expect(!String(decoding: try first.json(), as: UTF8.self).contains(identity.machineID))
}

@Test func emptyIsKnownAndDistinctFromUnreadable() throws {
    let empty = InspectionFixture(observedAtNanoseconds: 100, resources: [], jobs: [])
    let result = environment(data: try JSONEncoder().encode(empty)).replay(fixtureURL)
    #expect(result.state == .empty)
    #expect(result.issue == nil)
    #expect(result.resources.isEmpty && result.jobs.isEmpty)
    #expect(result.freshness.ageNanoseconds == 25)
    let unknown = environment(data: nil).replay(fixtureURL)
    #expect(unknown.state == .unknown)
    #expect(unknown.issue == .unreadable)
    #expect(unknown.provenance.path == fixtureURL.path)
    #expect(unknown.provenance.kind == "fixture")
    #expect(unknown.freshness.observedAtNanoseconds == nil)
    #expect(unknown.freshness.ageNanoseconds == nil)
    #expect(unknown.freshness.receivedAtNanoseconds == 125)
    #expect(unknown.resources.isEmpty && unknown.jobs.isEmpty)
    #expect(try result.json() != unknown.json())
}

@Test(arguments: ["", "{", "{}", "null", "{\"version\":1,\"observedAtNanoseconds\":-1,\"resources\":[],\"jobs\":[]}"])
func malformedInputRetainsSourceAndUncertainty(input: String) {
    let result = environment(data: Data(input.utf8)).replay(fixtureURL)
    #expect(result.state == .unknown)
    #expect(result.issue == .malformed)
    #expect(result.provenance.path == fixtureURL.path)
    #expect(result.freshness.observedAtNanoseconds == nil)
    #expect(result.freshness.ageNanoseconds == nil)
}

@Test func unsupportedVersionCannotLookLikeIdle() throws {
    let future = InspectionFixture(version: 2, observedAtNanoseconds: 100, resources: [], jobs: [])
    let result = environment(data: try JSONEncoder().encode(future)).replay(fixtureURL)
    #expect(result.state == .unknown)
    #expect(result.issue == .unsupportedVersion)
    #expect(result.freshness.observedAtNanoseconds == nil)
}

@Test func futureObservationKeepsKnownValuesWithoutInventingAge() throws {
    let input = activeFixture(observed: 126)
    let result = environment(data: try JSONEncoder().encode(input)).replay(fixtureURL)
    #expect(result.state == .unknown)
    #expect(result.issue == .clockBeforeObservation)
    #expect(result.freshness.observedAtNanoseconds == 126)
    #expect(result.freshness.receivedAtNanoseconds == 125)
    #expect(result.freshness.ageNanoseconds == nil)
    #expect(result.resources == input.resources)
    #expect(result.jobs == input.jobs)
}

@Test(arguments: [UInt64(0), UInt64.max])
func matchingClockBoundariesHaveZeroAge(now: UInt64) throws {
    let input = activeFixture(observed: now)
    let result = environment(data: try JSONEncoder().encode(input), now: now).replay(fixtureURL)
    #expect(result.state == .active)
    #expect(result.freshness.ageNanoseconds == 0)
    #expect(result.issue == nil)
}

@Test(arguments: [true, false])
func oneNonemptyCollectionIsActive(resourceOnly: Bool) throws {
    let input = InspectionFixture(observedAtNanoseconds: 100,
        resources: resourceOnly ? [FixtureResource(machine: "Studio", label: "slot-1", jobID: nil)] : [],
        jobs: resourceOnly ? [] : [FixtureJob(id: "unlinked", title: "Unlinked job", stage: "waiting")])
    let result = environment(data: try JSONEncoder().encode(input)).replay(fixtureURL)
    #expect(result.state == .active)
}

@Test func replayUsesOnlySuppliedReaderAndClock() async throws {
    let effects = EffectSpy()
    let subject = environment(data: try JSONEncoder().encode(activeFixture()), effects: effects)
    #expect(subject.roots == roots)
    #expect(subject.processIdentity == identity)
    _ = subject.replay(fixtureURL)
    _ = subject.replay(fixtureURL)
    #expect(await effects.sent.isEmpty)
    #expect(await effects.executed.isEmpty)
    // These injected seams describe a future operation, without a process/shell API.
    let request = ArtifactExecutionRequest(artifactID: "already-built-product", partitionID: "part-1")
    #expect(request.artifactID == "already-built-product")
    #expect(request.partitionID == "part-1")
}

@Test func fileInspectionLeavesSourcesAndAbsentRootsUntouched() async throws {
    let base = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("BuildDrive/scratch/signalbox-core-tests")
    let owned = base.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let manager = FileManager.default
    try manager.createDirectory(at: owned, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: owned) }
    let source = owned.appendingPathComponent("active.json")
    let original = try JSONEncoder().encode(activeFixture())
    try original.write(to: source)
    let before = try manager.contentsOfDirectory(atPath: owned.path)
    let absentLease = owned.appendingPathComponent("missing-lease-root")
    let effects = EffectSpy()
    let subject = FixtureEnvironment(clock: FixedMonotonicClock(nanoseconds: 125),
        roots: FixtureRoots(fixtures: owned, artifacts: absentLease, evidence: absentLease),
        processIdentity: identity, transport: effects, executor: effects, reader: FileFixtureReader())
    #expect(subject.replay(source).state == .active)
    #expect(subject.replay(owned.appendingPathComponent("missing.json")).issue == .unreadable)
    #expect(try Data(contentsOf: source) == original)
    #expect(try manager.contentsOfDirectory(atPath: owned.path) == before)
    #expect(!manager.fileExists(atPath: absentLease.path))
    #expect(await effects.sent.isEmpty)
    #expect(await effects.executed.isEmpty)
}

@Test func fileReaderRejectsNetworkURLsBeforeReading() throws {
    let url = try #require(URL(string: "https://invalid.example/fixture.json"))
    #expect(throws: FileFixtureReader.ReadError.self) {
        try FileFixtureReader().read(url)
    }
}

@Test func fixtureDefaultsRefuseTransportAndArtifactExecution() async {
    let effects = FixtureOnlyEffects()
    await #expect(throws: FixtureOnlyEffects.Disabled.fixtureOnly) {
        try await effects.send(Data("not sent".utf8))
    }
    await #expect(throws: FixtureOnlyEffects.Disabled.fixtureOnly) {
        try await effects.execute(ArtifactExecutionRequest(artifactID: "fixture", partitionID: "one"))
    }
}
