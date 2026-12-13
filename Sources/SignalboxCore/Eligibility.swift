import Foundation

public enum ArtifactExecutionLocation: String, Codable, Sendable { case local, remote }

/// Supplied evidence claims, bound to this exact manifest. Native owners establish their truth.
/// This is not a signature, cache admission, local lease or resource-availability receipt.
public struct ArtifactRemoteEvidence: Codable, Sendable, Equatable {
    public let manifestDigest: ArtifactDigest
    public let relocationVerified: Bool
    public let simulatorUIVerified: Bool
    public let pathSensitivityVerified: Bool
    public let hardwareVerified: Bool
    public init(manifestDigest: ArtifactDigest, relocationVerified: Bool, simulatorUIVerified: Bool = false,
                pathSensitivityVerified: Bool = false, hardwareVerified: Bool = false) {
        self.manifestDigest = manifestDigest; self.relocationVerified = relocationVerified
        self.simulatorUIVerified = simulatorUIVerified; self.pathSensitivityVerified = pathSensitivityVerified
        self.hardwareVerified = hardwareVerified
    }
}

public struct ArtifactEligibilityRequest: Codable, Sendable, Equatable {
    public let manifestDigest: ArtifactDigest
    public let candidateTree: String
    public let plan: String
    public let configuration: String
    public let partition: ArtifactPartition
    public let environment: ArtifactEnvironment
    public let location: ArtifactExecutionLocation
    public let remoteEvidence: ArtifactRemoteEvidence?
    public init(manifestDigest: ArtifactDigest, candidateTree: String, plan: String, configuration: String,
                partition: ArtifactPartition, environment: ArtifactEnvironment,
                location: ArtifactExecutionLocation, remoteEvidence: ArtifactRemoteEvidence? = nil) {
        self.manifestDigest = manifestDigest; self.candidateTree = candidateTree; self.plan = plan; self.configuration = configuration
        self.partition = partition; self.environment = environment; self.location = location; self.remoteEvidence = remoteEvidence
    }
}

public struct ArtifactEligibility: Codable, Sendable, Equatable {
    public let eligible: Bool
    public let manifestDigest: ArtifactDigest
    public let partitionID: String
    public let rejection: ArtifactRejection?
    /// A declared relative path, not an absolute native filesystem path.
    public let path: String?
}

public enum ArtifactPathPolicy {
    public static func isDeclaredRelativePath(_ path: String) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        return !path.isEmpty && !path.contains("\\") && !path.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 })
            && parts.allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }

    /// Resolve lexically under an imaginary supplied artifact root; never follows a disk link.
    public static func resolvedLink(path: String, target: String) -> String? {
        guard isDeclaredRelativePath(path), !target.isEmpty, !target.hasPrefix("/"), !target.contains("\\"),
              !target.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 }) else { return nil }
        var parts = path.split(separator: "/").dropLast().map(String.init)
        for part in target.split(separator: "/", omittingEmptySubsequences: false) {
            if part == ".." { guard !parts.isEmpty else { return nil }; parts.removeLast() }
            else if part == "." { continue }
            else { guard !part.isEmpty else { return nil }; parts.append(String(part)) }
        }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: "/")
    }
}

public enum ArtifactEligibilityPolicy {
    public static func evaluate(manifest: ArtifactManifest, inventory: [ArtifactEntry],
                                request: ArtifactEligibilityRequest, capabilities: WorkerCapabilities) throws -> ArtifactEligibility {
        let digest = try manifest.digest()
        func result(_ rejection: ArtifactRejection? = nil, _ path: String? = nil) -> ArtifactEligibility {
            ArtifactEligibility(eligible: rejection == nil, manifestDigest: digest,
                partitionID: manifest.partition.identifier, rejection: rejection, path: path)
        }
        guard manifest.version == 1 else { return result(.unsupportedManifestVersion) }
        guard digest == request.manifestDigest else { return result(.manifestDigestMismatch) }
        guard manifest.candidateTree == request.candidateTree else { return result(.candidateMismatch) }
        guard manifest.plan == request.plan else { return result(.planMismatch) }
        guard manifest.configuration == request.configuration else { return result(.configurationMismatch) }
        guard manifest.partition == request.partition else { return result(.partitionMismatch) }
        if let failure = declarationFailure(manifest, digest: digest, inventory: inventory) { return failure }
        let partition = manifest.partition
        let expected = manifest.environment
        guard expected == request.environment else { return result(.environmentMismatch) }
        guard expected.architecture == capabilities.architecture else { return result(.architectureMismatch) }
        guard expected.xcodeBuild == capabilities.xcodeBuild, expected.xcodeVersion == capabilities.xcodeVersion
        else { return result(.xcodeMismatch) }
        guard expected.verifierVersion == capabilities.verifierVersion else { return result(.verifierMismatch) }
        guard expected.protocolMajor == capabilities.protocolVersion.major, expected.protocolMajor == 1
        else { return result(.protocolMismatch) }
        guard capabilities.allowedWorkKinds.contains(partition.kind) else { return result(.workKindNotAllowed) }
        if partition.kind == .simulatorUnit || partition.kind == .simulatorUI {
            guard let runtime = capabilities.simulators.first(where: {
                $0.runtimeIdentifier == expected.runtimeIdentifier && $0.runtimeBuild == expected.runtimeBuild
            }) else { return result(.runtimeMismatch) }
            guard let model = expected.modelIdentifier, runtime.modelIdentifiers.contains(model) else { return result(.modelMismatch) }
            guard capabilities.capacities.contains(where: { $0.poolKind == "simulator" && $0.count > 0 })
            else { return result(.noSimulatorCapacity) }
        }
        if request.location == .remote {
            if partition.kind == .localPointerUI { return result(.remotePointerUI) }
            if partition.kind == .attachedPhysicalDevice { return result(.remotePhysicalDevice) }
            if let proof = request.remoteEvidence, proof.manifestDigest != digest { return result(.proofDigestMismatch) }
            guard request.remoteEvidence?.relocationVerified == true else { return result(.relocationUnverified) }
            if partition.kind == .simulatorUI && request.remoteEvidence?.simulatorUIVerified != true { return result(.simulatorUIUnverified) }
            if manifest.pathSensitive && request.remoteEvidence?.pathSensitivityVerified != true { return result(.pathSensitivityUnverified) }
            if manifest.hardwareSpecific && request.remoteEvidence?.hardwareVerified != true { return result(.hardwareUnverified) }
        }
        return result()
    }

    /// Shared by the offer and eligibility gates. Only compare disk observations when supplied.
    static func declarationFailure(_ manifest: ArtifactManifest, digest: ArtifactDigest,
                                   inventory: [ArtifactEntry]? = nil) -> ArtifactEligibility? {
        func result(_ rejection: ArtifactRejection, _ path: String? = nil) -> ArtifactEligibility {
            ArtifactEligibility(eligible: false, manifestDigest: digest,
                partitionID: manifest.partition.identifier, rejection: rejection, path: path)
        }
        let partition = manifest.partition
        let strings = [manifest.candidateTree, manifest.plan, manifest.configuration, partition.identifier,
                       manifest.environment.sdk, manifest.environment.architecture, manifest.environment.xcodeVersion,
                       manifest.environment.xcodeBuild, manifest.environment.verifierVersion]
        guard strings.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              !partition.bundlePaths.isEmpty,
              partition.isResidual || !partition.testIdentifiers.isEmpty,
              Set(partition.bundlePaths).count == partition.bundlePaths.count,
              Set(partition.testIdentifiers).count == partition.testIdentifiers.count,
              Set(partition.excludedTestIdentifiers).count == partition.excludedTestIdentifiers.count,
              partition.testIdentifiers.allSatisfy({ !$0.isEmpty }), partition.excludedTestIdentifiers.allSatisfy({ !$0.isEmpty }),
              Set(partition.testIdentifiers).isDisjoint(with: partition.excludedTestIdentifiers)
        else { return result(.invalidManifest) }
        var declared: [String: ArtifactEntry] = [:]
        for entry in manifest.entries {
            guard ArtifactPathPolicy.isDeclaredRelativePath(entry.path) else { return result(.unsafePath, entry.path) }
            guard declared[entry.path] == nil else { return result(.duplicateEntry, entry.path) }
            guard entry.mode <= 0o777 else { return result(.invalidEntry, entry.path) }
            switch entry.kind {
            case .file:
                guard entry.digest != nil, entry.linkTarget == nil else { return result(.invalidEntry, entry.path) }
            case .directory:
                guard entry.digest == nil, entry.linkTarget == nil else { return result(.invalidEntry, entry.path) }
            case .symbolicLink:
                guard entry.digest == nil, entry.linkTarget != nil else { return result(.invalidEntry, entry.path) }
            }
            declared[entry.path] = entry
        }
        for entry in manifest.entries {
            var parent = entry.path.split(separator: "/").dropLast().map(String.init)
            while !parent.isEmpty {
                if let ancestor = declared[parent.joined(separator: "/")], ancestor.kind != .directory {
                    return result(.linkAncestor, entry.path)
                }
                parent.removeLast()
            }
            guard entry.kind == .symbolicLink else { continue }
            var visited: Set<String> = [entry.path]
            var link = entry
            while link.kind == .symbolicLink {
                guard let target = ArtifactPathPolicy.resolvedLink(path: link.path, target: link.linkTarget!)
                else { return result(.escapingLink, link.path) }
                guard let next = declared[target] else { return result(.undeclaredPath, target) }
                guard visited.insert(target).inserted else { return result(.linkCycle, entry.path) }
                link = next
            }
        }
        for path in [manifest.xctestrunPath] + manifest.requiredPaths + partition.bundlePaths {
            guard ArtifactPathPolicy.isDeclaredRelativePath(path) else { return result(.unsafePath, path) }
            guard declared[path] != nil else { return result(.undeclaredPath, path) }
        }
        guard declared[manifest.xctestrunPath]?.kind == .file,
              partition.bundlePaths.allSatisfy({ declared[$0]?.kind == .directory }) else { return result(.invalidManifest) }
        guard let inventory else { return nil }
        var observed: [String: ArtifactEntry] = [:]
        for entry in inventory {
            guard ArtifactPathPolicy.isDeclaredRelativePath(entry.path) else { return result(.unsafePath, entry.path) }
            guard observed[entry.path] == nil else { return result(.duplicateEntry, entry.path) }
            guard declared[entry.path] != nil else { return result(.unexpectedEntry, entry.path) }
            observed[entry.path] = entry
        }
        for entry in manifest.entries {
            guard let actual = observed[entry.path] else { return result(.missingEntry, entry.path) }
            guard actual.kind == entry.kind, actual.mode == entry.mode, actual.linkTarget == entry.linkTarget
            else { return result(.entryMetadataMismatch, entry.path) }
            if entry.kind == .file && actual.digest == nil { return result(.unverifiedEntry, entry.path) }
            guard actual.digest == entry.digest else { return result(.entryDigestMismatch, entry.path) }
        }
        return nil
    }
}

public struct ArtifactFixtureCase: Codable, Sendable, Equatable {
    public let manifest: ArtifactManifest
    public let inventory: [ArtifactEntry]
    public let request: ArtifactEligibilityRequest
    public let capabilities: WorkerCapabilities
    public init(manifest: ArtifactManifest, inventory: [ArtifactEntry], request: ArtifactEligibilityRequest, capabilities: WorkerCapabilities) {
        self.manifest = manifest; self.inventory = inventory; self.request = request; self.capabilities = capabilities
    }
}
public struct ArtifactFixture: Codable, Sendable, Equatable {
    public let version: Int
    public let cases: [ArtifactFixtureCase]
    public init(version: Int = 1, cases: [ArtifactFixtureCase]) { self.version = version; self.cases = cases }
}
public struct ArtifactTranscript: Codable, Sendable, Equatable {
    public let version: Int
    public let mode: String
    public let provenance: FixtureProvenance
    public let receivedAtNanoseconds: UInt64
    public let cases: [ArtifactEligibility]
    public let issue: FixtureIssue?
    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}
extension FixtureEnvironment {
    public func replayArtifacts(_ url: URL) -> ArtifactTranscript {
        func transcript(_ cases: [ArtifactEligibility] = [], _ issue: FixtureIssue? = nil) -> ArtifactTranscript {
            ArtifactTranscript(version: 1, mode: "artifact-fixture",
                provenance: FixtureProvenance(kind: "fixture", path: url.standardizedFileURL.path),
                receivedAtNanoseconds: clock.nowNanoseconds(), cases: cases, issue: issue)
        }
        let data: Data
        do { data = try reader.read(url) } catch { return transcript([], .unreadable) }
        let fixture: ArtifactFixture
        do { fixture = try JSONDecoder().decode(ArtifactFixture.self, from: data) }
        catch { return transcript([], .malformed) }
        guard fixture.version == 1 else { return transcript([], .unsupportedVersion) }
        do { return transcript(try fixture.cases.map {
            try ArtifactEligibilityPolicy.evaluate(manifest: $0.manifest, inventory: $0.inventory, request: $0.request, capabilities: $0.capabilities)
        }) } catch { return transcript([], .malformed) }
    }
}
