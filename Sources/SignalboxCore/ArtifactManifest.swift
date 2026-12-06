import CryptoKit
import Foundation

/// Canonical lowercase SHA-256; decoded values have the same validation as constructed ones.
public struct ArtifactDigest: Codable, Sendable, Equatable, Hashable {
    public let sha256: String
    public init(sha256: String) throws {
        guard sha256.utf8.count == 64, sha256.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
        else { throw ArtifactRejection.invalidDigest }
        self.sha256 = sha256
    }
    public init(content: Data) {
        sha256 = SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined()
    }
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(sha256: container.decode(String.self, forKey: .sha256))
    }
}

public enum ArtifactEntryKind: String, Codable, Sendable { case file, directory, symbolicLink }

/// An explicit inventory entry, supplied by the native owner after observing actual bytes/modes.
/// A missing file digest means unverified, never an empty-file checksum.
public struct ArtifactEntry: Codable, Sendable, Equatable {
    public let path: String
    public let kind: ArtifactEntryKind
    public let digest: ArtifactDigest?
    public let mode: UInt16
    public let linkTarget: String?
    public init(path: String, kind: ArtifactEntryKind, digest: ArtifactDigest? = nil,
                mode: UInt16 = 0o644, linkTarget: String? = nil) {
        self.path = path; self.kind = kind; self.digest = digest; self.mode = mode; self.linkTarget = linkTarget
    }
}

public struct ArtifactEnvironment: Codable, Sendable, Equatable {
    public let sdk: String
    public let architecture: String
    public let xcodeVersion: String
    public let xcodeBuild: String
    public let runtimeIdentifier: String?
    public let runtimeBuild: String?
    public let modelIdentifier: String?
    public let verifierVersion: String
    public let protocolMajor: UInt16
    public init(sdk: String, architecture: String, xcodeVersion: String, xcodeBuild: String,
                runtimeIdentifier: String? = nil, runtimeBuild: String? = nil, modelIdentifier: String? = nil,
                verifierVersion: String, protocolMajor: UInt16 = 1) {
        self.sdk = sdk; self.architecture = architecture; self.xcodeVersion = xcodeVersion; self.xcodeBuild = xcodeBuild
        self.runtimeIdentifier = runtimeIdentifier; self.runtimeBuild = runtimeBuild; self.modelIdentifier = modelIdentifier
        self.verifierVersion = verifierVersion; self.protocolMajor = protocolMajor
    }
}

/// Exact include/exclude selection, including the residual partition, is part of the digest.
public struct ArtifactPartition: Codable, Sendable, Equatable {
    public let identifier: String
    public let kind: WorkKind
    public let bundlePaths: [String]
    public let testIdentifiers: [String]
    public let excludedTestIdentifiers: [String]
    public let isResidual: Bool
    public init(identifier: String, kind: WorkKind, bundlePaths: [String], testIdentifiers: [String],
                excludedTestIdentifiers: [String] = [], isResidual: Bool = false) {
        self.identifier = identifier; self.kind = kind; self.bundlePaths = bundlePaths
        self.testIdentifiers = testIdentifiers; self.excludedTestIdentifiers = excludedTestIdentifiers; self.isResidual = isResidual
    }
}

/// Pure immutable description. No filesystem, extraction, signature or cache operation occurs here.
public struct ArtifactManifest: Codable, Sendable, Equatable {
    public let version: Int
    public let candidateTree: String
    public let plan: String
    public let configuration: String
    public let environment: ArtifactEnvironment
    public let xctestrunPath: String
    public let requiredPaths: [String]
    public let entries: [ArtifactEntry]
    public let partition: ArtifactPartition
    public let pathSensitive: Bool
    public let hardwareSpecific: Bool
    public init(version: Int = 1, candidateTree: String, plan: String, configuration: String,
                environment: ArtifactEnvironment, xctestrunPath: String, requiredPaths: [String], entries: [ArtifactEntry],
                partition: ArtifactPartition, pathSensitive: Bool = false, hardwareSpecific: Bool = false) {
        self.version = version; self.candidateTree = candidateTree; self.plan = plan; self.configuration = configuration
        self.environment = environment; self.xctestrunPath = xctestrunPath; self.requiredPaths = requiredPaths
        self.entries = entries; self.partition = partition; self.pathSensitive = pathSensitive; self.hardwareSpecific = hardwareSpecific
    }
    /// V1 hashes sorted-key JSON without escaped slashes; array order is significant.
    /// The expected digest must arrive from trusted controller state, never be inferred from an incoming manifest.
    public func digest() throws -> ArtifactDigest {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return ArtifactDigest(content: try encoder.encode(self))
    }
}

public enum ArtifactRejection: String, Error, Codable, Sendable {
    case invalidDigest, unsupportedManifestVersion, invalidManifest, manifestDigestMismatch
    case candidateMismatch, planMismatch, configurationMismatch, partitionMismatch
    case unsafePath, duplicateEntry, invalidEntry, undeclaredPath, escapingLink, linkCycle, linkAncestor
    case missingEntry, unverifiedEntry, entryDigestMismatch, entryMetadataMismatch, unexpectedEntry
    case environmentMismatch, architectureMismatch, xcodeMismatch, runtimeMismatch, modelMismatch
    case verifierMismatch, protocolMismatch, workKindNotAllowed, noSimulatorCapacity
    case remotePointerUI, remotePhysicalDevice, relocationUnverified, simulatorUIUnverified
    case pathSensitivityUnverified, hardwareUnverified, proofDigestMismatch
}
