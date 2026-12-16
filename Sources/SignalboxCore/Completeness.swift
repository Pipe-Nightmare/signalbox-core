import Foundation

public enum ResultVerdict: Int, Codable, Sendable { case passed = 0, failed = 1, unableToVerify = 2 }
public enum ResultIssue: String, Codable, Sendable {
    case invalidRequirements, overlappingRequirements, missingPartition, unexpectedPartition, duplicatePartition
    case unsupportedReceiptVersion, staleAttempt, unauthorizedAttempt, ownerMismatch, outcomeMismatch
    case manifestMismatch, candidateMismatch, planMismatch, configurationMismatch, environmentMismatch
    case missingResults, unparseableResults, missingBundle, unexpectedBundle, duplicateBundle
    case zeroTests, allSkipped, missingTests, unexpectedTests, duplicateTests, testFailure
}
public struct ResultDiagnostic: Codable, Sendable, Equatable {
    public let issue: ResultIssue
    public let partitionID: String?
}
public struct ResultCompleteness: Codable, Sendable, Equatable {
    public let verdict: ResultVerdict
    public let diagnostics: [ResultDiagnostic]
    public let required: [RequiredResultPartition]
    public let executedTests: Int
    public let skippedTests: Int
    // This is a structured-evidence assessment. No final stamp or runner observation exists here.
    public var authorizesWholeRunProof: Bool { false }
    public var authorizesRemoteLanding: Bool { false }
}

public enum ResultCompletenessPolicy {
    /// A carved partition names either exactly its expected tests, or exactly the whole `Target/Class` suites
    /// they belong to, as the Studio verifier's export and the Worker select them (`-only-testing:Target/Class`).
    /// A suite is a test identifier's third- and second-to-last `/` components, so it reads both
    /// `Target/Class/test()` and Xcode's `test://com.apple.xcode/<Project>/<Target>/<Class>/<test>()`.
    /// Coverage is still judged test by test against the expected tests; a suite selector proves nothing alone.
    static func selects(_ selectors: [String], _ expected: Set<ResultTestIdentity>) -> Bool {
        let named = Set(selectors), identifiers = Set(expected.map(\.testIdentifier))
        if named == identifiers { return true }
        var suites: Set<String> = []
        for identifier in identifiers {
            let parts = identifier.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count >= 3, !parts[parts.count - 3].isEmpty, !parts[parts.count - 2].isEmpty,
                  !parts[parts.count - 1].isEmpty else { return false }
            suites.insert(parts[parts.count - 3] + "/" + parts[parts.count - 2])
        }
        return !suites.isEmpty && named == suites
    }
    public static func evaluate(_ request: ResultGateRequest) -> ResultCompleteness {
        var diagnostics: [ResultDiagnostic] = []
        var executed = 0, skipped = 0
        func note(_ issue: ResultIssue, _ partition: String? = nil) {
            let value = ResultDiagnostic(issue: issue, partitionID: partition)
            if !diagnostics.contains(value) { diagnostics.append(value) }
        }
        func result() -> ResultCompleteness {
            let verdict: ResultVerdict = diagnostics.contains(where: { $0.issue == .testFailure }) ? .failed :
                diagnostics.isEmpty ? .passed : .unableToVerify
            return ResultCompleteness(verdict: verdict, diagnostics: diagnostics, required: request.required,
                executedTests: executed, skippedTests: skipped)
        }
        guard !request.required.isEmpty, !request.candidateTree.isEmpty, !request.plan.isEmpty,
              request.authority.controller == request.run.controller else {
            note(.invalidRequirements); return result()
        }
        // D-05: a partition's current attempt may be a result kept from an earlier epoch of the same
        // controller (machine and instance) and run ID; it never names a later epoch than the gate.
        let run = request.run
        func sameRun(_ attempt: RunIdentity) -> Bool {
            attempt.runID == run.runID && attempt.controller.machine == run.controller.machine &&
                attempt.controller.instanceID == run.controller.instanceID &&
                attempt.controller.epoch <= run.controller.epoch
        }
        var partitions: Set<String> = []
        // Configuration scopes coverage: the same test must run independently in every configuration.
        var coverage: [String: Set<ResultTestIdentity>] = [:]
        for required in request.required {
            let m = required.manifest, p = m.partition, id = p.identifier
            let expected = Set(required.expectedTests)
            let bundles = Set(p.bundlePaths)
            guard partitions.insert(id).inserted, m.version == 1, m.candidateTree == request.candidateTree,
                  m.plan == request.plan, !m.configuration.isEmpty, !id.isEmpty,
                  sameRun(required.currentAttempt.run), required.currentAttempt.partitionID == id,
                  required.currentAttempt.generation > 0, (try? m.digest()) == required.manifestDigest,
                  !expected.isEmpty, expected.count == required.expectedTests.count,
                  !bundles.isEmpty, bundles.count == p.bundlePaths.count,
                  p.bundlePaths.allSatisfy(ArtifactPathPolicy.isDeclaredRelativePath),
                  expected.allSatisfy({ !$0.testIdentifier.isEmpty && bundles.contains($0.bundlePath) }),
                  Set(expected.map(\.bundlePath)) == bundles,
                  Set(p.testIdentifiers).count == p.testIdentifiers.count,
                  Set(p.excludedTestIdentifiers).count == p.excludedTestIdentifiers.count,
                  Set(expected.map(\.testIdentifier)).isDisjoint(with: p.excludedTestIdentifiers),
                  (p.isResidual && p.testIdentifiers.isEmpty) || (!p.isResidual && selects(p.testIdentifiers, expected))
            else { note(.invalidRequirements, id); continue }
            if !(coverage[m.configuration, default: []].isDisjoint(with: expected)) { note(.overlappingRequirements, id) }
            coverage[m.configuration, default: []].formUnion(expected)
        }
        guard diagnostics.isEmpty else { return result() }
        // Trusted terminal failures survive later epochs/generations and missing result collection.
        // A run UUID remains stable through controller restarts; another installation/run cannot contaminate it.
        for record in request.authority.attempts where
            record.assignment.identity.run.runID == request.run.runID &&
            record.assignment.identity.run.controller.machine == request.run.controller.machine &&
            partitions.contains(record.assignment.identity.partitionID) && record.outcome == .testFailed &&
            record.endReason == .reported {
            note(.testFailure, record.assignment.identity.partitionID)
        }
        for receipt in request.receipts where !partitions.contains(receipt.attempt.partitionID) {
            note(.unexpectedPartition, receipt.attempt.partitionID)
        }
        for required in request.required {
            let m = required.manifest, id = m.partition.identifier
            let receipts = request.receipts.filter { $0.attempt.partitionID == id }
            if receipts.isEmpty { note(.missingPartition, id) }
            if receipts.count > 1 { note(.duplicatePartition, id) }
            for receipt in receipts {
                guard receipt.version == 1 else { note(.unsupportedReceiptVersion, id); continue }
                guard receipt.attempt == required.currentAttempt else { note(.staleAttempt, id); continue }
                guard receipt.manifestDigest == required.manifestDigest else { note(.manifestMismatch, id); continue }
                guard receipt.candidateTree == request.candidateTree else { note(.candidateMismatch, id); continue }
                guard receipt.plan == request.plan else { note(.planMismatch, id); continue }
                guard receipt.configuration == m.configuration else { note(.configurationMismatch, id); continue }
                guard receipt.environment == m.environment else { note(.environmentMismatch, id); continue }
                let records = request.authority.attempts.filter { $0.assignment.identity == receipt.attempt }
                guard records.count == 1, let record = records.first, record.phase == .finished,
                      record.endReason == .reported, record.outcome == .succeeded || record.outcome == .testFailed,
                      // A newer generation or a later epoch of this partition supersedes a kept result.
                      !request.authority.attempts.contains(where: {
                          $0.assignment.identity.run.runID == request.run.runID &&
                          $0.assignment.identity.partitionID == id &&
                          ($0.assignment.identity.generation > receipt.attempt.generation ||
                           $0.assignment.identity.run.controller.epoch > receipt.attempt.run.controller.epoch)
                      }) else { note(.unauthorizedAttempt, id); continue }
                guard receipt.owner == record.assignment.owner else { note(.ownerMismatch, id); continue }
                switch receipt.parseState {
                case .missing: note(.missingResults, id); continue
                case .unparseable: note(.unparseableResults, id); continue
                case .parsed: break
                }
                let actualBundles = Set(receipt.bundlePaths), wantedBundles = Set(m.partition.bundlePaths)
                if actualBundles.count != receipt.bundlePaths.count { note(.duplicateBundle, id) }
                if !wantedBundles.isSubset(of: actualBundles) { note(.missingBundle, id) }
                if !actualBundles.isSubset(of: wantedBundles) { note(.unexpectedBundle, id) }
                let actual = Set(receipt.tests.map(\.identity)), expected = Set(required.expectedTests)
                if actual.count != receipt.tests.count { note(.duplicateTests, id) }
                if !expected.isSubset(of: actual) { note(.missingTests, id) }
                if !actual.isSubset(of: expected) { note(.unexpectedTests, id) }
                // Genuine failures always narrow the verdict, even beside missing/duplicate coverage.
                let failed = receipt.tests.contains { $0.outcome == .failed }
                if failed { note(.testFailure, id) }
                if (record.outcome == .testFailed) != failed { note(.outcomeMismatch, id) }
                if receipt.tests.isEmpty { note(.zeroTests, id) }
                for bundle in wantedBundles.sorted() {
                    let tests = receipt.tests.filter { $0.identity.bundlePath == bundle }
                    if tests.isEmpty { note(.zeroTests, id) }
                    else if tests.allSatisfy({ $0.outcome == .skipped }) { note(.allSkipped, id) }
                }
                executed += receipt.tests.filter { $0.outcome != .skipped }.count
                skipped += receipt.tests.filter { $0.outcome == .skipped }.count
            }
        }
        return result()
    }
}

public struct ResultFixture: Codable, Sendable, Equatable {
    public let version: Int
    public let cases: [ResultGateRequest]
    public init(version: Int = 1, cases: [ResultGateRequest]) { self.version = version; self.cases = cases }
}
public struct ResultTranscript: Codable, Sendable, Equatable {
    public let version: Int
    public let mode: String
    public let provenance: FixtureProvenance
    public let receivedAtNanoseconds: UInt64
    public let cases: [ResultCompleteness]
    public let issue: FixtureIssue?
    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}
extension FixtureEnvironment {
    public func replayResults(_ url: URL) -> ResultTranscript {
        func transcript(_ cases: [ResultCompleteness] = [], _ issue: FixtureIssue? = nil) -> ResultTranscript {
            ResultTranscript(version: 1, mode: "result-fixture",
                provenance: FixtureProvenance(kind: "fixture", path: url.standardizedFileURL.path),
                receivedAtNanoseconds: clock.nowNanoseconds(), cases: cases, issue: issue)
        }
        let data: Data
        do { data = try reader.read(url) } catch { return transcript([], .unreadable) }
        let fixture: ResultFixture
        do { fixture = try JSONDecoder().decode(ResultFixture.self, from: data) }
        catch { return transcript([], .malformed) }
        guard fixture.version == 1 else { return transcript([], .unsupportedVersion) }
        guard fixture.cases.allSatisfy({ $0.authority.atNanoseconds <= clock.nowNanoseconds() })
        else { return transcript([], .clockBeforeObservation) }
        return transcript(fixture.cases.map(ResultCompletenessPolicy.evaluate))
    }
}
