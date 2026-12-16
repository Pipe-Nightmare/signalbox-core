import Foundation
import Testing
@testable import SignalboxCore

private let fixtureURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("Fixtures/result-completeness.json")
private func corpus() throws -> ResultFixture {
    try JSONDecoder().decode(ResultFixture.self, from: Data(contentsOf: fixtureURL))
}
private func replacing(_ object: Any, _ path: ArraySlice<String>, _ value: Any) -> Any {
    guard let key = path.first else { return value }
    if var list = object as? [Any], let index = Int(key) {
        list[index] = replacing(list[index], path.dropFirst(), value); return list
    }
    var dict = object as! [String: Any]
    dict[key] = replacing(dict[key] as Any, path.dropFirst(), value); return dict
}
private func altered(_ base: ResultGateRequest, _ edits: [(String, Any)], rehash: Bool = false) throws -> ResultGateRequest {
    var object: Any = try JSONSerialization.jsonObject(with: JSONEncoder().encode(base))
    for (path, value) in edits { object = replacing(object, path.split(separator: ".").map(String.init)[...], value) }
    if rehash {
        let required = (object as! [String: Any])["required"] as! [[String: Any]]
        for (index, item) in required.enumerated() {
            let m = try JSONDecoder().decode(ArtifactManifest.self, from: JSONSerialization.data(withJSONObject: item["manifest"]!))
            let digest: Any = try JSONSerialization.jsonObject(with: JSONEncoder().encode(m.digest()))
            object = replacing(object, ["required", String(index), "manifestDigest"][...], digest)
        }
    }
    return try JSONDecoder().decode(ResultGateRequest.self, from: JSONSerialization.data(withJSONObject: object))
}
private func assess(_ base: ResultGateRequest, _ edits: [(String, Any)] = [], rehash: Bool = false) throws -> ResultCompleteness {
    ResultCompletenessPolicy.evaluate(try altered(base, edits, rehash: rehash))
}
private struct ResultReader: FixtureReader {
    let data: Data?
    func read(_ url: URL) throws -> Data { guard let data else { throw FixtureOnlyEffects.Disabled.fixtureOnly }; return data }
}
private actor ResultEffects: FixtureTransport, ArtifactExecutor {
    var calls = 0
    func send(_ data: Data) async throws { calls += 1 }
    func execute(_ request: ArtifactExecutionRequest) async throws { calls += 1 }
}
private func env(_ data: Data?, now: UInt64 = 10, effects: ResultEffects = ResultEffects()) -> FixtureEnvironment {
    let root = URL(fileURLWithPath: "/supplied/results")
    return FixtureEnvironment(clock: FixedMonotonicClock(nanoseconds: now),
        roots: FixtureRoots(fixtures: root, artifacts: root, evidence: root),
        processIdentity: ProcessIdentity(machineID: "test", bootID: "test", processID: 0, startNanoseconds: 0),
        transport: effects, executor: effects, reader: ResultReader(data: data))
}

@Suite struct ResultCompletenessTests {
    @Test func completeFailingMissingResidualLateAndPartialSkipCorpus() throws {
        let cases = try corpus().cases.map(ResultCompletenessPolicy.evaluate)
        #expect(cases.map(\.verdict.rawValue) == [0, 1, 2, 2, 0])
        #expect(cases[0].required.count == 3)
        #expect(cases[0].executedTests == 5)
        #expect(cases[4].executedTests == 4 && cases[4].skippedTests == 1)
        #expect(cases[2].diagnostics.contains { $0.issue == .missingPartition && $0.partitionID == "residual-debug" })
        #expect(cases[3].diagnostics.contains { $0.issue == .staleAttempt })
        for result in cases {
            #expect(!result.authorizesWholeRunProof && !result.authorizesRemoteLanding)
        }
    }
    @Test func receiptBindingsRejectEveryMismatchedAuthorityAndArtifactCoordinate() throws {
        let base = try corpus().cases[0]
        let probes: [(String, Any, ResultIssue)] = [
            ("receipts.0.version", 2, .unsupportedReceiptVersion),
            ("receipts.0.attempt.run.controller.epoch", 2, .staleAttempt),
            ("receipts.0.attempt.run.controller.instanceID", UUID().uuidString, .staleAttempt),
            ("receipts.0.attempt.run.runID", UUID().uuidString, .staleAttempt),
            ("receipts.0.attempt.generation", 2, .staleAttempt),
            ("receipts.0.attempt.partitionID", "foreign", .unexpectedPartition),
            ("receipts.0.manifestDigest.sha256", String(repeating: "0", count: 64), .manifestMismatch),
            ("receipts.0.candidateTree", "wrong", .candidateMismatch),
            ("receipts.0.plan", "Smoke", .planMismatch),
            ("receipts.0.configuration", "Wrong", .configurationMismatch),
            ("receipts.0.environment.xcodeBuild", "wrong", .environmentMismatch),
            ("receipts.0.environment.runtimeBuild", "wrong", .environmentMismatch),
            ("receipts.0.owner.processID", 100, .ownerMismatch),
            ("receipts.0.owner.startNanoseconds", 999, .ownerMismatch),
            ("receipts.0.owner.bootGeneration", UUID().uuidString, .ownerMismatch),
            ("authority.attempts.0.phase", "running", .unauthorizedAttempt),
            ("authority.attempts.0.endReason", "authorizationExpired", .unauthorizedAttempt),
            ("authority.attempts.0.outcome", "infrastructureInconclusive", .unauthorizedAttempt),
            ("authority.attempts", [], .unauthorizedAttempt),
            ("receipts.0.parseState", "missing", .missingResults),
            ("receipts.0.parseState", "unparseable", .unparseableResults)
        ]
        for (path, value, issue) in probes {
            let result = try assess(base, [(path, value)])
            #expect(result.verdict == .unableToVerify, "\(path)")
            #expect(result.diagnostics.contains { $0.issue == issue }, "\(path)")
        }
    }
    @Test func exactBundleAndTestCoverageRejectsCountsDuplicatesSkipsAndOverlap() throws {
        let base = try corpus().cases[0]
        let encoder = JSONEncoder()
        func json<T: Encodable>(_ value: T) throws -> Any { try JSONSerialization.jsonObject(with: encoder.encode(value)) }
        let tests = try json(base.receipts[0].tests) as! [Any]
        let probes: [(String, Any, ResultIssue)] = [
            ("receipts", [], .missingPartition),
            ("receipts", try json(base.receipts + [base.receipts[0]]), .duplicatePartition),
            ("receipts.0.bundlePaths", [], .missingBundle),
            ("receipts.0.bundlePaths", ["Products/Unit.xctest", "Extra.xctest"], .unexpectedBundle),
            ("receipts.0.bundlePaths", ["Products/Unit.xctest", "Products/Unit.xctest"], .duplicateBundle),
            ("receipts.0.tests", [], .zeroTests),
            ("receipts.0.tests", [tests[0]], .missingTests),
            ("receipts.0.tests", tests + [tests[0]], .duplicateTests),
            ("receipts.0.tests.0.identity.testIdentifier", "unexpected", .unexpectedTests)
        ]
        for (path, value, issue) in probes {
            let result = try assess(base, [(path, value)])
            #expect(result.verdict == .unableToVerify)
            #expect(result.diagnostics.contains { $0.issue == issue })
        }
        let allSkipped = try assess(base, [("receipts.0.tests.0.outcome", "skipped"), ("receipts.0.tests.1.outcome", "skipped")])
        #expect(allSkipped.verdict == .unableToVerify)
        #expect(allSkipped.diagnostics.contains { $0.issue == .allSkipped })
        // Same identities in separate configurations pass; sharing them in one does not.
        let overlap = try assess(base, [("required.2.manifest.configuration", "Debug")], rehash: true)
        #expect(overlap.diagnostics.contains { $0.issue == .overlappingRequirements })
    }
    @Test func failuresSurviveRecoveryPassMissingEvidenceAndControllerRestart() throws {
        let base = try corpus().cases[1]
        let passed = try assess(base, [("receipts.0.tests.0.outcome", "passed")])
        #expect(passed.verdict == .failed)
        #expect(passed.diagnostics.contains { $0.issue == .outcomeMismatch })
        #expect(try assess(base, [("receipts", [])]).verdict == .failed)
        let oldFailure = base.authority.attempts[0]
        var records = try JSONSerialization.jsonObject(with: JSONEncoder().encode(base.authority.attempts)) as! [[String: Any]]
        var old = try JSONSerialization.jsonObject(with: JSONEncoder().encode(oldFailure)) as! [String: Any]
        var assignment = old["assignment"] as! [String: Any], identity = assignment["identity"] as! [String: Any]
        var run = identity["run"] as! [String: Any], controller = run["controller"] as! [String: Any]
        controller["epoch"] = 0; run["controller"] = controller; identity["run"] = run
        assignment["identity"] = identity; old["assignment"] = assignment
        records[0]["outcome"] = "succeeded"; records.append(old)
        let recovered = try assess(base, [("authority.attempts", records), ("receipts.0.tests.0.outcome", "passed")])
        #expect(recovered.verdict == .failed)
        // A parsed actual failure cannot become a pass just because its marker claims success.
        #expect(try assess(base, [("authority.attempts.0.outcome", "succeeded")]).verdict == .failed)
        let incompleteFailure = try assess(base, [("receipts.0.tests.1.identity.testIdentifier", "unexpected")])
        #expect(incompleteFailure.verdict == .failed)
    }
    @Test func requirementsFailClosedBeforeReceiptsAreConsidered() throws {
        let base = try corpus().cases[0]
        let probes: [(String, Any)] = [
            ("required", []), ("candidateTree", ""), ("plan", ""), ("authority.controller.epoch", 2),
            ("required.0.manifest.version", 2), ("required.0.manifest.candidateTree", "wrong"),
            ("required.0.manifest.plan", "wrong"), ("required.0.manifest.configuration", ""),
            ("required.0.manifest.partition.identifier", ""), ("required.0.currentAttempt.generation", 0),
            ("required.0.currentAttempt.run.controller.epoch", 2), ("required.0.currentAttempt.partitionID", "wrong"),
            ("required.0.expectedTests", []), ("required.0.manifest.partition.bundlePaths", []),
            ("required.0.expectedTests.0.bundlePath", "other"), ("required.0.expectedTests.0.testIdentifier", ""),
            ("required.0.manifest.partition.testIdentifiers", ["wrong"]),
            ("required.0.manifest.partition.excludedTestIdentifiers", ["Suite/a"]),
            ("required.0.manifestDigest.sha256", String(repeating: "0", count: 64))
        ]
        for (path, value) in probes {
            #expect(try assess(base, [(path, value)], rehash: !path.contains("manifestDigest")).verdict == .unableToVerify, "\(path)")
        }
    }
    @Test func nativeAuthorityMarkersAreRequiredAndExpiryCannotBeRevivedByReceipt() throws {
        let base = try corpus().cases[0]
        var authority = try AttemptAuthority(controller: base.run.controller)
        let owner = base.receipts[0].owner
        func request() -> ResultGateRequest {
            ResultGateRequest(run: base.run, candidateTree: base.candidateTree, plan: base.plan,
                required: base.required, authority: authority.snapshot, receipts: base.receipts)
        }
        _ = authority.apply(.heartbeat(owner.machine), clock: FixedMonotonicClock(nanoseconds: 0))
        for required in base.required {
            let id = required.currentAttempt
            #expect(authority.apply(AttemptEvent(atNanoseconds: 0,
                action: .assign(AttemptAssignment(identity: id, owner: owner)))).rejection == nil)
            _ = authority.apply(AttemptEvent(atNanoseconds: 0, action: .start(id)))
            #expect(ResultCompletenessPolicy.evaluate(request()).verdict == .unableToVerify)
            _ = authority.apply(AttemptEvent(atNanoseconds: 0, action: .complete(id, .succeeded)))
            _ = authority.apply(AttemptEvent(atNanoseconds: 0, action: .cleanupConfirmed(id, owner)))
        }
        #expect(ResultCompletenessPolicy.evaluate(request()).verdict == .passed)
        // Another worker going away cannot erase already completed valid partitions.
        _ = authority.apply(AttemptEvent(atNanoseconds: 100_000_000_000, action: .disconnect(owner.machine)))
        #expect(ResultCompletenessPolicy.evaluate(request()).verdict == .passed)
        authority = try AttemptAuthority(controller: base.run.controller)
        _ = authority.apply(AttemptEvent(atNanoseconds: 0, action: .heartbeat(owner.machine)))
        _ = authority.apply(AttemptEvent(atNanoseconds: 0,
            action: .assign(AttemptAssignment(identity: base.required[0].currentAttempt, owner: owner))))
        _ = authority.apply(AttemptEvent(atNanoseconds: 90_000_000_000, action: .tick))
        #expect(ResultCompletenessPolicy.evaluate(request()).verdict == .unableToVerify)
    }
    /// B-03 / D-05: Control restarts mid-gate; the success it kept from the earlier epoch still counts.
    private func restartedGate() throws -> (request: ResultGateRequest, interrupted: AttemptIdentity) {
        let base = try corpus().cases[0], owner = base.receipts[0].owner
        let before = base.run.controller
        let after = ControllerIdentity(machine: before.machine, instanceID: before.instanceID, epoch: before.epoch + 1)
        let oldRun = base.run, newRun = RunIdentity(controller: after, runID: base.run.runID)
        let kept = AttemptIdentity(run: oldRun, partitionID: "units-1", generation: 1)
        let interrupted = AttemptIdentity(run: oldRun, partitionID: "residual-debug", generation: 1)
        let retried = AttemptIdentity(run: newRun, partitionID: "residual-debug", generation: 2)
        let fresh = AttemptIdentity(run: newRun, partitionID: "units-release", generation: 1)
        var authority = try AttemptAuthority(controller: before)
        func apply(_ action: AttemptAction) -> AttemptRejection? {
            authority.apply(AttemptEvent(atNanoseconds: 0, action: action)).rejection
        }
        func run(_ id: AttemptIdentity) {
            #expect(apply(.assign(AttemptAssignment(identity: id, owner: owner))) == nil)
            #expect(apply(.start(id)) == nil)
            #expect(apply(.complete(id, .succeeded)) == nil)
            #expect(apply(.cleanupConfirmed(id, owner)) == nil)
        }
        #expect(apply(.heartbeat(owner.machine)) == nil)
        run(kept)
        #expect(apply(.assign(AttemptAssignment(identity: interrupted, owner: owner))) == nil)
        #expect(apply(.start(interrupted)) == nil)
        #expect(apply(.controllerChanged(after)) == nil)
        // Fencing is unchanged: the interrupted attempt's delayed success is refused,
        // and the kept success cannot be re-assigned in the new epoch.
        #expect(apply(.complete(interrupted, .succeeded)) == .wrongController)
        #expect(apply(.cleanupConfirmed(interrupted, owner)) == nil)
        #expect(apply(.assign(AttemptAssignment(identity: AttemptIdentity(run: newRun, partitionID: "units-1",
            generation: 2), owner: owner))) == .retryNotAllowed)
        run(retried); run(fresh)
        let current = [kept, retried, fresh]
        let required = zip(base.required, current).map { item, id in
            RequiredResultPartition(manifest: item.manifest, manifestDigest: item.manifestDigest,
                currentAttempt: id, expectedTests: item.expectedTests)
        }
        let receipts = zip(base.receipts, current).map { r, id in
            ResultReceipt(attempt: id, owner: r.owner, manifestDigest: r.manifestDigest, candidateTree: r.candidateTree,
                plan: r.plan, configuration: r.configuration, environment: r.environment,
                bundlePaths: r.bundlePaths, tests: r.tests)
        }
        return (ResultGateRequest(run: newRun, candidateTree: base.candidateTree, plan: base.plan,
            required: required, authority: authority.snapshot, receipts: receipts), interrupted)
    }
    @Test func keptSuccessFromAnEarlierEpochOfTheSameMachineAndRunCompletesTheGate() throws {
        let (request, _) = try restartedGate()
        let result = ResultCompletenessPolicy.evaluate(request)
        #expect(result.verdict == .passed, "\(result.diagnostics)")
        #expect(result.executedTests == 5)
        #expect(!result.authorizesWholeRunProof && !result.authorizesRemoteLanding)
    }
    @Test func keptResultsFromAnotherMachineInstanceRunOrLaterEpochAreRefused() throws {
        let (request, _) = try restartedGate()
        let probes: [(String, Any)] = [
            ("required.0.currentAttempt.run.controller.machine.installationID", UUID().uuidString),
            ("required.0.currentAttempt.run.controller.instanceID", UUID().uuidString),
            ("required.0.currentAttempt.run.runID", UUID().uuidString),
            ("required.0.currentAttempt.run.controller.epoch", Int(request.run.controller.epoch) + 1)
        ]
        for (path, value) in probes {
            let receipt = "receipts.0.attempt" + path.dropFirst("required.0.currentAttempt".count)
            let result = try assess(request, [(path, value), (receipt, value)])
            #expect(result.verdict == .unableToVerify, "\(path)")
            #expect(result.diagnostics.contains { $0.issue == .invalidRequirements && $0.partitionID == "units-1" },
                "\(path)")
        }
    }
    @Test func supersededOrFencedAttemptsFromAnEarlierEpochAreRefused() throws {
        let (request, interrupted) = try restartedGate()
        let encoder = JSONEncoder()
        // The attempt cut off by the restart cannot be named as the partition's current result.
        let named = try assess(request, [
            ("required.1.currentAttempt", try JSONSerialization.jsonObject(with: encoder.encode(interrupted))),
            ("receipts.1.attempt", try JSONSerialization.jsonObject(with: encoder.encode(interrupted)))])
        #expect(named.verdict == .unableToVerify)
        #expect(named.diagnostics.contains { $0.issue == .unauthorizedAttempt && $0.partitionID == "residual-debug" })
        // A later epoch's attempt for the kept partition supersedes it, whatever its generation.
        let records = try JSONSerialization.jsonObject(with: encoder.encode(request.authority.attempts)) as! [[String: Any]]
        let later = replacing(records[0], ["assignment", "identity", "run", "controller", "epoch"][...],
            Int(request.run.controller.epoch)) as! [String: Any]
        let superseded = try assess(request, [("authority.attempts", records + [later])])
        #expect(superseded.verdict == .unableToVerify)
        #expect(superseded.diagnostics.contains { $0.issue == .unauthorizedAttempt && $0.partitionID == "units-1" })
        // A receipt for the kept partition that names the new epoch is stale.
        let stale = try assess(request, [("receipts.0.attempt.run.controller.epoch", Int(request.run.controller.epoch))])
        #expect(stale.diagnostics.contains { $0.issue == .staleAttempt && $0.partitionID == "units-1" })
    }
    /// The Studio verifier's export and the Worker carve whole `Target/Class` suites, while the expected tests and the
    /// receipt stay individual tests, often Xcode's `test://` URLs.
    @Test func aCarveNamingItsWholeSuitesCompletesTheGateAndOtherSelectorsAreRefused() throws {
        let base = try corpus().cases[0]
        func url(_ name: String) -> String { "test://com.apple.xcode/Project/Unit/" + name }
        let tests = ["Suite/a", "Suite/b"].map { url($0) }
        func gate(_ selectors: [String], expected: [String] = tests, received: [String] = tests) throws -> ResultCompleteness {
            let request = try altered(base, [("required.0.manifest.partition.testIdentifiers", selectors),
                                             ("required.0.expectedTests.0.testIdentifier", expected[0]),
                                             ("required.0.expectedTests.1.testIdentifier", expected[1]),
                                             ("receipts.0.tests.0.identity.testIdentifier", received[0]),
                                             ("receipts.0.tests.1.identity.testIdentifier", received[1])], rehash: true)
            // The Worker's receipt names the product it ran: the same, re-sealed manifest.
            let digest = try JSONSerialization.jsonObject(with: JSONEncoder().encode(request.required[0].manifestDigest))
            return try assess(request, [("receipts.0.manifestDigest", digest)])
        }
        let whole = try gate(["Unit/Suite"])
        #expect(whole.verdict == .passed, "\(whole.diagnostics)")
        #expect(whole.executedTests == 5)
        // Exactly the tests still completes it, as before.
        #expect(try gate(tests).verdict == .passed)
        // A selector that is not exactly the tests' suites, or tests with no suite to name, are refused.
        for selectors in [["Unit/Other"], ["Unit/Suite", "Unit/Other"], ["Suite"], ["Project/Unit"], [url("Suite/a")]] {
            let result = try gate(selectors)
            #expect(result.diagnostics.contains { $0.issue == .invalidRequirements && $0.partitionID == "units-1" }, "\(selectors)")
        }
        let unnamed = try gate(["Unit/Suite"], expected: ["Suite/a", "Suite/b"], received: ["Suite/a", "Suite/b"])
        #expect(unnamed.diagnostics.contains { $0.issue == .invalidRequirements }, "\(unnamed.diagnostics)")
        let emptyClass = try gate(["Unit/"], expected: [url("/a"), url("/b")], received: [url("/a"), url("/b")])
        #expect(emptyClass.verdict == .unableToVerify)
        // The suite carve still judges every test: one missing from the receipt is not covered by its suite.
        let missing = try gate(["Unit/Suite"], received: [tests[0], url("Suite/c")])
        #expect(missing.diagnostics.contains { $0.issue == .missingTests } && missing.diagnostics.contains { $0.issue == .unexpectedTests })
    }
    @Test func duplicateAndNewerAuthorityAndInvalidSelectionRefusePass() throws {
        let base = try corpus().cases[0]
        let records = try JSONSerialization.jsonObject(with: JSONEncoder().encode(base.authority.attempts)) as! [[String: Any]]
        #expect(try assess(base, [("authority.attempts", records + [records[0]])]).verdict == .unableToVerify)
        var newer = records[0]
        newer = replacing(newer, ["assignment", "identity", "generation"][...], 2) as! [String: Any]
        #expect(try assess(base, [("authority.attempts", records + [newer])]).verdict == .unableToVerify)
        let requirements = try JSONSerialization.jsonObject(with: JSONEncoder().encode(base.required)) as! [Any]
        let tests = try JSONSerialization.jsonObject(with: JSONEncoder().encode(base.required[0].expectedTests)) as! [Any]
        let probes: [(String, Any)] = [
            ("required", requirements + [requirements[0]]),
            ("required.0.expectedTests", tests + [tests[0]]),
            ("required.0.manifest.partition.bundlePaths", ["Products/Unit.xctest", "Products/Unit.xctest"]),
            ("required.0.manifest.partition.bundlePaths", ["../escape"]),
            ("required.0.manifest.partition.testIdentifiers", ["Suite/a", "Suite/a"]),
            ("required.0.manifest.partition.excludedTestIdentifiers", ["x", "x"])
        ]
        for (path, value) in probes {
            #expect(try assess(base, [(path, value)], rehash: true).verdict == .unableToVerify)
        }
        let parsed = try assess(base, [("receipts.0.tests.0.outcome", "failed")])
        #expect(parsed.verdict == .failed)
        #expect(parsed.diagnostics.contains { $0.issue == .outcomeMismatch })
    }
    @Test func explicitPublicValuesMatchDecodedReceiptContract() throws {
        let base = try corpus().cases[0], r = base.receipts[0], q = base.required[0]
        let tests = r.tests.map { test in
            ResultTest(identity: ResultTestIdentity(bundlePath: test.identity.bundlePath,
                testIdentifier: test.identity.testIdentifier), outcome: test.outcome)
        }
        let receipt = ResultReceipt(attempt: r.attempt, owner: r.owner, manifestDigest: r.manifestDigest,
            candidateTree: r.candidateTree, plan: r.plan, configuration: r.configuration,
            environment: r.environment, bundlePaths: r.bundlePaths, tests: tests)
        #expect(receipt == r)
        #expect(RequiredResultPartition(manifest: q.manifest, manifestDigest: q.manifestDigest,
            currentAttempt: q.currentAttempt, expectedTests: q.expectedTests) == q)
    }
    @Test func replayIsDeterministicVersionedAndEffectFree() async throws {
        let data = try Data(contentsOf: fixtureURL), effects = ResultEffects()
        let environment = env(data, effects: effects)
        let replay = environment.replayResults(fixtureURL)
        #expect(replay.cases.count == 5 && replay.issue == nil)
        #expect(try replay.json() == environment.replayResults(fixtureURL).json())
        #expect(env(nil).replayResults(fixtureURL).issue == .unreadable)
        #expect(env(Data("{bad".utf8)).replayResults(fixtureURL).issue == .malformed)
        let future = try JSONEncoder().encode(ResultFixture(version: 2, cases: try corpus().cases))
        #expect(env(future).replayResults(fixtureURL).issue == .unsupportedVersion)
        #expect(env(data, now: 9).replayResults(fixtureURL).issue == .clockBeforeObservation)
        #expect(await effects.calls == 0)
        #expect(try JSONDecoder().decode(ResultFixture.self, from: JSONEncoder().encode(corpus())) == corpus())
    }
}
