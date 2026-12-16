import Foundation
import Testing
@testable import SignalboxCore

private func uuid(_ suffix: Int) -> UUID {
    UUID(uuidString: "00000000-0000-0000-0000-00000000000\(suffix)")!
}
private let machine = MachineIdentity(installationID: uuid(1))
private let controller = ControllerIdentity(machine: machine, instanceID: uuid(2), epoch: 4)
private let restarted = ControllerIdentity(machine: machine, instanceID: uuid(2), epoch: 5)
private let run = RunIdentity(controller: controller, runID: uuid(3))
private let current = AttemptIdentity(run: run, partitionID: "units", generation: 2)
private let sibling = AttemptIdentity(run: run, partitionID: "other", generation: 2)
private let renewal = ControlOperation.renewAttempt(current, sequence: 2)
private func peer(_ identity: ControllerIdentity = controller, digit: String = "a") throws -> PresentedController {
    try PresentedController(identity: identity,
        fingerprint: PublicKeyFingerprint(sha256: String(repeating: digit, count: 64)))
}
private func approved(_ digit: String = "a") throws -> ControllerApproval {
    try .approved(ControllerPin(machine: machine, instanceID: controller.instanceID,
                                fingerprint: peer(digit: digit).fingerprint))
}
private func bytes(_ operation: ControlOperation, minor: UInt16 = 3) throws -> Data {
    try ControlFrameCodec.encode(ControlFrame(version: ProtocolVersion(minor: minor),
                                               requestID: uuid(4), operation: operation))
}
private func clock(_ seconds: UInt64) -> FixedMonotonicClock {
    FixedMonotonicClock(nanoseconds: seconds * 1_000_000_000)
}
private struct Session {
    var authority: AttemptAuthority
    var receiver: PairedAuthority

    init() throws {
        receiver = try PairedAuthority(presentation: bytes(.presentController(controller)),
                                       approval: approved(), peer: peer())
        authority = try AttemptAuthority(controller: receiver.controller)
        for (index, id) in [current, sibling].enumerated() {
            let worker = MachineIdentity(installationID: uuid(5 + index))
            let owner = QualifiedProcessIdentity(machine: worker, bootGeneration: uuid(7),
                                                 processID: 1, startNanoseconds: 1)
            for action in [AttemptAction.heartbeat(worker), .assign(AttemptAssignment(identity: id, owner: owner)), .start(id)] {
                let transition = authority.apply(action, clock: clock(0))
                try #require(transition.rejection == nil)
            }
        }
    }

    mutating func send(_ operation: ControlOperation, at seconds: UInt64) throws -> AttemptTransition {
        try receiver.receive(bytes(operation), approval: approved(), peer: peer(),
                             authority: &authority, clock: clock(seconds))
    }
}

@Suite struct PairedAuthorityTests {
    @Test func wireRequiresExplicitMinorAndClosedShape() throws {
        for operation in [ControlOperation.presentController(controller), renewal, .invalidateAttempt(current)] {
            #expect(throws: FrameRejection.unsupportedMinor) { try bytes(operation, minor: 2) }
            let frame = try ControlFrameCodec.authorize(bytes(operation), approval: approved(), peer: peer())
            #expect(frame.operation == operation)
            #expect(throws: TrustRejection.controllerMismatch) {
                try ControlFrameCodec.authorize(bytes(operation), approval: approved(), peer: peer(restarted))
            }
        }
        let json = String(decoding: try bytes(renewal).dropFirst(4), as: UTF8.self)
        let changed = Data(json.replacingOccurrences(of: "\"generation\":2", with: "\"generation\":2,\"action\":\"complete\"").utf8)
        var length = UInt32(changed.count).bigEndian
        let packet = withUnsafeBytes(of: &length) { Data($0) } + changed
        #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(packet) }
        #expect(throws: FrameRejection.malformed) { try bytes(.renewAttempt(current, sequence: 0)) }
        for (partition, generation): (String, UInt64) in [("", 1), ("units", 0)] {
            let invalid = AttemptIdentity(run: run, partitionID: partition, generation: generation)
            #expect(throws: FrameRejection.malformed) { try bytes(.invalidateAttempt(invalid)) }
        }
        let oversized = AttemptIdentity(run: run, partitionID: String(repeating: "x", count: ControlFrameCodec.maximumPayloadBytes), generation: 1)
        #expect(throws: FrameRejection.oversized) { try bytes(.renewAttempt(oversized, sequence: 1)) }
    }

    @Test func onlyTheApprovedPresentationAndSameLivePeerCanAct() throws {
        let presentation = try bytes(.presentController(controller))
        #expect(throws: TrustRejection.pinMismatch) {
            try PairedAuthority(presentation: presentation, approval: approved(), peer: peer(digit: "b"))
        }
        #expect(throws: TrustRejection.revoked) {
            try PairedAuthority(presentation: presentation, approval: .revoked, peer: peer())
        }
        #expect(throws: PairedAuthorityRejection.unexpectedOperation) {
            try PairedAuthority(presentation: bytes(renewal), approval: approved(), peer: peer())
        }
        var session = try Session()
        #expect(session.receiver.controller == controller)
        let before = session.authority.snapshot
        #expect(throws: TrustRejection.revoked) {
            try session.receiver.receive(bytes(renewal), approval: .revoked, peer: peer(),
                                         authority: &session.authority, clock: clock(1))
        }
        #expect(throws: TrustRejection.pinMismatch) {
            try session.receiver.receive(bytes(renewal), approval: approved("b"), peer: peer(digit: "b"),
                                         authority: &session.authority, clock: clock(1))
        }
        #expect(throws: TrustRejection.controllerMismatch) {
            try session.receiver.receive(bytes(.presentController(restarted)), approval: approved(), peer: peer(restarted),
                                         authority: &session.authority, clock: clock(1))
        }
        #expect(session.authority.snapshot == before)
        _ = session.authority.apply(.controllerChanged(restarted), clock: clock(2))
        #expect(throws: TrustRejection.controllerMismatch) { try session.send(renewal, at: 3) }
    }

    @Test func reconnectHeartbeatAndOldSequencesCannotDelayExpiry() throws {
        var session = try Session()
        let first = try session.send(renewal, at: 10)
        #expect(first.rejection == nil)
        let reconnect = try session.send(.presentController(controller), at: 20)
        #expect(reconnect.snapshot.attempts == first.snapshot.attempts)
        #expect(throws: PairedAuthorityRejection.unexpectedOperation) {
            try session.send(.heartbeat(sequence: 3), at: 30)
        }
        for sequence: UInt64 in [2, 1] {
            #expect(throws: PairedAuthorityRejection.replayedRenewal) {
                try session.send(.renewAttempt(current, sequence: sequence), at: 40)
            }
        }
        let wrong = AttemptIdentity(run: run, partitionID: current.partitionID, generation: 3)
        let refused = try session.send(.renewAttempt(wrong, sequence: 3), at: 50)
        #expect(refused.rejection == .unknownAttempt)
        #expect(refused.snapshot.attempts == first.snapshot.attempts)
        let before = session.authority.apply(.tick, clock: clock(99))
        #expect(before.snapshot.attempts[0].isActive)
        #expect(before.snapshot.attempts[1].endReason == .authorizationExpired)
        let late = try session.send(.renewAttempt(current, sequence: 3), at: 100)
        #expect(late.rejection == .notActive)
        #expect(late.snapshot.attempts[0].endReason == .authorizationExpired)
    }

    @Test func invalidationFencesOnlyTheRenewedGeneration() throws {
        var session = try Session()
        let before = session.authority.snapshot.attempts
        let fresh = try session.send(renewal, at: 10)
        #expect(fresh.rejection == nil)
        #expect(fresh.snapshot.attempts[0].renewedAtNanoseconds == 10_000_000_000)
        #expect(fresh.snapshot.attempts[1] == before[1])
        let fenced = try session.send(.invalidateAttempt(current), at: 11)
        #expect(fenced.rejection == nil)
        #expect(fenced.snapshot.attempts[0].endReason == .invalidated)
        let again = try session.send(.invalidateAttempt(current), at: 12)
        #expect(again.rejection == .notActive)
        let late = session.authority.apply(.complete(current, .succeeded), clock: clock(13))
        #expect(late.rejection == .notActive)
        #expect(late.snapshot.attempts[1] == before[1])
        let result: [String: Any] = [
            "generation": before[0].assignment.identity.generation,
            "beforeRenewal": before[0].phase.rawValue,
            "previousReceiptNS": before[0].renewedAtNanoseconds,
            "renewedNS": fresh.snapshot.attempts[0].renewedAtNanoseconds,
            "endReason": try #require(late.snapshot.attempts[0].endReason).rawValue,
            "lateCompletion": try #require(late.rejection).rawValue,
            "siblingActive": late.snapshot.attempts[1].isActive
        ]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
        print("PAIRED_AUTHORITY_DEMONSTRATION=" + String(decoding: data, as: UTF8.self))
    }
}
