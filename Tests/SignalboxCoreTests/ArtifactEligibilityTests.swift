import Foundation
import Testing
@testable import SignalboxCore

private let digestA = ArtifactDigest(content: Data("compiled-tests".utf8))
private let digestB = ArtifactDigest(content: Data("tampered".utf8))
private let artifactURL = URL(fileURLWithPath: "/supplied/fixtures/artifacts.json")
private let artifactEnvironment = ArtifactEnvironment(sdk: "iphonesimulator27.2", architecture: "arm64",
    xcodeVersion: "27.2", xcodeBuild: "18C99", runtimeIdentifier: "ios-27.2", runtimeBuild: "24C101",
    modelIdentifier: "iPhone-17", verifierVersion: "verify-20261206")
private let artifactCapabilities = WorkerCapabilities(architecture: "arm64", operatingSystemVersion: "27.2",
    operatingSystemBuild: "26C1", xcodeVersion: "27.2", xcodeBuild: "18C99",
    simulators: [SimulatorCapability(runtimeIdentifier: "ios-27.2", runtimeBuild: "24C101", modelIdentifiers: ["iPhone-17"])],
    verifierVersion: "verify-20261206", protocolVersion: ProtocolVersion(), availableStorageBytes: 1_000_000,
    capacities: [ResourceCapacity(poolKind: "simulator", count: 1)], allowedWorkKinds: WorkKind.allCases)
private let artifactEntries: [ArtifactEntry] = [
    ArtifactEntry(path: "Products", kind: .directory, mode: 0o755),
    ArtifactEntry(path: "Products/Unit.xctest", kind: .directory, mode: 0o755),
    ArtifactEntry(path: "Products/Unit.xctest/Tests", kind: .file, digest: digestA, mode: 0o755),
    ArtifactEntry(path: "Tests.xctestrun", kind: .file, digest: ArtifactDigest(content: Data("test-description".utf8))),
    ArtifactEntry(path: "Resources.json", kind: .file, digest: ArtifactDigest(content: Data("fixture".utf8))),
    ArtifactEntry(path: "Products/current", kind: .symbolicLink, mode: 0o777, linkTarget: "Unit.xctest")
]
private func artifactManifest(kind: WorkKind = .simulatorUnit, entries: [ArtifactEntry] = artifactEntries,
                              pathSensitive: Bool = false, hardwareSpecific: Bool = false) -> ArtifactManifest {
    ArtifactManifest(candidateTree: String(repeating: "a", count: 40), plan: "Full", configuration: "Debug",
        environment: artifactEnvironment, xctestrunPath: "Tests.xctestrun", requiredPaths: ["Resources.json"], entries: entries,
        partition: ArtifactPartition(identifier: "units-1", kind: kind, bundlePaths: ["Products/Unit.xctest"],
            testIdentifiers: ["UnitTests/Suite"]), pathSensitive: pathSensitive, hardwareSpecific: hardwareSpecific)
}
private func artifactRequest(_ m: ArtifactManifest, location: ArtifactExecutionLocation = .remote,
                             proof: ArtifactRemoteEvidence? = nil) throws -> ArtifactEligibilityRequest {
    let digest = try m.digest()
    return ArtifactEligibilityRequest(manifestDigest: digest, candidateTree: m.candidateTree, plan: m.plan,
        configuration: m.configuration, partition: m.partition, environment: m.environment, location: location,
        remoteEvidence: proof ?? ArtifactRemoteEvidence(manifestDigest: digest, relocationVerified: true))
}
private func evaluate(_ m: ArtifactManifest = artifactManifest(), inventory: [ArtifactEntry]? = nil,
                      request: ArtifactEligibilityRequest? = nil, capabilities: WorkerCapabilities = artifactCapabilities) throws -> ArtifactEligibility {
    try ArtifactEligibilityPolicy.evaluate(manifest: m, inventory: inventory ?? m.entries,
        request: request ?? artifactRequest(m), capabilities: capabilities)
}
// Mutate serialized inputs to exercise the public decode boundary as well as construction.
private func changed<T: Codable>(_ input: T, _ path: String, _ value: Any?) throws -> T {
    func update(_ object: Any, _ keys: ArraySlice<String>) -> Any {
        guard let key = keys.first else { return value ?? NSNull() }
        if var array = object as? [Any], let index = Int(key) {
            array[index] = update(array[index], keys.dropFirst()); return array
        }
        var dictionary = object as! [String: Any]
        if keys.count == 1 && value == nil { dictionary.removeValue(forKey: key) }
        else { dictionary[key] = update(dictionary[key] ?? NSNull(), keys.dropFirst()) }
        return dictionary
    }
    let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(input))
    return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject:
        update(object, path.split(separator: ".").map(String.init)[...])))
}
private struct ArtifactReader: FixtureReader {
    let data: Data?
    func read(_ url: URL) throws -> Data {
        guard let data else { throw FixtureOnlyEffects.Disabled.fixtureOnly }; return data
    }
}
private actor ArtifactEffects: FixtureTransport, ArtifactExecutor {
    var calls = 0
    func send(_ data: Data) { calls += 1 }
    func execute(_ request: ArtifactExecutionRequest) { calls += 1 }
}
private func artifactFixtureEnvironment(_ data: Data?, effects: ArtifactEffects = ArtifactEffects()) -> FixtureEnvironment {
    FixtureEnvironment(clock: FixedMonotonicClock(nanoseconds: 125),
        roots: FixtureRoots(fixtures: artifactURL.deletingLastPathComponent(), artifacts: URL(fileURLWithPath: "/supplied/products"),
            evidence: URL(fileURLWithPath: "/supplied/evidence")),
        processIdentity: ProcessIdentity(machineID: "private-machine", bootID: "boot", processID: 1, startNanoseconds: 1),
        transport: effects, executor: effects, reader: ArtifactReader(data: data))
}

@Suite struct ArtifactEligibilityTests {
    @Test func digestUsesSHA256AndRejectsInvalidDecodedValues() throws {
        #expect(ArtifactDigest(content: Data()).sha256 == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(try ArtifactDigest(sha256: digestA.sha256) == digestA)
        for value in ["", String(repeating: "A", count: 64), String(repeating: "z", count: 64), String(repeating: "a", count: 63)] {
            #expect(throws: ArtifactRejection.invalidDigest) { try ArtifactDigest(sha256: value) }
            #expect(throws: ArtifactRejection.invalidDigest) { try changed(digestA, "sha256", value) }
        }
    }

    @Test func completeMatchingInventoryIsEligibleAndRoundTrips() throws {
        let m = artifactManifest()
        let request = try artifactRequest(m)
        let result = try evaluate(m, request: request)
        #expect(result.eligible && result.rejection == nil && result.path == nil)
        #expect(result.manifestDigest == request.manifestDigest)
        #expect(result.partitionID == "units-1")
        #expect(try JSONDecoder().decode(ArtifactManifest.self, from: JSONEncoder().encode(m)) == m)
        let local = try artifactRequest(m, location: .local)
        #expect(try evaluate(m, request: changed(local, "remoteEvidence", nil)).eligible)
    }

    @Test func digestBindsEveryManifestFieldAndRejectsTampering() throws {
        let m = artifactManifest()
        let fields: [(String, Any)] = [
            ("version", 2), ("candidateTree", "other-tree"), ("plan", "Smoke"), ("configuration", "Release"),
            ("environment.sdk", "other-sdk"), ("environment.architecture", "x86_64"),
            ("environment.xcodeVersion", "27.3"), ("environment.xcodeBuild", "18C100"),
            ("environment.runtimeIdentifier", "other-runtime"), ("environment.runtimeBuild", "other-build"),
            ("environment.modelIdentifier", "other-model"), ("environment.verifierVersion", "other-verifier"),
            ("environment.protocolMajor", 2), ("xctestrunPath", "other.xctestrun"),
            ("requiredPaths", ["Other.json"]), ("entries.2.digest.sha256", digestB.sha256),
            ("entries.2.mode", 0o644), ("entries.2.path", "Other"), ("entries.5.linkTarget", "Other"),
            ("partition.identifier", "units-2"), ("partition.kind", "simulatorUI"), ("partition.bundlePaths", ["Other.xctest"]),
            ("partition.testIdentifiers", ["Other/Suite"]), ("partition.excludedTestIdentifiers", ["Other/Test"]),
            ("partition.isResidual", true), ("pathSensitive", true), ("hardwareSpecific", true)]
        for (path, value) in fields {
            let tampered = try changed(m, path, value)
            #expect(try tampered.digest() != m.digest(), "unbound field: \(path)")
            #expect(try evaluate(tampered, request: artifactRequest(m)).rejection ==
                (path == "version" ? .unsupportedManifestVersion : .manifestDigestMismatch))
        }
    }

    @Test func exactExpectedCandidatePlanConfigurationAndSelectionAreRequired() throws {
        let m = artifactManifest(), request = try artifactRequest(artifactManifest())
        for (path, value, reason): (String, Any, ArtifactRejection) in [
            ("candidateTree", "other", .candidateMismatch), ("plan", "Smoke", .planMismatch),
            ("configuration", "Release", .configurationMismatch), ("partition.identifier", "other", .partitionMismatch),
            ("partition.testIdentifiers", ["Other/Suite"], .partitionMismatch),
            ("partition.excludedTestIdentifiers", ["Other/Test"], .partitionMismatch),
            ("partition.isResidual", true, .partitionMismatch), ("environment.sdk", "other", .environmentMismatch)] {
            #expect(try evaluate(m, request: changed(request, path, value)).rejection == reason)
        }
        let residual = try changed(changed(m, "partition.testIdentifiers", []), "partition.isResidual", true)
        #expect(try evaluate(residual).eligible)
    }

    @Test func malformedManifestAndEntryShapesFailClosed() throws {
        let m = artifactManifest()
        for (path, value): (String, Any) in [
            ("candidateTree", " "), ("plan", ""), ("configuration", ""), ("partition.identifier", ""),
            ("environment.sdk", ""), ("environment.architecture", ""), ("environment.xcodeVersion", ""),
            ("environment.xcodeBuild", ""), ("environment.verifierVersion", ""), ("partition.bundlePaths", []),
            ("partition.bundlePaths", ["Products/Unit.xctest", "Products/Unit.xctest"]), ("partition.testIdentifiers", []),
            ("partition.testIdentifiers", ["A", "A"]), ("partition.testIdentifiers", [""]),
            ("partition.excludedTestIdentifiers", ["A", "A"]), ("partition.excludedTestIdentifiers", [""]),
            ("partition.excludedTestIdentifiers", ["UnitTests/Suite"]), ("xctestrunPath", "Products"),
            ("partition.bundlePaths", ["Resources.json"])] {
            #expect(try evaluate(changed(m, path, value)).rejection == .invalidManifest, "\(path)")
        }
        for (path, value): (String, Any?) in [
            ("entries.2.digest", nil), ("entries.2.linkTarget", "Resources.json"), ("entries.2.mode", 0o4755),
            ("entries.0.digest", ["sha256": digestA.sha256]), ("entries.0.linkTarget", "Resources.json"),
            ("entries.5.digest", ["sha256": digestA.sha256]), ("entries.5.linkTarget", nil)] {
            #expect(try evaluate(changed(m, path, value)).rejection == .invalidEntry)
        }
        #expect(try evaluate(artifactManifest(entries: artifactEntries + [artifactEntries[0]])).rejection == .duplicateEntry)
    }

    @Test func declaredPathsAndLinkResolutionStayInsideSuppliedRoot() throws {
        let m = artifactManifest()
        for path in ["", "/tmp/secret", "../secret", "Products/../secret", "./Products", "Products//Tests", "Products/", "a\\b", "a\nb", "a\u{7f}b"] {
            #expect(!ArtifactPathPolicy.isDeclaredRelativePath(path))
            #expect(try evaluate(changed(m, "entries.2.path", path)).rejection == .unsafePath)
            #expect(try evaluate(changed(m, "requiredPaths", [path])).rejection == .unsafePath)
            let inventory = try changed(artifactEntries[2], "path", path)
            #expect(try evaluate(m, inventory: artifactEntries + [inventory]).rejection == .unsafePath)
        }
        for target in ["", "/tmp/secret", "../../secret", "Unit.xctest/../../../secret", "a\\b", "a\nb", "a\u{7f}b", "Unit.xctest//Tests", ".."] {
            #expect(try evaluate(changed(m, "entries.5.linkTarget", target)).rejection == .escapingLink)
        }
        #expect(ArtifactPathPolicy.resolvedLink(path: "../bad", target: "x") == nil)
        #expect(ArtifactPathPolicy.resolvedLink(path: "Products/link", target: "./Unit.xctest/../Unit.xctest") == "Products/Unit.xctest")
        #expect(try evaluate(changed(m, "entries.5.linkTarget", "./Unit.xctest/../Unit.xctest")).eligible)
        #expect(try evaluate(changed(m, "entries.5.linkTarget", "missing")).rejection == .undeclaredPath)
        #expect(try evaluate(changed(m, "requiredPaths", ["missing"])).rejection == .undeclaredPath)
        #expect(try evaluate(changed(m, "entries.5.linkTarget", "current")).rejection == .linkCycle)
        let chain = ArtifactEntry(path: "alias", kind: .symbolicLink, mode: 0o777, linkTarget: "Products/current")
        #expect(try evaluate(artifactManifest(entries: artifactEntries + [chain])).eligible)
        let descendant = ArtifactEntry(path: "Products/current/Tests", kind: .file, digest: digestA)
        #expect(try evaluate(artifactManifest(entries: artifactEntries + [descendant])).rejection == .linkAncestor)
        let underFile = ArtifactEntry(path: "Resources.json/child", kind: .file, digest: digestA)
        #expect(try evaluate(artifactManifest(entries: artifactEntries + [underFile])).rejection == .linkAncestor)
        let cycle = try changed(m, "entries.5.linkTarget", "../alias")
        #expect(try evaluate(artifactManifest(entries: cycle.entries + [chain])).rejection == .linkCycle)
    }

    @Test func inventoryIsCompleteVerifiedAndExact() throws {
        let m = artifactManifest()
        let missing = try evaluate(m, inventory: Array(artifactEntries.dropLast()))
        #expect(missing.rejection == .missingEntry && missing.path == "Products/current")
        #expect(try evaluate(m, inventory: changed(m, "entries.2.digest", nil).entries).rejection == .unverifiedEntry)
        #expect(try evaluate(m, inventory: changed(m, "entries.2.digest.sha256", digestB.sha256).entries).rejection == .entryDigestMismatch)
        #expect(try evaluate(m, inventory: changed(m, "entries.2.mode", 0o644).entries).rejection == .entryMetadataMismatch)
        #expect(try evaluate(m, inventory: changed(m, "entries.5.linkTarget", "missing").entries).rejection == .entryMetadataMismatch)
        #expect(try evaluate(m, inventory: changed(m, "entries.0.kind", "file").entries).rejection == .entryMetadataMismatch)
        #expect(try evaluate(m, inventory: artifactEntries + [artifactEntries[0]]).rejection == .duplicateEntry)
        #expect(try evaluate(m, inventory: artifactEntries + [ArtifactEntry(path: "undeclared", kind: .file, digest: digestA)]).rejection == .unexpectedEntry)
    }

    @Test func exactCapabilitiesAndSimulatorKindsDetermineCompatibility() throws {
        for (path, value, reason): (String, Any, ArtifactRejection) in [
            ("architecture", "x86_64", .architectureMismatch), ("xcodeBuild", "18C100", .xcodeMismatch),
            ("xcodeVersion", "27.3", .xcodeMismatch), ("verifierVersion", "old", .verifierMismatch),
            ("protocolVersion.major", 2, .protocolMismatch), ("simulators", [], .runtimeMismatch),
            ("simulators.0.runtimeBuild", "other", .runtimeMismatch), ("simulators.0.runtimeIdentifier", "other", .runtimeMismatch),
            ("simulators.0.modelIdentifiers", ["other"], .modelMismatch), ("capacities.0.count", 0, .noSimulatorCapacity),
            ("capacities.0.poolKind", "other", .noSimulatorCapacity), ("allowedWorkKinds", ["simulatorUI"], .workKindNotAllowed)] {
            #expect(try evaluate(capabilities: changed(artifactCapabilities, path, value)).rejection == reason, "\(path)")
        }
        #expect(try evaluate(changed(artifactManifest(), "environment.protocolMajor", 2),
            capabilities: changed(artifactCapabilities, "protocolVersion.major", 2)).rejection == .protocolMismatch)
        #expect(try evaluate(changed(artifactManifest(), "environment.modelIdentifier", nil)).rejection == .modelMismatch)
    }

    @Test func remoteEvidenceIsExactAndCannotAuthorizePointerOrDeviceWork() throws {
        for (kind, reason): (WorkKind, ArtifactRejection) in [(.localPointerUI, .remotePointerUI), (.attachedPhysicalDevice, .remotePhysicalDevice)] {
            let m = artifactManifest(kind: kind)
            #expect(try evaluate(m).rejection == reason)
            #expect(try evaluate(m, request: artifactRequest(m, location: .local)).eligible)
        }
        let m = artifactManifest()
        let request = try artifactRequest(m)
        #expect(try evaluate(m, request: changed(request, "remoteEvidence", nil)).rejection == .relocationUnverified)
        #expect(try evaluate(m, request: changed(request, "remoteEvidence.relocationVerified", false)).rejection == .relocationUnverified)
        #expect(try evaluate(m, request: changed(request, "remoteEvidence.manifestDigest.sha256", digestB.sha256)).rejection == .proofDigestMismatch)
        for (subject, reason, flag) in [
            (artifactManifest(kind: .simulatorUI), ArtifactRejection.simulatorUIUnverified, "simulatorUIVerified"),
            (artifactManifest(pathSensitive: true), .pathSensitivityUnverified, "pathSensitivityVerified"),
            (artifactManifest(hardwareSpecific: true), .hardwareUnverified, "hardwareVerified")] {
            #expect(try evaluate(subject).rejection == reason)
            #expect(try evaluate(subject, request: changed(artifactRequest(subject), "remoteEvidence.\(flag)", true)).eligible)
            #expect(try evaluate(subject, request: artifactRequest(subject, location: .local)).eligible)
        }
    }

    @Test func artifactReplayUsesRootsClockAndNoEffects() async throws {
        let m = artifactManifest(), effects = ArtifactEffects()
        let fixture = ArtifactFixture(cases: [ArtifactFixtureCase(manifest: m, inventory: artifactEntries,
            request: try artifactRequest(m), capabilities: artifactCapabilities)])
        let subject = artifactFixtureEnvironment(try JSONEncoder().encode(fixture), effects: effects)
        let output = subject.replayArtifacts(artifactURL)
        #expect(output.version == 1 && output.mode == "artifact-fixture" && output.issue == nil)
        #expect(output.cases[0].eligible)
        #expect(output.receivedAtNanoseconds == 125 && output.provenance.path == artifactURL.path)
        #expect(output == subject.replayArtifacts(artifactURL))
        #expect(try output.json() == subject.replayArtifacts(artifactURL).json())
        #expect(await effects.calls == 0)
        #expect(artifactFixtureEnvironment(nil).replayArtifacts(artifactURL).issue == .unreadable)
        for bytes in [Data(), Data("{}".utf8), Data("null".utf8)] {
            #expect(artifactFixtureEnvironment(bytes).replayArtifacts(artifactURL).issue == .malformed)
        }
        let invalidDigest = try JSONSerialization.jsonObject(with: JSONEncoder().encode(fixture)) as! [String: Any]
        let malformed = String(decoding: try JSONSerialization.data(withJSONObject: invalidDigest), as: UTF8.self)
            .replacingOccurrences(of: digestA.sha256, with: "invalid-hash")
        #expect(artifactFixtureEnvironment(Data(malformed.utf8)).replayArtifacts(artifactURL).issue == .malformed)
        let future = ArtifactFixture(version: 2, cases: [])
        #expect(artifactFixtureEnvironment(try JSONEncoder().encode(future)).replayArtifacts(artifactURL).issue == .unsupportedVersion)
        let empty = ArtifactFixture(cases: [])
        #expect(artifactFixtureEnvironment(try JSONEncoder().encode(empty)).replayArtifacts(artifactURL).cases.isEmpty)
    }
}
