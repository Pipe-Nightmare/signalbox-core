import Foundation

/// Nanoseconds in one supplied monotonic clock domain, never remote wall-clock time.
public protocol MonotonicClock: Sendable {
    func nowNanoseconds() -> UInt64
}

public struct FixedMonotonicClock: MonotonicClock {
    public let nanoseconds: UInt64
    public init(nanoseconds: UInt64) { self.nanoseconds = nanoseconds }
    public func nowNanoseconds() -> UInt64 { nanoseconds }
}

/// Explicit roots for consumers. Creating roots and collecting live state are not Core effects.
public struct FixtureRoots: Sendable, Equatable {
    public let fixtures: URL
    public let artifacts: URL
    public let evidence: URL
    public init(fixtures: URL, artifacts: URL, evidence: URL) {
        self.fixtures = fixtures
        self.artifacts = artifacts
        self.evidence = evidence
    }
}

/// A supplied process identity; replay never probes or launches a process.
public struct ProcessIdentity: Sendable, Equatable, Codable {
    public let machineID: String
    public let bootID: String
    public let processID: Int32
    public let startNanoseconds: UInt64
    public init(machineID: String, bootID: String, processID: Int32, startNanoseconds: UInt64) {
        self.machineID = machineID
        self.bootID = bootID
        self.processID = processID
        self.startNanoseconds = startNanoseconds
    }
}

/// Owners implement actual transport. Fixture replay never sends bytes.
public protocol FixtureTransport: Sendable {
    func send(_ data: Data) async throws
}

/// An opaque, already-built artifact selection; deliberately no shell command or build API.
public struct ArtifactExecutionRequest: Sendable, Equatable {
    public let artifactID: String
    public let partitionID: String
    public init(artifactID: String, partitionID: String) {
        self.artifactID = artifactID
        self.partitionID = partitionID
    }
}

public protocol ArtifactExecutor: Sendable {
    func execute(_ request: ArtifactExecutionRequest) async throws
}

/// Fixture-only defaults fail closed if future code accidentally tries an effect.
public struct FixtureOnlyEffects: FixtureTransport, ArtifactExecutor {
    public enum Disabled: Error, Equatable { case fixtureOnly }
    public init() {}
    public func send(_ data: Data) async throws { throw Disabled.fixtureOnly }
    public func execute(_ request: ArtifactExecutionRequest) async throws { throw Disabled.fixtureOnly }
}

public protocol FixtureReader: Sendable {
    func read(_ url: URL) throws -> Data
}

public struct FileFixtureReader: FixtureReader {
    public enum ReadError: Error { case notAFileURL }
    public init() {}
    public func read(_ url: URL) throws -> Data {
        guard url.isFileURL else { throw ReadError.notAFileURL }
        return try Data(contentsOf: url)
    }
}

/// Fixtures are presentation inputs, not production correlation or authoritative gate records.
public struct FixtureResource: Codable, Sendable, Equatable {
    public let machine: String
    public let label: String
    public let jobID: String?
    public init(machine: String, label: String, jobID: String?) {
        self.machine = machine
        self.label = label
        self.jobID = jobID
    }
}

public struct FixtureJob: Codable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let stage: String
    public init(id: String, title: String, stage: String) {
        self.id = id
        self.title = title
        self.stage = stage
    }
}

public struct InspectionFixture: Codable, Sendable, Equatable {
    public let version: Int
    public let observedAtNanoseconds: UInt64
    public let resources: [FixtureResource]
    public let jobs: [FixtureJob]
    public init(version: Int = 1, observedAtNanoseconds: UInt64,
                resources: [FixtureResource], jobs: [FixtureJob]) {
        self.version = version
        self.observedAtNanoseconds = observedAtNanoseconds
        self.resources = resources
        self.jobs = jobs
    }
}

public enum FixtureState: String, Codable, Sendable { case active, empty, unknown }
public enum FixtureIssue: String, Codable, Sendable {
    case unreadable, malformed, unsupportedVersion, clockBeforeObservation
}

public struct FixtureProvenance: Codable, Sendable, Equatable {
    public let kind: String
    public let path: String
}

public struct FixtureFreshness: Codable, Sendable, Equatable {
    public let observedAtNanoseconds: UInt64?
    public let receivedAtNanoseconds: UInt64
    public let ageNanoseconds: UInt64?
}

public struct FixtureTranscript: Codable, Sendable, Equatable {
    public let version: Int
    public let mode: String
    public let state: FixtureState
    public let provenance: FixtureProvenance
    public let freshness: FixtureFreshness
    public let resources: [FixtureResource]
    public let jobs: [FixtureJob]
    public let issue: FixtureIssue?

    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

/// All future effect seams are explicit inputs. Inspection uses only the reader and clock.
public struct FixtureEnvironment: Sendable {
    public let clock: any MonotonicClock
    public let roots: FixtureRoots
    public let processIdentity: ProcessIdentity
    public let transport: any FixtureTransport
    public let executor: any ArtifactExecutor
    public let reader: any FixtureReader

    public init(clock: any MonotonicClock, roots: FixtureRoots, processIdentity: ProcessIdentity,
                transport: any FixtureTransport, executor: any ArtifactExecutor,
                reader: any FixtureReader) {
        self.clock = clock
        self.roots = roots
        self.processIdentity = processIdentity
        self.transport = transport
        self.executor = executor
        self.reader = reader
    }

    public func replay(_ url: URL) -> FixtureTranscript {
        let now = clock.nowNanoseconds()
        let provenance = FixtureProvenance(kind: "fixture", path: url.standardizedFileURL.path)
        func transcript(_ input: InspectionFixture?, issue: FixtureIssue?) -> FixtureTranscript {
            let observed = input?.observedAtNanoseconds
            let age = observed.flatMap { now >= $0 ? now - $0 : nil }
            return FixtureTranscript(
                version: 1, mode: "fixture", state: issue != nil ? .unknown :
                    (input?.resources.isEmpty == true && input?.jobs.isEmpty == true ? .empty : .active),
                provenance: provenance,
                freshness: FixtureFreshness(observedAtNanoseconds: observed,
                    receivedAtNanoseconds: now, ageNanoseconds: age),
                resources: input?.resources ?? [], jobs: input?.jobs ?? [], issue: issue)
        }
        let data: Data
        do { data = try reader.read(url) }
        catch { return transcript(nil, issue: .unreadable) }
        let input: InspectionFixture
        do { input = try JSONDecoder().decode(InspectionFixture.self, from: data) }
        catch { return transcript(nil, issue: .malformed) }
        guard input.version == 1 else { return transcript(nil, issue: .unsupportedVersion) }
        guard now >= input.observedAtNanoseconds else {
            return transcript(input, issue: .clockBeforeObservation)
        }
        return transcript(input, issue: nil)
    }
}
