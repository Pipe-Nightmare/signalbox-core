import Foundation

/// Versioned package inputs, reusing the actual public fixture types rather than copied schemas.
public enum ContractFixture: Codable, Sendable, Equatable {
    case inspection(InspectionFixture)
    case snapshots(SnapshotFixture)
    case `protocol`(ProtocolFixture)
    case artifacts(ArtifactFixture)
    case attempts(AttemptFixture)
    case results(ResultFixture)
    case presentation(PresentationFixture)
}

public struct ContractCorpusCase: Codable, Sendable, Equatable {
    public let id: String
    public let nowNanoseconds: UInt64
    public let fixture: ContractFixture
    public init(id: String, nowNanoseconds: UInt64, fixture: ContractFixture) {
        self.id = id; self.nowNanoseconds = nowNanoseconds; self.fixture = fixture
    }
}

public struct ContractCorpus: Codable, Sendable, Equatable {
    public let major: Int
    public let minor: Int
    public let revision: String
    /// The revision used to author the corpus. Supplied provenance, never binary identity or proof.
    public let authoredAgainstCoreRevision: String
    public let cases: [ContractCorpusCase]
    public init(major: Int = 1, minor: Int = 0, revision: String,
                authoredAgainstCoreRevision: String, cases: [ContractCorpusCase]) {
        self.major = major; self.minor = minor; self.revision = revision
        self.authoredAgainstCoreRevision = authoredAgainstCoreRevision; self.cases = cases
    }
}

/// Protocol output intentionally uses its existing redacted inspection type.
public enum ContractReplayOutput: Codable, Sendable, Equatable {
    case inspection(FixtureTranscript)
    case snapshots(SnapshotTranscript)
    case `protocol`(ProtocolTranscript)
    case artifacts(ArtifactTranscript)
    case attempts(AttemptTranscript)
    case results(ResultTranscript)
    case presentation(PresentationTranscript)
}

public struct ContractCaseReplay: Codable, Sendable, Equatable {
    public let id: String
    public let output: ContractReplayOutput
}

public struct CompatibilityTranscript: Codable, Sendable, Equatable {
    public let version: Int
    public let mode: String
    public let provenance: FixtureProvenance
    public let supportedMajor: Int
    public let corpusMajor: Int?
    public let corpusMinor: Int?
    public let corpusRevision: String?
    public let authoredAgainstCoreRevision: String?
    public let cases: [ContractCaseReplay]
    public let issue: FixtureIssue?
    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

private struct ContractMemoryReader: FixtureReader {
    let data: Data
    func read(_ url: URL) -> Data { data }
}

extension FixtureEnvironment {
    /// Reads only the supplied corpus. Child replay uses in-memory encoded typed fixtures.
    public func replayCompatibility(_ url: URL) -> CompatibilityTranscript {
        func transcript(_ corpus: ContractCorpus? = nil, cases: [ContractCaseReplay] = [],
                        issue: FixtureIssue? = nil) -> CompatibilityTranscript {
            CompatibilityTranscript(version: 1, mode: "compatibility-fixture",
                provenance: FixtureProvenance(kind: "fixture", path: url.standardizedFileURL.path),
                supportedMajor: 1, corpusMajor: corpus?.major, corpusMinor: corpus?.minor,
                corpusRevision: corpus?.revision, authoredAgainstCoreRevision: corpus?.authoredAgainstCoreRevision,
                cases: cases, issue: issue)
        }
        let data: Data
        do { data = try reader.read(url) } catch { return transcript(issue: .unreadable) }
        let corpus: ContractCorpus
        do { corpus = try JSONDecoder().decode(ContractCorpus.self, from: data) }
        catch { return transcript(issue: .malformed) }
        // Validate before reflecting untrusted metadata, or deriving child paths. Minor evolution is additive.
        let safe = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._".utf8)
        func identifier(_ value: String) -> Bool {
            !value.isEmpty && value.utf8.count <= 128 && value != "." && value != ".." &&
                value.utf8.allSatisfy { safe.contains($0) }
        }
        guard corpus.minor >= 0, identifier(corpus.revision),
              corpus.authoredAgainstCoreRevision.utf8.count == 40,
              corpus.authoredAgainstCoreRevision.utf8.allSatisfy({ Set("0123456789abcdef".utf8).contains($0) }) else {
            return transcript(issue: .malformed)
        }
        guard corpus.major == 1 else { return transcript(corpus, issue: .unsupportedVersion) }
        guard !corpus.cases.isEmpty, corpus.cases.allSatisfy({ identifier($0.id) }),
              Set(corpus.cases.map(\.id)).count == corpus.cases.count else {
            return transcript(issue: .malformed)
        }
        func replay<T: Encodable>(_ fixture: T, _ item: ContractCorpusCase,
                                  _ project: (FixtureEnvironment, URL) -> ContractReplayOutput) throws -> ContractCaseReplay {
            let environment = FixtureEnvironment(clock: FixedMonotonicClock(nanoseconds: item.nowNanoseconds),
                roots: roots, processIdentity: processIdentity, transport: transport, executor: executor,
                reader: ContractMemoryReader(data: try JSONEncoder().encode(fixture)))
            let child = URL(fileURLWithPath: "/contract-v1/\(item.id).json")
            return ContractCaseReplay(id: item.id, output: project(environment, child))
        }
        do {
            let cases = try corpus.cases.map { item in
                switch item.fixture {
                case .inspection(let value): return try replay(value, item) { .inspection($0.replay($1)) }
                case .snapshots(let value): return try replay(value, item) { .snapshots($0.replaySnapshots($1)) }
                case .protocol(let value): return try replay(value, item) { .protocol($0.replayProtocol($1)) }
                case .artifacts(let value): return try replay(value, item) { .artifacts($0.replayArtifacts($1)) }
                case .attempts(let value): return try replay(value, item) { .attempts($0.replayAttempts($1)) }
                case .results(let value): return try replay(value, item) { .results($0.replayResults($1)) }
                case .presentation(let value): return try replay(value, item) { .presentation($0.replayPresentation($1)) }
                }
            }
            return transcript(corpus, cases: cases)
        } catch { return transcript(issue: .malformed) }
    }
}
