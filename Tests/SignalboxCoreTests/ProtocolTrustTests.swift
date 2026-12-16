import Foundation
import Testing
@testable import SignalboxCore

private let controllerMachine = MachineIdentity(installationID: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!)
private let controllerInstance = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
private let requestID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
private let controller = ControllerIdentity(machine: controllerMachine, instanceID: controllerInstance, epoch: 5)
private let run = RunIdentity(controller: controller, runID: requestID)
private let attempt = AttemptReference(run: run, partitionID: "unit-1", generation: 3)
private let capabilities = WorkerCapabilities(architecture: "arm64", operatingSystemVersion: "27.2",
    operatingSystemBuild: "26B118", xcodeVersion: "27.2", xcodeBuild: "18C99",
    simulators: [SimulatorCapability(runtimeIdentifier: "com.apple.CoreSimulator.SimRuntime.iOS-27-2",
        runtimeBuild: "24C101", modelIdentifiers: ["com.apple.CoreSimulator.SimDeviceType.iPhone-17"])],
    verifierVersion: "verify-app-20261206", protocolVersion: ProtocolVersion(major: 1, minor: 4),
    availableStorageBytes: UInt64.max,
    capacities: [ResourceCapacity(poolKind: "simulator", count: 1), ResourceCapacity(poolKind: "build", count: 0)],
    allowedWorkKinds: [.simulatorUnit, .simulatorUI, .localPointerUI, .attachedPhysicalDevice])

private func fingerprint(_ digit: String = "a") throws -> PublicKeyFingerprint {
    try PublicKeyFingerprint(sha256: String(repeating: digit, count: 64))
}
private func peer(_ identity: ControllerIdentity = controller, digit: String = "a") throws -> PresentedController {
    try PresentedController(identity: identity, fingerprint: fingerprint(digit))
}
private func approved() throws -> ControllerApproval {
    try .approved(ControllerPin(machine: controllerMachine, instanceID: controllerInstance, fingerprint: fingerprint()))
}
private func frame(_ operation: ControlOperation = .heartbeat(sequence: 7), version: ProtocolVersion = ProtocolVersion()) -> ControlFrame {
    ControlFrame(version: version, requestID: requestID, operation: operation)
}
private func framed(_ payload: Data) -> Data {
    let count = UInt32(payload.count)
    return Data([UInt8(count >> 24), UInt8((count >> 16) & 255), UInt8((count >> 8) & 255), UInt8(count & 255)]) + payload
}
private func framedJSON(_ object: Any) throws -> Data {
    framed(try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
}
private func frameObject(_ value: ControlFrame = frame()) throws -> [String: Any] {
    try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
}
private struct ProtocolReader: FixtureReader {
    let data: Data?
    func read(_ url: URL) throws -> Data {
        guard let data else { throw FixtureOnlyEffects.Disabled.fixtureOnly }
        return data
    }
}
private actor ProtocolEffects: FixtureTransport, ArtifactExecutor {
    var sent: [Data] = []
    var requests: [ArtifactExecutionRequest] = []
    func send(_ data: Data) { sent.append(data) }
    func execute(_ request: ArtifactExecutionRequest) { requests.append(request) }
}
private let fixtureURL = URL(fileURLWithPath: "/supplied/protocol.json")
private func environment(_ data: Data?, effects: ProtocolEffects = ProtocolEffects()) -> FixtureEnvironment {
    FixtureEnvironment(clock: FixedMonotonicClock(nanoseconds: 125),
        roots: FixtureRoots(fixtures: fixtureURL, artifacts: fixtureURL, evidence: fixtureURL),
        processIdentity: ProcessIdentity(machineID: "private-context", bootID: "boot", processID: 1, startNanoseconds: 1),
        transport: effects, executor: effects, reader: ProtocolReader(data: data))
}

@Suite struct ProtocolTrustTests {
    @Test func everyDeclaredOperationRoundTripsThroughTransportDouble() async throws {
        let effects = ProtocolEffects()
        let operations: [ControlOperation] = [.capabilities(capabilities), .heartbeat(sequence: UInt64.max),
            .requestSnapshot(SourceIdentity(machine: controllerMachine, localSourceID: "leases")),
            .executePartition(PartitionCommand(attempt: attempt, artifactID: "sha256:already-built")),
            .cancelAttempt(attempt), .pause, .drain]
        // Each newer minor has its own wire vectors and minimum-version checks.
        let extensions: [ControlOperation.Kind] = [
            .readinessContext, .readinessSnapshot, .admissionRequest, .admissionResponse,
            .presentController, .renewAttempt, .invalidateAttempt,
            .productOffer, .productAcknowledgement, .unitOrder, .evidenceOffer, .evidenceAcknowledgement,
            .attemptRefused
        ]
        #expect(operations.map(\.kind) + extensions == ControlOperation.Kind.allCases)
        for operation in operations {
            let input = frame(operation)
            let encoded = try ControlFrameCodec.encode(input)
            #expect(try ControlFrameCodec.payloadLength(header: encoded.prefix(4)) == encoded.count - 4)
            try await effects.send(encoded)
            #expect(try ControlFrameCodec.decode(encoded) == input)
            #expect(try ControlFrameCodec.authorize(encoded, approval: approved(), peer: peer()) == input)
        }
        #expect(await effects.sent.count == operations.count)
        #expect(await effects.requests.isEmpty)
    }

    @Test func exactCapabilitiesSurviveWireAndInspection() throws {
        let bytes = try ControlFrameCodec.encode(frame(.capabilities(capabilities)))
        let input = try ProtocolFixture(cases: [ProtocolFixtureCase(approval: approved(), peer: peer(), frame: bytes)])
        let output = environment(try JSONEncoder().encode(input)).replayProtocol(fixtureURL)
        #expect(output.cases[0].capabilities == capabilities)
        #expect(output.cases[0].capabilities?.xcodeBuild == "18C99")
        #expect(output.cases[0].capabilities?.simulators[0].runtimeBuild == "24C101")
        #expect(output.cases[0].capabilities?.capacities.map(\.count) == [1, 0])
        #expect(output.cases[0].capabilities?.availableStorageBytes == UInt64.max)
        #expect(output.cases[0].capabilities?.allowedWorkKinds == WorkKind.allCases)
        let futureMinor = frame(.capabilities(capabilities), version: ProtocolVersion(major: 1, minor: UInt16.max))
        #expect(try ControlFrameCodec.decode(ControlFrameCodec.encode(futureMinor)) == futureMinor)
    }

    @Test func framingRejectsInvalidLengthsAndHonoursExactBound() throws {
        for count in 0..<4 {
            #expect(throws: FrameRejection.truncatedHeader) { try ControlFrameCodec.decode(Data(repeating: 1, count: count)) }
        }
        #expect(throws: FrameRejection.truncatedHeader) { try ControlFrameCodec.payloadLength(header: Data(repeating: 0, count: 5)) }
        #expect(throws: FrameRejection.emptyPayload) { try ControlFrameCodec.decode(Data(repeating: 0, count: 4)) }
        let over = UInt32(ControlFrameCodec.maximumPayloadBytes + 1)
        let justOver = Data([UInt8(over >> 24), UInt8((over >> 16) & 255), UInt8((over >> 8) & 255), UInt8(over & 255)])
        for header: Data in [justOver, Data([255, 255, 255, 255])] {
            #expect(throws: FrameRejection.oversized) { try ControlFrameCodec.decode(header) }
        }
        let encoded = try ControlFrameCodec.encode(frame())
        #expect(throws: FrameRejection.lengthMismatch) { try ControlFrameCodec.decode(encoded.dropLast()) }
        #expect(throws: FrameRejection.lengthMismatch) { try ControlFrameCodec.decode(encoded + Data([0])) }
        // An artifact reference gives a scalable payload without introducing a command operation.
        let empty = frame(.executePartition(PartitionCommand(attempt: attempt, artifactID: "")))
        let remaining = ControlFrameCodec.maximumPayloadBytes - (try ControlFrameCodec.encode(empty).count - 4)
        let atLimit = frame(.executePartition(PartitionCommand(attempt: attempt, artifactID: String(repeating: "x", count: remaining))))
        let limitBytes = try ControlFrameCodec.encode(atLimit)
        #expect(limitBytes.count == ControlFrameCodec.maximumPayloadBytes + 4)
        #expect(try ControlFrameCodec.decode(limitBytes) == atLimit)
        let overLimit = frame(.executePartition(PartitionCommand(attempt: attempt, artifactID: String(repeating: "x", count: remaining + 1))))
        #expect(throws: FrameRejection.oversized) { try ControlFrameCodec.encode(overLimit) }
    }

    @Test func schemaRejectsShellAndEveryUndeclaredNestedField() throws {
        for payload in [Data(), Data("{".utf8), Data("null".utf8), Data("[]".utf8), Data("{}".utf8), Data([255])] {
            let bytes = framed(payload)
            #expect(throws: payload.isEmpty ? FrameRejection.emptyPayload : .malformed) { try ControlFrameCodec.decode(bytes) }
        }
        var object = try frameObject()
        object["operation"] = ["shell": ["command": "private-secret-do-not-echo"]]
        #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framedJSON(object)) }
        object = try frameObject()
        object["command"] = "private-secret-do-not-echo"
        #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framedJSON(object)) }
        object = try frameObject(frame(.pause))
        object["operation"] = ["pause": ["command": "arbitrary shell"]]
        #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framedJSON(object)) }
        object = try frameObject(frame(.capabilities(capabilities)))
        var operation = object["operation"] as! [String: Any]
        var associated = operation["capabilities"] as! [String: Any]
        var fields = associated["_0"] as! [String: Any]
        fields["privateKey"] = "private-secret-do-not-echo"
        associated["_0"] = fields; operation["capabilities"] = associated; object["operation"] = operation
        #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framedJSON(object)) }
        var wrongMajor = try frameObject()
        wrongMajor["version"] = ["major": 2, "minor": 0]
        #expect(throws: FrameRejection.unsupportedMajor) { try ControlFrameCodec.decode(framedJSON(wrongMajor)) }
        #expect(throws: FrameRejection.unsupportedMajor) { try ControlFrameCodec.encode(frame(version: ProtocolVersion(major: 0))) }
    }

    @Test func capabilitiesRejectUndeclaredWorkKindsAndImpossibleUnsignedValues() throws {
        for (field, value): (String, Any) in [("allowedWorkKinds", ["shell"]),
                                             ("availableStorageBytes", -1),
                                             ("capacities", [["poolKind": "simulator", "count": 4_294_967_296]])] {
            var object = try frameObject(frame(.capabilities(capabilities)))
            var operation = object["operation"] as! [String: Any]
            var associated = operation["capabilities"] as! [String: Any]
            var fields = associated["_0"] as! [String: Any]
            fields[field] = value
            associated["_0"] = fields; operation["capabilities"] = associated; object["operation"] = operation
            #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framedJSON(object)) }
        }
    }

    @Test func onlyExplicitSingleControllerApprovalAuthorizesJobs() throws {
        let bytes = try ControlFrameCodec.encode(frame(.executePartition(PartitionCommand(attempt: attempt, artifactID: "artifact"))))
        for (approval, reason): (ControllerApproval, TrustRejection) in [(.unpaired, .unpaired), (.pending, .pendingApproval), (.revoked, .revoked)] {
            #expect(throws: reason) { try ControlFrameCodec.authorize(bytes, approval: approval, peer: peer()) }
        }
        let otherMachine = MachineIdentity(installationID: requestID)
        for identity in [ControllerIdentity(machine: otherMachine, instanceID: controllerInstance, epoch: 5),
                         ControllerIdentity(machine: controllerMachine, instanceID: requestID, epoch: 5)] {
            #expect(throws: TrustRejection.controllerMismatch) { try ControlFrameCodec.authorize(bytes, approval: approved(), peer: peer(identity)) }
        }
        #expect(throws: TrustRejection.pinMismatch) { try ControlFrameCodec.authorize(bytes, approval: approved(), peer: peer(digit: "b")) }
        let restarted = ControllerIdentity(machine: controllerMachine, instanceID: controllerInstance, epoch: 6)
        #expect(try approved().rejection(for: peer(restarted)) == nil)
        // A valid durable pin does not let an old frame claim a newer presented epoch.
        for operation in [ControlOperation.executePartition(PartitionCommand(attempt: attempt, artifactID: "artifact")), .cancelAttempt(attempt)] {
            #expect(throws: TrustRejection.controllerMismatch) {
                try ControlFrameCodec.authorize(ControlFrameCodec.encode(frame(operation)), approval: approved(), peer: peer(restarted))
            }
        }
        let replacement = try ControllerApproval.approved(ControllerPin(machine: otherMachine, instanceID: requestID, fingerprint: fingerprint("b")))
        #expect(try replacement.rejection(for: peer()) == .controllerMismatch)
    }

    /// B-04: a Worker says an ordered attempt ended before any test ran, and why, on the paired controller's run only.
    @Test func aRefusedAttemptIsReportedToItsOwnController() throws {
        let identity = AttemptIdentity(run: run, partitionID: "unit-1", generation: 3)
        let report = AttemptRefusalReport(orderID: requestID, attempt: identity, refusal: "adapter", adapterRefusal: "adapter",
                                          detail: "authority clock unavailable", cleanupConfirmed: true)
        let input = frame(.attemptRefused(report), version: ProtocolVersion(minor: 7))
        let bytes = try ControlFrameCodec.encode(input)
        #expect(try ControlFrameCodec.authorize(bytes, approval: approved(), peer: peer()) == input)
        // Older peers never see it, and a report for another controller's run is refused.
        #expect(throws: FrameRejection.unsupportedMinor) { try ControlFrameCodec.encode(frame(.attemptRefused(report), version: ProtocolVersion(minor: 6))) }
        let other = ControllerIdentity(machine: controllerMachine, instanceID: controllerInstance, epoch: 6)
        #expect(throws: TrustRejection.controllerMismatch) { try ControlFrameCodec.authorize(bytes, approval: approved(), peer: peer(other)) }
        // A category is a code and the detail is a bounded, path-free line.
        let bad = [AttemptRefusalReport(orderID: requestID, attempt: identity, refusal: "", cleanupConfirmed: false),
                   AttemptRefusalReport(orderID: requestID, attempt: identity, refusal: "ad apter", cleanupConfirmed: false),
                   AttemptRefusalReport(orderID: requestID, attempt: identity, refusal: "adapter", adapterRefusal: "", cleanupConfirmed: false),
                   AttemptRefusalReport(orderID: requestID, attempt: identity, refusal: "adapter", detail: "/Users/x", cleanupConfirmed: false),
                   AttemptRefusalReport(orderID: requestID, attempt: identity, refusal: "adapter",
                                        detail: String(repeating: "x", count: 513), cleanupConfirmed: false),
                   AttemptRefusalReport(orderID: requestID, attempt: AttemptIdentity(run: run, partitionID: "unit-1", generation: 0),
                                        refusal: "adapter", cleanupConfirmed: false)]
        for value in bad {
            #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.encode(frame(.attemptRefused(value), version: ProtocolVersion(minor: 7))) }
        }
    }

    @Test func fingerprintShapeNeverAcceptsSecretMaterial() throws {
        for value in ["", "private-key", String(repeating: "a", count: 63), String(repeating: "a", count: 65),
                      String(repeating: "g", count: 64), String(repeating: "A", count: 64), String(repeating: "é", count: 32)] {
            #expect(throws: TrustRejection.invalidFingerprint) { try PublicKeyFingerprint(sha256: value) }
            #expect(throws: TrustRejection.invalidFingerprint) {
                try JSONDecoder().decode(PublicKeyFingerprint.self, from: JSONEncoder().encode(value))
            }
        }
        let value = try PublicKeyFingerprint(sha256: String(repeating: "0123456789abcdef", count: 4))
        #expect(try JSONDecoder().decode(PublicKeyFingerprint.self, from: JSONEncoder().encode(value)) == value)
    }

    @Test func redactedTranscriptShowsAcceptanceAndConcreteRejectionsWithoutEffects() async throws {
        let effects = ProtocolEffects()
        let bytes = try ControlFrameCodec.encode(frame())
        var wrongMajor = try frameObject(); wrongMajor["version"] = ["major": 7, "minor": 0]
        var shell = try frameObject(); shell["operation"] = ["shell": ["command": "private-secret-do-not-echo"]]
        let input = try ProtocolFixture(cases: [
            ProtocolFixtureCase(approval: approved(), peer: peer(), frame: bytes),
            ProtocolFixtureCase(approval: .revoked, peer: peer(), frame: bytes),
            ProtocolFixtureCase(approval: approved(), peer: peer(), frame: framedJSON(wrongMajor)),
            ProtocolFixtureCase(approval: approved(), peer: peer(), frame: framedJSON(shell)),
            ProtocolFixtureCase(approval: approved(), peer: peer(), frame: Data([0]))])
        let subject = environment(try JSONEncoder().encode(input), effects: effects)
        let output = subject.replayProtocol(fixtureURL)
        #expect(output.version == 1 && output.mode == "protocol-fixture" && output.issue == nil)
        #expect(output.cases.map(\.index) == [0, 1, 2, 3, 4])
        #expect(output.cases[0].operation == .heartbeat)
        #expect(output.cases[1].trustRejection == .revoked)
        #expect(output.cases[2].frameRejection == .unsupportedMajor)
        #expect(output.cases[3].frameRejection == .malformed)
        #expect(output.cases[4].frameRejection == .truncatedHeader)
        #expect(try output.json() == subject.replayProtocol(fixtureURL).json())
        let text = String(decoding: try output.json(), as: UTF8.self)
        for secret in ["private-secret", "private-context", controllerMachine.installationID.uuidString,
                       controllerInstance.uuidString, requestID.uuidString, String(repeating: "a", count: 64), "frame\""] {
            #expect(!text.contains(secret))
        }
        #expect(await effects.sent.isEmpty)
        #expect(await effects.requests.isEmpty)
    }

    @Test func unreadableAndMalformedFixtureContainersRemainExplicit() throws {
        let missing = environment(nil).replayProtocol(fixtureURL)
        #expect(missing.issue == .unreadable && missing.cases.isEmpty)
        #expect(missing.provenance.path == fixtureURL.path && missing.provenance.kind == "fixture")
        for data in [Data(), Data("{".utf8), Data("{}".utf8)] {
            #expect(environment(data).replayProtocol(fixtureURL).issue == .malformed)
        }
        let future = ProtocolFixture(version: 2, cases: [])
        #expect(environment(try JSONEncoder().encode(future)).replayProtocol(fixtureURL).issue == .unsupportedVersion)
        let empty = environment(try JSONEncoder().encode(ProtocolFixture(cases: []))).replayProtocol(fixtureURL)
        #expect(empty.issue == nil && empty.cases.isEmpty)
    }
}
