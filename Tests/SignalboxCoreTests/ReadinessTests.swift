import Foundation
import Testing
@testable import SignalboxCore

private let source = SourceIdentity(machine: MachineIdentity(installationID: UUID()), localSourceID: "readiness")
private let generation = UUID()
private let requestID = UUID()
private let requirements = ReadinessRequirements(identifier: UUID(), environment: ArtifactEnvironment(
    sdk: "iphonesimulator", architecture: "arm64", xcodeVersion: "27.2", xcodeBuild: "18C99",
    runtimeIdentifier: "iOS-27-2", runtimeBuild: "24C101", modelIdentifier: "iPhone-17", verifierVersion: "exact-verifier"),
    workKind: .simulatorUnit, minimumStorageBytes: 123)
private func publication(_ sequence: UInt64 = 1, kind: SnapshotEventKind = .full, gen: UUID = generation,
                         report: ReadinessReport = ReadinessReport(), response: UUID? = nil,
                         values: SnapshotValues = SnapshotValues(jobs: ["work": .unknown(knownLabel: "Known work")])) -> ReadinessSnapshot {
    ReadinessSnapshot(event: SnapshotEvent(source: source, generation: gen, sequence: sequence,
        observedAtNanoseconds: UInt64.max, receivedAtNanoseconds: UInt64.max, kind: kind, values: values),
        report: report, inReplyTo: response)
}
private func control(_ op: ControlOperation, minor: UInt16 = 1) -> ControlFrame {
    ControlFrame(version: ProtocolVersion(minor: minor), requestID: requestID, operation: op)
}
private func contact(_ receiver: ReadinessReceiver, _ now: UInt64 = 1) -> ReadinessContact {
    receiver.contact(clock: FixedMonotonicClock(nanoseconds: now), requirements: requirements)
}
private func framed(_ object: Any) throws -> Data {
    let payload = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    let n = UInt32(payload.count)
    return Data([UInt8(n >> 24), UInt8((n >> 16) & 255), UInt8((n >> 8) & 255), UInt8(n & 255)]) + payload
}
private struct Reader: FixtureReader {
    let bytes: Data?
    func read(_ url: URL) throws -> Data {
        guard let bytes else { throw CocoaError(.fileReadNoSuchFile) }; return bytes
    }
}
private func replay(_ bytes: Data?, now: UInt64 = 100_000_000_000) -> ReadinessTranscript {
    let url = URL(fileURLWithPath: "/supplied/readiness.json")
    return FixtureEnvironment(clock: FixedMonotonicClock(nanoseconds: now),
        roots: FixtureRoots(fixtures: url, artifacts: url, evidence: url),
        processIdentity: ProcessIdentity(machineID: "fixture", bootID: "fixture", processID: 0, startNanoseconds: 0),
        transport: FixtureOnlyEffects(), executor: FixtureOnlyEffects(), reader: Reader(bytes: bytes)).replayReadiness(url)
}

@Suite struct ReadinessTests {
    @Test func additiveOperationsRoundTripAndOldFramesRetainMeaning() throws {
        let ops: [ControlOperation] = [.readinessContext(ReadinessContext(source: source, requirements: requirements)),
            .readinessContext(ReadinessContext(source: source, requirements: nil)), .readinessSnapshot(publication())]
        for op in ops {
            let input = control(op)
            #expect(try ControlFrameCodec.decode(ControlFrameCodec.encode(input)) == input)
            #expect(throws: FrameRejection.unsupportedMinor) { try ControlFrameCodec.encode(control(op, minor: 0)) }
            var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(input)) as? [String: Any])
            object["version"] = ["major": 1, "minor": 0]
            #expect(throws: FrameRejection.unsupportedMinor) { try ControlFrameCodec.decode(framed(object)) }
        }
        let old = control(.heartbeat(sequence: 0), minor: 0)
        #expect(try ControlFrameCodec.decode(ControlFrameCodec.encode(old)) == old)
        let future = control(.readinessSnapshot(publication()), minor: UInt16.max)
        #expect(try ControlFrameCodec.decode(ControlFrameCodec.encode(future)) == future)
    }
    @Test func extensionsStayBoundedAndClosed() throws {
        let huge = publication(values: SnapshotValues(jobs: ["large": .unknown(knownLabel: String(repeating: "x", count: ControlFrameCodec.maximumPayloadBytes))]))
        #expect(throws: FrameRejection.oversized) { try ControlFrameCodec.encode(control(.readinessSnapshot(huge))) }
        #expect(throws: FrameRejection.oversized) { try ControlFrameCodec.payloadLength(header: Data([0, 0x41, 0, 1])) }
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(control(.readinessSnapshot(publication())))) as? [String: Any])
        object["futureOptional"] = true
        #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framed(object)) }
        object.removeValue(forKey: "futureOptional")
        object["operation"] = ["shell": ["command": "ignored"]]
        #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framed(object)) }
        object["version"] = ["major": 2, "minor": 1]
        object["operation"] = ["heartbeat": ["sequence": 1]]
        #expect(throws: FrameRejection.unsupportedMajor) { try ControlFrameCodec.decode(framed(object)) }
    }
    @Test func nestedUnknownFieldsCannotSmugglePermission() throws {
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(control(.readinessSnapshot(publication())))) as? [String: Any])
        var op = try #require(object["operation"] as? [String: Any])
        var wrapped = try #require(op["readinessSnapshot"] as? [String: Any])
        var snapshot = try #require(wrapped["_0"] as? [String: Any])
        var report = try #require(snapshot["report"] as? [String: Any])
        report["executionEnabled"] = true; snapshot["report"] = report
        wrapped["_0"] = snapshot; op["readinessSnapshot"] = wrapped; object["operation"] = op
        #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framed(object)) }
    }
    @Test func receiptClockAndRequirementsRemainIndependentOfAdvice() {
        var receiver = ReadinessReceiver(source: source)
        #expect(contact(receiver).report == nil)
        #expect(contact(receiver).requirementsMatch == .unknown)
        let advice = ReadinessReport(requirements: requirements, advice: .ready)
        let accepted1 = receiver.receive(publication(report: advice), receivedAtNanoseconds: 1)
        #expect(accepted1)
        #expect(contact(receiver).requirementsMatch == .matched)
        #expect(contact(receiver, 30_000_000_001).source.status == .stale)
        #expect(contact(receiver, 60_000_000_001).source.status == .unavailable)
        #expect(contact(receiver, 60_000_000_001).report == advice)
        #expect(contact(receiver, 0).source.issue == .clockBeforeReceipt)
        #expect(contact(receiver).source.observedAtNanoseconds == UInt64.max)
        let changed = ReadinessRequirements(identifier: requirements.identifier, environment: requirements.environment,
            workKind: .simulatorUI, minimumStorageBytes: 123)
        #expect(receiver.contact(clock: FixedMonotonicClock(nanoseconds: 1), requirements: changed).requirementsMatch == .mismatched)
        let differentEnvironment = ArtifactEnvironment(sdk: "other-sdk", architecture: "arm64", xcodeVersion: "27.2",
            xcodeBuild: "different-build", verifierVersion: "other-verifier")
        for altered in [ReadinessRequirements(identifier: requirements.identifier, environment: differentEnvironment,
                            workKind: requirements.workKind, minimumStorageBytes: 123),
                        ReadinessRequirements(identifier: requirements.identifier, environment: requirements.environment,
                            workKind: requirements.workKind, minimumStorageBytes: 124)] {
            #expect(receiver.contact(clock: FixedMonotonicClock(nanoseconds: 1), requirements: altered).requirementsMatch == .mismatched)
        }
        #expect(receiver.contact(clock: FixedMonotonicClock(nanoseconds: 1)).requirementsMatch == .unknown)
        let accepted2 = receiver.receive(publication(2), receivedAtNanoseconds: 2)
        #expect(accepted2)
        #expect(contact(receiver, 2).requirementsMatch == .unknown)
    }
    @Test func orderedDeltaAtomicallyUpdatesReportAndWork() {
        var receiver = ReadinessReceiver(source: source)
        let accepted3 = receiver.receive(publication(), receivedAtNanoseconds: 1)
        #expect(accepted3)
        let blocked = ReadinessReport(requirements: requirements, externalPower: false,
            advice: .blocked, blockers: [.externalPowerRequired])
        let update = publication(2, kind: .delta, report: blocked, values: SnapshotValues(jobs: ["next": .unknown(knownLabel: "Next")]))
        let accepted4 = receiver.receive(update, receivedAtNanoseconds: 2)
        #expect(accepted4)
        #expect(contact(receiver, 2).report == blocked)
        #expect(contact(receiver, 2).source.values.jobs.count == 2)
        let removal = ReadinessSnapshot(event: SnapshotEvent(source: source, generation: generation, sequence: 3,
            receivedAtNanoseconds: 0, kind: .delta, removedJobs: ["work"]), report: blocked)
        let accepted5 = receiver.receive(removal, receivedAtNanoseconds: 3)
        #expect(accepted5)
        #expect(contact(receiver, 3).source.values.jobs["work"] == nil)
    }
    @Test func gapLatePartialAndUnreadableKeepLastReportAndWorkUntilFullRecovery() {
        var receiver = ReadinessReceiver(source: source)
        let accepted6 = receiver.receive(publication(), receivedAtNanoseconds: 1)
        #expect(accepted6)
        let blocked = ReadinessReport(advice: .blocked, blockers: [.leaseUnavailable])
        for (seq, kind) in [(3, SnapshotEventKind.delta), (2, .delta), (4, .partial), (5, .unreadable)] {
            let accepted7 = receiver.receive(publication(UInt64(seq), kind: kind, report: blocked), receivedAtNanoseconds: UInt64(seq + 10))
            #expect(!accepted7)
            #expect(contact(receiver, 20).report == ReadinessReport())
            #expect(contact(receiver, 20).source.sequence == 1)
            #expect(contact(receiver, 20).source.values.jobs.count == 1)
            #expect(contact(receiver, 20).source.receivedAtNanoseconds == 1)
        }
        let accepted8 = receiver.receive(publication(6, report: blocked, values: SnapshotValues()), receivedAtNanoseconds: 20)
        #expect(accepted8)
        #expect(contact(receiver, 20).report == blocked)
        #expect(contact(receiver, 20).source.status == .empty)
        let accepted9 = receiver.receive(publication(6), receivedAtNanoseconds: 21)
        #expect(!accepted9)
        #expect(contact(receiver, 21).report == blocked)
    }
    @Test func restartCannotBeHealedByAnOldGeneration() {
        var receiver = ReadinessReceiver(source: source)
        let nextGeneration = UUID()
        let accepted10 = receiver.receive(publication(), receivedAtNanoseconds: 1)
        #expect(accepted10)
        let accepted11 = receiver.receive(publication(1, kind: .delta, gen: nextGeneration), receivedAtNanoseconds: 2)
        #expect(!accepted11)
        let accepted12 = receiver.receive(publication(2), receivedAtNanoseconds: 3)
        #expect(!accepted12)
        let accepted13 = receiver.receive(publication(2, gen: nextGeneration), receivedAtNanoseconds: 4)
        #expect(accepted13)
        let accepted14 = receiver.receive(publication(3), receivedAtNanoseconds: 5)
        #expect(!accepted14)
        #expect(contact(receiver, 5).source.generation == nextGeneration)
    }
    @Test func reconciliationResponsesBindRequestAndSourceAndCannotBeReplayed() throws {
        var receiver = ReadinessReceiver(source: source)
        let accepted15 = receiver.receive(publication(response: requestID), receivedAtNanoseconds: 1)
        #expect(!accepted15)
        receiver.expectSnapshotResponse(requestID: requestID)
        let accepted16 = receiver.receive(publication(response: UUID()), receivedAtNanoseconds: 2)
        #expect(!accepted16)
        let partial = publication(kind: .delta, response: requestID)
        let accepted17 = receiver.receive(partial, receivedAtNanoseconds: 3)
        #expect(!accepted17)
        #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.encode(control(.readinessSnapshot(partial))) }
        let other = SourceIdentity(machine: source.machine, localSourceID: "other")
        let wrong = ReadinessSnapshot(event: SnapshotEvent(source: other, generation: generation, sequence: 1,
            receivedAtNanoseconds: 1, kind: .full), report: ReadinessReport(), inReplyTo: requestID)
        let accepted18 = receiver.receive(wrong, receivedAtNanoseconds: 4)
        #expect(!accepted18)
        let accepted19 = receiver.receive(publication(response: requestID), receivedAtNanoseconds: 5)
        #expect(accepted19)
        let accepted20 = receiver.receive(publication(2, response: requestID), receivedAtNanoseconds: 6)
        #expect(!accepted20)
        #expect(contact(receiver, 6).source.receivedAtNanoseconds == 5)
    }
    @Test func everyBlockerAndUnknownObservationSurvivesWire() throws {
        let report = ReadinessReport(advice: .blocked, blockers: ReadinessBlocker.allCases)
        let value = control(.readinessSnapshot(publication(report: report)))
        #expect(try ControlFrameCodec.decode(ControlFrameCodec.encode(value)) == value)
        #expect(report.capabilities == nil && report.externalPower == nil && report.lease == .unknown)
    }
    @Test func fixtureFailuresAreExplicitAndNeverExecuteEffects() throws {
        #expect(replay(nil).issue == .unreadable)
        #expect(replay(Data("broken".utf8)).issue == .malformed)
        let future = ReadinessFixture(version: 2, source: source, steps: [])
        #expect(replay(try JSONEncoder().encode(future)).issue == .unsupportedVersion)
        let later = ReadinessFixture(source: source, steps: [.init(frame: control(.pause), receivedAtNanoseconds: UInt64.max)])
        #expect(replay(try JSONEncoder().encode(later)).issue == .clockBeforeObservation)
        let fixture = ReadinessFixture(source: source, requirements: requirements, steps: [
            .init(frame: control(.readinessSnapshot(publication()), minor: 0), receivedAtNanoseconds: 1),
            .init(frame: control(.pause), receivedAtNanoseconds: 2),
            .init(frame: control(.requestSnapshot(source)), receivedAtNanoseconds: 3),
            .init(frame: control(.readinessSnapshot(publication(response: requestID))), receivedAtNanoseconds: 4)])
        let result = replay(try JSONEncoder().encode(fixture))
        #expect(result.timeline.map(\.accepted) == [false, false, true, true])
        #expect(result.timeline[0].frameRejection == .unsupportedMinor)
        #expect(result.contact?.source.status == .unavailable)
        #expect(result.contact?.source.values.jobs.count == 1)
        #expect(try result.json() == result.json())
    }
}
