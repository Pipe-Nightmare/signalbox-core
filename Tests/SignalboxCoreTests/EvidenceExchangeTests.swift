import Foundation
import Testing
@testable import SignalboxCore

private func id(_ n: Int) -> UUID {
    UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))!
}
private let studio = MachineIdentity(installationID: id(1))
private let worker = MachineIdentity(installationID: id(2))
private let controller = ControllerIdentity(machine: studio, instanceID: id(3), epoch: 7)
private let session = ProductSession(controller: controller, presentationID: id(4), worker: worker)
private let digest = ArtifactDigest(content: Data([1]))
private let environment = ArtifactEnvironment(sdk: "simulator", architecture: "arm64",
    xcodeVersion: "27", xcodeBuild: "A", runtimeIdentifier: "iOS", runtimeBuild: "B",
    modelIdentifier: "phone", verifierVersion: "1")
private let resumed = ProductSession(controller: controller, presentationID: id(10), worker: worker)
private let raw = EvidenceStream(path: "a.xcresult", byteCount: 2, digest: ArtifactDigest(content: Data([1, 2])))
private let log = EvidenceStream(path: "a.log", byteCount: 1, digest: digest)
private func wire(_ operation: ControlOperation, minor: UInt16 = 6, key: UUID = id(8)) throws -> Data {
    try ControlFrameCodec.encode(ControlFrame(version: ProtocolVersion(minor: minor), requestID: key, operation: operation))
}

private struct Fixture {
    let order: UnitOrder
    let receipt: ResultReceipt
    let required: RequiredResultPartition
    let record: AttemptRecord
    let request: Data

    init(outcome: ResultTestOutcome? = .failed, part: String = "one", tree: String = "tree") throws {
        let attempt = AttemptIdentity(run: RunIdentity(controller: controller, runID: id(5)),
                                      partitionID: part, generation: 1)
        let owner = QualifiedProcessIdentity(machine: worker, bootGeneration: id(11), processID: 1, startNanoseconds: 1)
        let test = ResultTestIdentity(bundlePath: "Tests", testIdentifier: part)
        let partition = ArtifactPartition(identifier: part, kind: .simulatorUnit, bundlePaths: ["Tests"],
                                          testIdentifiers: [part])
        let manifest = ArtifactManifest(candidateTree: "tree", plan: "plan", configuration: "Debug",
            environment: environment, xctestrunPath: "run", requiredPaths: [], entries: [
                ArtifactEntry(path: "run", kind: .file, digest: digest), ArtifactEntry(path: "Tests", kind: .directory)
            ], partition: partition)
        let hash = try manifest.digest()
        required = RequiredResultPartition(manifest: manifest, manifestDigest: hash, currentAttempt: attempt,
                                           expectedTests: [test])
        let binding = AdmissionBinding(attempt: attempt, backendAttemptID: id(6),
            resource: ResourceIdentity(machine: worker, poolKind: "simulator", localResourceID: id(7).uuidString))
        let ack = ProductAcknowledgement(session: session, inReplyTo: id(12), manifestDigest: hash, source: .received)
        order = UnitOrder(binding: binding, acknowledgement: ack, candidateTree: "tree", plan: "plan",
                          configuration: "Debug", partition: partition)
        receipt = ResultReceipt(attempt: attempt, owner: owner, manifestDigest: hash, candidateTree: tree, plan: "plan",
            configuration: "Debug", environment: environment, bundlePaths: ["Tests"],
            tests: outcome.map { [ResultTest(identity: test, outcome: $0)] } ?? [])
        record = AttemptRecord(assignment: AttemptAssignment(identity: attempt, owner: owner),
            assignedAtNanoseconds: 1, renewedAtNanoseconds: 1, phase: .finished,
            outcome: outcome == .failed ? .testFailed : .succeeded, endReason: .reported, cleanup: .confirmed)
        request = try wire(.evidenceOffer(EvidenceOffer(orderID: id(9), receipt: receipt, result: raw, log: log)))
    }

    func exchange(_ bytes: Data? = nil, key: UUID = id(9)) throws -> EvidenceExchange {
        try EvidenceExchange(request: bytes ?? request, orderID: key, order: order, environment: environment)
    }

    func snapshot(_ current: ControllerIdentity = controller, records: [AttemptRecord]? = nil) -> AttemptSnapshot {
        AttemptSnapshot(controller: current, atNanoseconds: 3, admission: .accepting,
                        attempts: records ?? [record], workers: [])
    }

    func assess(_ receipts: [ResultReceipt], authority: AttemptSnapshot) -> ResultCompleteness {
        ResultCompletenessPolicy.evaluate(ResultGateRequest(
            run: RunIdentity(controller: authority.controller, runID: id(5)), candidateTree: "tree", plan: "plan",
            required: [required], authority: authority, receipts: receipts))
    }
}

private func confirm(_ exchange: EvidenceExchange, _ reply: EvidenceAcknowledgement,
                     on connection: ProductSession = resumed) throws -> UInt64 {
    let pin = try PublicKeyFingerprint(sha256: String(repeating: "a", count: 64))
    let approval = ControllerApproval.approved(ControllerPin(machine: studio, instanceID: id(3), fingerprint: pin))
    let peer = PresentedController(identity: controller, fingerprint: pin)
    let paired = try PairedAuthority(presentation: wire(.presentController(controller), key: connection.presentationID),
                                     approval: approval, peer: peer)
    return try exchange.confirm(wire(.evidenceAcknowledgement(reply)), paired: paired, worker: connection.worker,
                                approval: approval, peer: peer)
}

private func finish(_ exchange: inout EvidenceExchange) throws {
    try exchange.append(path: raw.path, at: 1, bytes: Data([2]), session: resumed)
    try exchange.append(path: log.path, at: 2, bytes: Data([1]), session: resumed)
}

@Suite struct EvidenceExchangeTests {
    @Test func boundedClosedFrames() throws {
        let f = try Fixture()
        var x = try f.exchange()
        let reply = try x.checkpoint(request: f.request, from: session, authority: f.snapshot()).reply
        for op in [ControlOperation.evidenceOffer(x.offer), .evidenceAcknowledgement(reply)] {
            #expect(throws: FrameRejection.unsupportedMinor) { try wire(op, minor: 5) }
        }
        let text = String(decoding: f.request.dropFirst(4), as: UTF8.self)
        let payload = Data(text.replacingOccurrences(of: #""receipt":{"#, with: #""receipt":{"proof":true,"#).utf8)
        var count = UInt32(payload.count).bigEndian
        let invalid = withUnsafeBytes(of: &count) { Data($0) } + payload
        #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(invalid) }
        #expect(throws: FrameRejection.oversized) { try Fixture(tree: String(repeating: "x", count: ControlFrameCodec.maximumPayloadBytes)) }
        for stream in [EvidenceStream(path: "../a.log", byteCount: 1, digest: digest),
                       EvidenceStream(path: "a.log", byteCount: 262145, digest: digest),
                       EvidenceStream(path: "a.log", byteCount: 0, digest: digest)] {
            #expect(throws: FrameRejection.malformed) {
                try wire(.evidenceOffer(EvidenceOffer(orderID: id(9), receipt: f.receipt, result: raw, log: stream)))
            }
        }
    }

    @Test func rejectsSubstitutionAndBadChunks() throws {
        let f = try Fixture()
        #expect(throws: EvidenceRejection.mismatch) { try f.exchange(key: id(15)) }
        #expect(throws: EvidenceRejection.mismatch) { try Fixture(tree: "other").exchange() }
        var x = try f.exchange()
        let wrong = ProductSession(controller: controller, presentationID: id(4), worker: studio)
        #expect(throws: EvidenceRejection.mismatch) {
            try x.checkpoint(request: f.request, from: wrong, authority: f.snapshot())
        }
        let different = try wire(.evidenceOffer(x.offer), key: id(16))
        #expect(throws: EvidenceRejection.mismatch) {
            try x.checkpoint(request: different, from: session, authority: f.snapshot())
        }
        for (path, position, data) in [("other", 0, [1]), (raw.path, 1, [1]), (raw.path, 0, [1, 2, 3]),
                                       (raw.path, 0, [])] {
            #expect(throws: EvidenceRejection.invalidChunk) {
                try x.append(path: path, at: UInt64(position), bytes: Data(data.map(UInt8.init)), session: session)
            }
        }
        #expect(throws: EvidenceRejection.digestMismatch) {
            try x.append(path: raw.path, at: 0, bytes: Data([2, 1]), session: session)
        }
        #expect(x.offset == 0)
        try x.append(path: raw.path, at: 0, bytes: Data([1, 2]), session: session)
        #expect(throws: EvidenceRejection.digestMismatch) {
            try x.append(path: log.path, at: 2, bytes: Data([2]), session: session)
        }
        let partial = try x.checkpoint(request: f.request, from: session, authority: f.snapshot())
        #expect(partial.receipt == nil)
    }

    @Test func resumeFailureOnceAndFenceLateSibling() throws {
        let f = try Fixture()
        var x = try f.exchange()
        try x.append(path: raw.path, at: 0, bytes: Data([1]), session: session)
        let first = try x.checkpoint(request: f.request, from: session, authority: f.snapshot())
        #expect(first.receipt == nil)
        #expect(throws: EvidenceRejection.mismatch) { try confirm(x, first.reply) }
        let retry = try x.checkpoint(request: f.request, from: resumed, authority: f.snapshot())
        let offset = try confirm(x, retry.reply)
        #expect(offset == 1)
        var wrong = try f.exchange()
        #expect(throws: EvidenceRejection.mismatch) { try confirm(wrong, retry.reply) }
        try wrong.append(path: raw.path, at: 0, bytes: Data([2]), session: resumed)
        #expect(throws: EvidenceRejection.mismatch) { try confirm(wrong, retry.reply) }
        var other = try f.exchange(wire(.evidenceOffer(x.offer), key: id(17)))
        try other.append(path: raw.path, at: 0, bytes: Data([1]), session: resumed)
        #expect(throws: EvidenceRejection.mismatch) { try confirm(other, retry.reply) }
        try finish(&x)
        let final = try x.checkpoint(request: f.request, from: resumed, authority: f.snapshot())
        let end = try confirm(x, final.reply)
        #expect(end == 3)
        let replay = try x.checkpoint(request: f.request, from: resumed, authority: f.snapshot())
        #expect(replay.reply == final.reply)
        let receipts = [final.receipt, replay.receipt].compactMap { $0 }
        #expect(receipts == [f.receipt])
        let sibling = try Fixture(part: "two")
        var late = try sibling.exchange()
        try late.append(path: raw.path, at: 0, bytes: Data([1]), session: session)
        try finish(&late)
        var fenced = sibling.record
        fenced.endReason = .controllerChanged
        fenced.outcome = .infrastructureInconclusive
        let next = ControllerIdentity(machine: studio, instanceID: id(3), epoch: 8)
        let restarted = f.snapshot(next, records: [f.record, fenced])
        let rejection = #expect(throws: EvidenceRejection.fenced) {
            try late.checkpoint(request: sibling.request, from: resumed, authority: restarted)
        }
        let assessment = f.assess(receipts, authority: restarted)
        #expect(assessment.verdict == .failed)
        #expect(assessment.executedTests == 1)
        let summary: [String: Any] = ["resumed": offset, "final": end, "delivered": receipts.count,
            "failure": assessment.verdict == .failed, "late": rejection?.rawValue ?? "accepted"]
        let json = try JSONSerialization.data(withJSONObject: summary, options: .sortedKeys)
        print("EVIDENCE_DEMONSTRATION", String(decoding: json, as: UTF8.self))
    }

    @Test func deliveryIsNotCompleteness() throws {
        for outcome: ResultTestOutcome? in [nil, .skipped] {
            let f = try Fixture(outcome: outcome)
            var x = try f.exchange()
            try x.append(path: raw.path, at: 0, bytes: Data([1]), session: session)
            try finish(&x)
            let result = try x.checkpoint(request: f.request, from: resumed, authority: f.snapshot())
            let receipt = try #require(result.receipt)
            let assessment = f.assess([receipt], authority: f.snapshot())
            #expect(assessment.verdict == .unableToVerify)
            #expect(assessment.diagnostics.contains { $0.issue == (outcome == nil ? .zeroTests : .allSkipped) })
        }
    }
}
