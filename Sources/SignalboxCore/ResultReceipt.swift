import Foundation

/// Identity from Studio's resolved test plan, not a count or a worker's pass flag.
public struct ResultTestIdentity: Codable, Sendable, Hashable {
    public let bundlePath: String
    public let testIdentifier: String
    public init(bundlePath: String, testIdentifier: String) {
        self.bundlePath = bundlePath; self.testIdentifier = testIdentifier
    }
}
/// The parser maps expected failures to passed, skips to skipped, all other failures to failed.
public enum ResultTestOutcome: String, Codable, Sendable { case passed, failed, skipped }
public struct ResultTest: Codable, Sendable, Equatable {
    public let identity: ResultTestIdentity
    public let outcome: ResultTestOutcome
    public init(identity: ResultTestIdentity, outcome: ResultTestOutcome) {
        self.identity = identity; self.outcome = outcome
    }
}
public enum ResultParseState: String, Codable, Sendable { case parsed, missing, unparseable }

/// Structured output of the existing Studio parser. Native integration must verify raw bundles;
/// decoding this value does not establish the sender's honesty or issue whole-run proof.
public struct ResultReceipt: Codable, Sendable, Equatable {
    public let version: Int
    public let attempt: AttemptIdentity
    public let owner: QualifiedProcessIdentity
    public let manifestDigest: ArtifactDigest
    public let candidateTree: String
    public let plan: String
    public let configuration: String
    public let environment: ArtifactEnvironment
    public let parseState: ResultParseState
    public let bundlePaths: [String]
    public let tests: [ResultTest]
    public init(version: Int = 1, attempt: AttemptIdentity, owner: QualifiedProcessIdentity,
                manifestDigest: ArtifactDigest, candidateTree: String, plan: String, configuration: String,
                environment: ArtifactEnvironment, parseState: ResultParseState = .parsed,
                bundlePaths: [String], tests: [ResultTest]) {
        self.version = version; self.attempt = attempt; self.owner = owner; self.manifestDigest = manifestDigest
        self.candidateTree = candidateTree; self.plan = plan; self.configuration = configuration
        self.environment = environment; self.parseState = parseState; self.bundlePaths = bundlePaths; self.tests = tests
    }
}
/// Trusted controller input. Residual selections must be resolved to exact expected identities
/// by Studio before evaluation, even when the original manifest uses an empty dynamic selection.
public struct RequiredResultPartition: Codable, Sendable, Equatable {
    public let manifest: ArtifactManifest
    public let manifestDigest: ArtifactDigest
    public let currentAttempt: AttemptIdentity
    public let expectedTests: [ResultTestIdentity]
    public init(manifest: ArtifactManifest, manifestDigest: ArtifactDigest, currentAttempt: AttemptIdentity,
                expectedTests: [ResultTestIdentity]) {
        self.manifest = manifest; self.manifestDigest = manifestDigest
        self.currentAttempt = currentAttempt; self.expectedTests = expectedTests
    }
}
public struct ResultGateRequest: Codable, Sendable, Equatable {
    public let run: RunIdentity
    public let candidateTree: String
    public let plan: String
    public let required: [RequiredResultPartition]
    public let authority: AttemptSnapshot
    /// Append-only observed receipt history; do not replace a failing receipt with a retry.
    public let receipts: [ResultReceipt]
    public init(run: RunIdentity, candidateTree: String, plan: String, required: [RequiredResultPartition],
                authority: AttemptSnapshot, receipts: [ResultReceipt]) {
        self.run = run; self.candidateTree = candidateTree; self.plan = plan
        self.required = required; self.authority = authority; self.receipts = receipts
    }
}
