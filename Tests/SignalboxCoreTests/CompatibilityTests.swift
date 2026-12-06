import Foundation
import Testing
@testable import SignalboxCore

private let corpusURL = Bundle.module.url(forResource: "corpus", withExtension: "json", subdirectory: "Fixtures/ContractV1")!
private enum Missing: Error { case source }
private struct CorpusReader: FixtureReader {
    let data: Data?
    func read(_ url: URL) throws -> Data {
        guard let data else { throw Missing.source }
        return data
    }
}
private actor CorpusEffects: FixtureTransport, ArtifactExecutor {
    var calls = 0
    func send(_ data: Data) { calls += 1 }
    func execute(_ request: ArtifactExecutionRequest) { calls += 1 }
}
private func subject(_ data: Data?, effects: CorpusEffects = CorpusEffects()) -> FixtureEnvironment {
    FixtureEnvironment(clock: FixedMonotonicClock(nanoseconds: 0),
        roots: FixtureRoots(fixtures: corpusURL.deletingLastPathComponent(), artifacts: corpusURL, evidence: corpusURL),
        processIdentity: ProcessIdentity(machineID: "private-context-not-output", bootID: "boot", processID: 42, startNanoseconds: 0),
        transport: effects, executor: effects, reader: CorpusReader(data: data))
}
private func input(_ edit: (inout [String: Any]) -> Void) throws -> Data {
    var value = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: corpusURL)) as? [String: Any])
    edit(&value)
    return try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
}

@Suite struct CompatibilityTests {
    @Test func canonicalCorpusMatchesFrozenPreSliceExecutableOutputs() throws {
        let result = subject(try Data(contentsOf: corpusURL)).replayCompatibility(corpusURL)
        let golden = corpusURL.deletingLastPathComponent().appendingPathComponent("expected.json")
        let expected = try JSONDecoder().decode([ContractCaseReplay].self, from: Data(contentsOf: golden))
        #expect(result.issue == nil)
        #expect(result.cases.count == 9)
        #expect(result.cases == expected)
        #expect(result.supportedMajor == 1 && result.corpusMajor == 1 && result.corpusMinor == 0)
        #expect(result.corpusRevision == "contract-v1.0.0")
        #expect(result.authoredAgainstCoreRevision == "4b9d449e6f9de4c06caa5d7ac65bbccff2aa322d")
        #expect(result.provenance.kind == "fixture")
        #expect(result.mode == "compatibility-fixture" && result.version == 1)
        #expect(try result.json() == subject(try Data(contentsOf: corpusURL)).replayCompatibility(corpusURL).json())
    }

    @Test func canonicalSemanticsRetainBindingFencingCompletenessAndRedaction() throws {
        let result = subject(try Data(contentsOf: corpusURL)).replayCompatibility(corpusURL)
        guard case .artifacts(let artifacts) = result.cases[5].output,
              case .attempts(let attempts) = result.cases[6].output,
              case .results(let results) = result.cases[7].output,
              case .presentation(let presentation) = result.cases[8].output,
              case .protocol(let operations) = result.cases[4].output else { Issue.record("Missing required modes"); return }
        #expect(artifacts.cases[0].eligible)
        #expect(artifacts.cases[1].rejection == .manifestDigestMismatch)
        #expect(artifacts.cases[2].rejection == .xcodeMismatch)
        #expect(attempts.timeline[8].rejection == .staleAttempt)
        #expect(attempts.timeline[10].rejection == .workerQuarantined)
        #expect(results.cases.map { $0.verdict.rawValue } == [0, 1, 2, 2, 0])
        #expect(presentation.logicalGateCount == 1 && presentation.knownOccupiedResourceCount == 4)
        #expect(operations.cases[2].frameRejection == .unsupportedMajor)
        let raw = String(decoding: try result.json(), as: UTF8.self)
        for hidden in ["private-context-not-output", "redaction-sentinel", String(repeating: "a", count: 64), "fingerprint", "\"frame\"", "\"approval\""] {
            #expect(!raw.contains(hidden))
        }
    }

    @Test func supportedAdditiveEvolutionRetainsExistingMeanings() throws {
        let original = subject(try Data(contentsOf: corpusURL)).replayCompatibility(corpusURL)
        let data = try input { value in
            value["minor"] = 7
            value["optionalFutureNote"] = ["display": "ignored"]
            var cases = value["cases"] as! [[String: Any]]
            cases[0]["futureAnnotation"] = true
            var fixture = cases[0]["fixture"] as! [String: Any]
            var inspection = fixture["inspection"] as! [String: Any]
            var payload = inspection["_0"] as! [String: Any]
            payload["futureOptionalField"] = ["x": 42]
            inspection["_0"] = payload; fixture["inspection"] = inspection; cases[0]["fixture"] = fixture; value["cases"] = cases
        }
        let result = subject(data).replayCompatibility(corpusURL)
        #expect(result.issue == nil && result.corpusMinor == 7)
        #expect(result.cases == original.cases)
    }

    @Test func unknownMajorRejectsWithoutReplaying() throws {
        let url = corpusURL.deletingLastPathComponent().appendingPathComponent("unsupported-major.json")
        let result = subject(try Data(contentsOf: url)).replayCompatibility(url)
        #expect(result.issue == .unsupportedVersion)
        #expect(result.corpusMajor == 2 && result.corpusRevision == "contract-v2.0.0")
        #expect(result.cases.isEmpty)
    }

    @Test(arguments: ["", "{", "{}", "null"])
    func malformedOrUnreadableInputIsNeverAnEmptyPass(raw: String) {
        let result = subject(Data(raw.utf8)).replayCompatibility(corpusURL)
        #expect(result.issue == .malformed && result.cases.isEmpty)
        #expect(result.corpusRevision == nil)
        #expect(subject(nil).replayCompatibility(corpusURL).issue == .unreadable)
    }

    @Test(arguments: ["minor", "revision", "core", "empty", "duplicate", "path", "dot", "blank", "long", "nonASCII", "missing", "variant"])
    func invalidMetadataAndRequiredShapeFailClosed(kind: String) throws {
        let data = try input { value in
            switch kind {
            case "minor": value["minor"] = -1
            case "revision": value["revision"] = "../invalid"
            case "core": value["authoredAgainstCoreRevision"] = "private-key-material"
            case "empty": value["cases"] = []
            case "missing": value.removeValue(forKey: "major")
            default:
                var cases = value["cases"] as! [[String: Any]]
                switch kind {
                case "duplicate": cases[1]["id"] = cases[0]["id"]
                case "path": cases[0]["id"] = "../escape"
                case "dot": cases[0]["id"] = ".."
                case "blank": cases[0]["id"] = ""
                case "long": cases[0]["id"] = String(repeating: "x", count: 129)
                case "nonASCII": cases[0]["id"] = "é"
                default: cases[0]["fixture"] = ["futureOperation": ["_0": [:]]]
                }
                value["cases"] = cases
            }
        }
        let result = subject(data).replayCompatibility(corpusURL)
        #expect(result.issue == .malformed && result.cases.isEmpty)
        #expect(result.authoredAgainstCoreRevision == nil)
    }

    @Test func nestedUnknownFixtureVersionRetainsExplicitRejection() throws {
        let fixture = ContractCorpus(revision: "contract-v1.0.0", authoredAgainstCoreRevision: String(repeating: "0", count: 40),
            cases: [ContractCorpusCase(id: "future", nowNanoseconds: 0,
                fixture: .inspection(InspectionFixture(version: 2, observedAtNanoseconds: 0, resources: [], jobs: [])))])
        let result = subject(try JSONEncoder().encode(fixture)).replayCompatibility(corpusURL)
        #expect(result.issue == nil)
        guard case .inspection(let inspection) = result.cases[0].output else { Issue.record("wrong output"); return }
        #expect(inspection.issue == .unsupportedVersion && inspection.state == .unknown)
    }

    @Test func replayUsesOneSuppliedReadAndNoEffectSeams() async throws {
        let effects = CorpusEffects()
        let result = subject(try Data(contentsOf: corpusURL), effects: effects).replayCompatibility(corpusURL)
        #expect(result.issue == nil)
        #expect(await effects.calls == 0)
        // The memory reader returns corpus bytes for every URL. Successful child replays prove
        // children use typed in-memory input, not another source read or filesystem lookup.
        #expect(result.cases.count == 9)
    }
}
