import Foundation
import Testing
@testable import SignalboxCore

private let machine = MachineIdentity(installationID: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!)
private let worker = MachineIdentity(installationID: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!)
private let controller = ControllerIdentity(machine: machine, instanceID: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!, epoch: 7)
private let binding = AdmissionBinding(attempt: AttemptIdentity(run: RunIdentity(controller: controller,
    runID: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!), partitionID: "unit-1", generation: 3),
    backendAttemptID: UUID(uuidString: "55555555-5555-5555-5555-555555555555")!,
    resource: ResourceIdentity(machine: worker, poolKind: "simulator", localResourceID: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA"))
private let source = SourceIdentity(machine: worker, localSourceID: "admission")
private let generation = UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
private let ticket = UUID(uuidString: "77777777-7777-7777-7777-777777777777")!
private func request(_ action: AdmissionAction = .acquire(label: "Prüfung テスト"), sequence: UInt64 = 1,
                     target: AdmissionBinding = binding, id: UUID = UUID()) -> ControlFrame {
    ControlFrame(version: ProtocolVersion(minor: 2), requestID: id,
        operation: .admissionRequest(AdmissionRequest(binding: target, sequence: sequence, action: action)))
}
private func response(to frame: ControlFrame, state: AdmissionState = .waiting, ticket value: UUID? = ticket,
                      order: UInt64? = 12, position: UInt64? = 2, sequence: UInt64 = 1,
                      target: AdmissionBinding = binding, origin: SourceIdentity = source,
                      session: UUID = generation, inReplyTo: UUID? = nil, requestSequence: UInt64? = nil,
                      action: AdmissionAction.Kind? = nil, diagnostics: [String] = [], id: UUID = UUID()) -> ControlFrame {
    guard case .admissionRequest(let input) = frame.operation else { preconditionFailure() }
    return ControlFrame(version: ProtocolVersion(minor: 2), requestID: id, operation: .admissionResponse(
        AdmissionResponse(binding: target, inReplyTo: inReplyTo ?? frame.requestID,
            requestSequence: requestSequence ?? input.sequence, action: action ?? input.action.kind,
            source: origin, generation: session, sequence: sequence, state: state,
            ticket: value, order: order, position: position, diagnostics: diagnostics)))
}
private func wire(_ frame: ControlFrame) throws -> ControlFrame {
    try ControlFrameCodec.decode(ControlFrameCodec.encode(frame))
}
private func framed(_ object: Any) throws -> Data {
    let payload = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    let n = UInt32(payload.count)
    return Data([UInt8(n >> 24), UInt8((n >> 16) & 255), UInt8((n >> 8) & 255), UInt8(n & 255)]) + payload
}
private func object(_ frame: ControlFrame) throws -> [String: Any] {
    try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(frame)) as? [String: Any])
}
private func contact(_ receiver: AdmissionReceiver, _ now: UInt64) -> AdmissionContact {
    receiver.contact(clock: FixedMonotonicClock(nanoseconds: now))
}

@Suite struct AdmissionTests {
    @Test func stableTicketSurvivesWaitingPollGrantAndActualReleaseEvidence() throws {
        var receiver = AdmissionReceiver(binding: binding, source: source, generation: generation)
        func identity(_ digit: Int) -> UUID { UUID(uuidString: String(format: "88888888-8888-8888-8888-%012d", digit))! }
        let acquire = request(id: identity(1))
        try receiver.expectResponse(to: wire(acquire), sentAtNanoseconds: 1)
        let waiting = try wire(response(to: acquire, id: identity(2)))
        let accepted = receiver.receive(waiting, receivedAtNanoseconds: 2)
        #expect(accepted)
        #expect(contact(receiver, 2).state == .waiting)
        #expect(contact(receiver, 2).ticket == ticket && contact(receiver, 2).order == 12)
        let poll = request(.poll(ticket: ticket), sequence: 2, id: identity(3))
        try receiver.expectResponse(to: wire(poll), sentAtNanoseconds: 3)
        #expect(contact(receiver, 3).state == .unknown)
        let admitted = try wire(response(to: poll, state: .admitted, order: nil, position: nil, sequence: 2, id: identity(4)))
        let granted = receiver.receive(admitted, receivedAtNanoseconds: 4)
        #expect(granted && contact(receiver, 4).state == .admitted)
        #expect(contact(receiver, 4).ticket == ticket && contact(receiver, 4).order == 12)
        let release = request(.release(ticket: ticket), sequence: 3, id: identity(5))
        try receiver.expectResponse(to: wire(release), sentAtNanoseconds: 5)
        let quarantine = try wire(response(to: release, state: .quarantined, order: nil, position: nil,
            sequence: 3, diagnostics: ["Shutdown not confirmed"], id: identity(6)))
        let held = receiver.receive(quarantine, receivedAtNanoseconds: 6)
        #expect(held && contact(receiver, 6).state == .quarantined)
        let retry = request(.release(ticket: ticket), sequence: 4, id: identity(7))
        try receiver.expectResponse(to: wire(retry), sentAtNanoseconds: 7)
        let released = try wire(response(to: retry, state: .released, order: nil, position: nil, sequence: 4, id: identity(8)))
        let freed = receiver.receive(released, receivedAtNanoseconds: 8)
        #expect(freed && contact(receiver, 8).state == .released)
        #expect(contact(receiver, 8).ticket == ticket)
        #expect(try ControlFrameCodec.encode(waiting) == ControlFrameCodec.encode(waiting))
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        print("ADMISSION_DEMONSTRATION=" + String(decoding: try encoder.encode([acquire, waiting, poll, admitted, release, quarantine, retry, released]), as: UTF8.self))
    }

    @Test func everyOutcomeAndOperationRetainsItsDistinctMeaning() throws {
        for action in [AdmissionAction.acquire(label: "local"), .poll(ticket: ticket), .cancelReservation(ticket: ticket), .release(ticket: ticket)] {
            let input = request(action)
            #expect(try wire(input) == input)
            let states: [AdmissionState]
            switch action.kind {
            case .acquire, .poll: states = [.waiting, .admitted, .blocked, .refused, .unknown]
            case .cancelReservation: states = [.cancelled, .blocked, .refused, .unknown]
            case .release: states = [.released, .quarantined, .blocked, .refused, .unknown]
            }
            for state in states {
                let waiting = state == .waiting
                let reply = response(to: input, state: state, order: waiting ? 12 : nil,
                    position: waiting ? 2 : nil, diagnostics: ["Authoritative observation"])
                #expect(try wire(reply) == reply)
                var receiver = AdmissionReceiver(binding: binding, source: source, generation: generation)
                try receiver.expectResponse(to: input, sentAtNanoseconds: 1)
                let accepted = receiver.receive(reply, receivedAtNanoseconds: 2)
                #expect(accepted && contact(receiver, 2).state == state)
            }
        }
        #expect(ControlOperation.cancelAttempt(AttemptReference(run: binding.attempt.run,
            partitionID: binding.attempt.partitionID, generation: binding.attempt.generation)).kind != .admissionRequest)
    }

    @Test func extensionNegotiationAndStrictWireRejectUntrustedFields() throws {
        for frame in [request(), response(to: request())] {
            #expect(try wire(frame) == frame)
            for minor: UInt16 in [0, 1] {
                let old = ControlFrame(version: ProtocolVersion(minor: minor), requestID: frame.requestID, operation: frame.operation)
                #expect(throws: FrameRejection.unsupportedMinor) { try ControlFrameCodec.encode(old) }
                var json = try object(frame); json["version"] = ["major": 1, "minor": minor]
                #expect(throws: FrameRejection.unsupportedMinor) { try ControlFrameCodec.decode(framed(json)) }
            }
            let future = ControlFrame(version: ProtocolVersion(minor: UInt16.max), requestID: frame.requestID, operation: frame.operation)
            #expect(try wire(future) == future)
            var json = try object(frame); json["version"] = ["major": 2, "minor": 2]
            #expect(throws: FrameRejection.unsupportedMajor) { try ControlFrameCodec.decode(framed(json)) }
            json = try object(frame)
            var operation = json["operation"] as! [String: Any]
            let key = frame.operation.kind.rawValue
            var wrapped = operation[key] as! [String: Any]
            var fields = wrapped["_0"] as! [String: Any]
            for name in ["command", "processID", "owner", "executionUID", "enrollment", "root", "client", "compileSlot", "futureOptional"] {
                fields[name] = "untrusted"; wrapped["_0"] = fields; operation[key] = wrapped; json["operation"] = operation
                #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framed(json)) }
                fields.removeValue(forKey: name)
            }
        }
    }

    @Test func requestBoundariesAreEnforcedOnBothEncodeAndDecode() throws {
        let badBindings = [
            AdmissionBinding(attempt: AttemptIdentity(run: binding.attempt.run, partitionID: "", generation: 3), backendAttemptID: binding.backendAttemptID, resource: binding.resource),
            AdmissionBinding(attempt: binding.attempt, backendAttemptID: binding.backendAttemptID,
                resource: ResourceIdentity(machine: worker, poolKind: "build", localResourceID: binding.resource.localResourceID)),
            AdmissionBinding(attempt: binding.attempt, backendAttemptID: binding.backendAttemptID,
                resource: ResourceIdentity(machine: worker, poolKind: "simulator", localResourceID: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa")),
            AdmissionBinding(attempt: binding.attempt, backendAttemptID: binding.backendAttemptID,
                resource: ResourceIdentity(machine: worker, poolKind: "simulator", localResourceID: "not-a-device"))]
        var invalid = badBindings.map { request(target: $0) }
        invalid += [request(sequence: 0)]
        for label in ["", String(repeating: "a", count: 257), "line\nbreak", "hidden\u{200b}", "private\u{e000}"] {
            invalid.append(request(.acquire(label: label)))
        }
        for frame in invalid {
            #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.encode(frame) }
            #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framed(object(frame))) }
        }
        #expect(try wire(request(.acquire(label: String(repeating: "é", count: 256)))).operation.kind == .admissionRequest)
    }

    @Test func malformedReplyCannotDescribeGrantOrInventQueueOrder() throws {
        let input = request()
        let replies = [response(to: input, ticket: nil), response(to: input, order: 0), response(to: input, position: 0),
            response(to: input, order: nil), response(to: input, position: nil),
            response(to: input, state: .admitted, ticket: nil, order: nil, position: nil),
            response(to: input, state: .admitted), response(to: input, state: .released, order: nil, position: nil),
            response(to: input, sequence: 0), response(to: input, requestSequence: 0),
            response(to: input, diagnostics: Array(repeating: "reason", count: 17)),
            response(to: input, diagnostics: [String(repeating: "x", count: 513)]),
            response(to: input, diagnostics: ["line\nbreak"]),
            response(to: input, origin: SourceIdentity(machine: machine, localSourceID: "admission")),
            response(to: input, origin: SourceIdentity(machine: worker, localSourceID: "")),
            response(to: request(.release(ticket: ticket)), state: .admitted, order: nil, position: nil)]
        for reply in replies {
            #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.encode(reply) }
            #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framed(object(reply))) }
        }
    }

    @Test func requestAuthorizationBindsPresentedControllerAndEpoch() throws {
        let fingerprint = try PublicKeyFingerprint(sha256: String(repeating: "a", count: 64))
        let approval = ControllerApproval.approved(ControllerPin(machine: machine, instanceID: controller.instanceID, fingerprint: fingerprint))
        let presented = PresentedController(identity: controller, fingerprint: fingerprint)
        let restarted = PresentedController(identity: ControllerIdentity(machine: machine, instanceID: controller.instanceID, epoch: 8), fingerprint: fingerprint)
        for action in [AdmissionAction.acquire(label: "job"), .poll(ticket: ticket), .cancelReservation(ticket: ticket), .release(ticket: ticket)] {
            let frame = request(action)
            let bytes = try ControlFrameCodec.encode(frame)
            #expect(try ControlFrameCodec.authorize(bytes, approval: approval, peer: presented) == frame)
            #expect(throws: TrustRejection.controllerMismatch) { try ControlFrameCodec.authorize(bytes, approval: approval, peer: restarted) }
            #expect(throws: TrustRejection.revoked) { try ControlFrameCodec.authorize(bytes, approval: .revoked, peer: presented) }
        }
    }

    @Test func wrongAttemptResourceCorrelationSessionAndReplayCannotReplaceEvidence() throws {
        let input = request()
        var receiver = AdmissionReceiver(binding: binding, source: source, generation: generation)
        let unsolicited = receiver.receive(response(to: input), receivedAtNanoseconds: 1)
        #expect(!unsolicited)
        try receiver.expectResponse(to: input, sentAtNanoseconds: 2)
        let otherAttempt = AdmissionBinding(attempt: AttemptIdentity(run: binding.attempt.run, partitionID: "unit-2", generation: 3), backendAttemptID: binding.backendAttemptID, resource: binding.resource)
        let otherResource = AdmissionBinding(attempt: binding.attempt, backendAttemptID: binding.backendAttemptID,
            resource: ResourceIdentity(machine: worker, poolKind: "simulator", localResourceID: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB"))
        let otherBackend = AdmissionBinding(attempt: binding.attempt, backendAttemptID: UUID(), resource: binding.resource)
        let oldGeneration = AdmissionBinding(attempt: AttemptIdentity(run: binding.attempt.run,
            partitionID: binding.attempt.partitionID, generation: 2), backendAttemptID: binding.backendAttemptID, resource: binding.resource)
        let oldController = ControllerIdentity(machine: machine, instanceID: controller.instanceID, epoch: 6)
        let oldEpoch = AdmissionBinding(attempt: AttemptIdentity(run: RunIdentity(controller: oldController, runID: binding.attempt.run.runID),
            partitionID: binding.attempt.partitionID, generation: 3), backendAttemptID: binding.backendAttemptID, resource: binding.resource)
        for reply in [response(to: input, target: otherAttempt), response(to: input, target: otherResource),
            response(to: input, target: oldGeneration), response(to: input, target: oldEpoch),
            response(to: input, target: otherBackend), response(to: input, inReplyTo: UUID()),
            response(to: input, requestSequence: 2), response(to: input, session: UUID()),
            response(to: input, origin: SourceIdentity(machine: worker, localSourceID: "wrong")),
            response(to: input, state: .cancelled, order: nil, position: nil, action: .cancelReservation),
            response(to: input, ticket: nil)] {
            let accepted = receiver.receive(reply, receivedAtNanoseconds: 3)
            #expect(!accepted && contact(receiver, 3).state == .unknown)
        }
        let early = receiver.receive(response(to: input), receivedAtNanoseconds: 1)
        #expect(!early)
        let accepted = receiver.receive(response(to: input), receivedAtNanoseconds: 4)
        #expect(accepted && contact(receiver, 4).state == .waiting)
        let duplicate = receiver.receive(response(to: input, sequence: 2), receivedAtNanoseconds: 5)
        #expect(!duplicate && contact(receiver, 5).receivedAtNanoseconds == 4)
        let poll = request(.poll(ticket: ticket), sequence: 2)
        try receiver.expectResponse(to: poll, sentAtNanoseconds: 6)
        for reply in [response(to: poll, ticket: UUID(), sequence: 2), response(to: poll, order: 13, sequence: 2), response(to: poll, sequence: 1)] {
            let bad = receiver.receive(reply, receivedAtNanoseconds: 7)
            #expect(!bad)
        }
        let acceptedPoll = receiver.receive(response(to: poll, sequence: 2), receivedAtNanoseconds: 8)
        #expect(acceptedPoll)
    }

    @Test func replacementAndFreshnessUseOnlyLocalClockWithoutCancellingTicket() throws {
        var receiver = AdmissionReceiver(binding: binding, source: source, generation: generation)
        #expect(contact(receiver, 0).state == .unknown)
        let first = request(); try receiver.expectResponse(to: first, sentAtNanoseconds: 10)
        let replacement = request(sequence: 2); try receiver.expectResponse(to: replacement, sentAtNanoseconds: 11)
        let late = receiver.receive(response(to: first), receivedAtNanoseconds: 12)
        #expect(!late)
        let granted = receiver.receive(response(to: replacement, state: .admitted, order: nil, position: nil), receivedAtNanoseconds: 13)
        #expect(granted && contact(receiver, 13).state == .admitted)
        #expect(contact(receiver, 30_000_000_013).state == .unknown)
        #expect(contact(receiver, 30_000_000_013).availability == .stale)
        #expect(contact(receiver, 60_000_000_013).availability == .unavailable)
        #expect(contact(receiver, 12).state == .unknown)
        #expect(contact(receiver, UInt64.max).lastResponse?.state == .admitted)
        #expect(contact(receiver, UInt64.max).ticket == ticket)
        #expect(throws: AdmissionRejection.outOfOrder) { try receiver.expectResponse(to: request(sequence: 2), sentAtNanoseconds: 14) }
        #expect(throws: AdmissionRejection.outOfOrder) { try receiver.expectResponse(to: request(sequence: 3), sentAtNanoseconds: 12) }
        #expect(throws: AdmissionRejection.wrongTicket) { try receiver.expectResponse(to: request(.poll(ticket: UUID()), sequence: 3), sentAtNanoseconds: 14) }
        let other = AdmissionBinding(attempt: binding.attempt, backendAttemptID: UUID(), resource: binding.resource)
        #expect(throws: AdmissionRejection.wrongBinding) { try receiver.expectResponse(to: request(sequence: 3, target: other), sentAtNanoseconds: 14) }
        #expect(throws: FrameRejection.malformed) { try receiver.expectResponse(to: response(to: first), sentAtNanoseconds: 14) }
    }
    @Test func unknownEnumNestedAuthorityAndMissingEvidenceFailClosed() throws {
        let frame = response(to: request())
        var json = try object(frame)
        var operation = json["operation"] as! [String: Any]
        var wrapped = operation["admissionResponse"] as! [String: Any]
        var reply = wrapped["_0"] as! [String: Any]
        for (key, value): (String, Any) in [("state", "futureGrant"), ("action", "stopProcess"),
            ("position", -1), ("sequence", -1), ("ticket", "not-a-token")] {
            var changed = reply; changed[key] = value; wrapped["_0"] = changed
            operation["admissionResponse"] = wrapped; json["operation"] = operation
            #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framed(json)) }
        }
        var target = reply["binding"] as! [String: Any]
        var attempt = target["attempt"] as! [String: Any]
        attempt["ownerPID"] = 123; target["attempt"] = attempt; reply["binding"] = target
        wrapped["_0"] = reply; operation["admissionResponse"] = wrapped; json["operation"] = operation
        #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framed(json)) }
        for key in ["inReplyTo", "binding", "source", "generation", "requestSequence", "diagnostics"] {
            var missing = try object(frame)
            var op = missing["operation"] as! [String: Any]
            var box = op["admissionResponse"] as! [String: Any]
            var fields = box["_0"] as! [String: Any]; fields.removeValue(forKey: key)
            box["_0"] = fields; op["admissionResponse"] = box; missing["operation"] = op
            #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(framed(missing)) }
        }
    }

    @Test func blockedUnknownAndRefusedWithoutTicketRemainNonAdmission() throws {
        var receiver = AdmissionReceiver(binding: binding, source: source, generation: generation)
        for (index, state) in [AdmissionState.blocked, .unknown, .refused].enumerated() {
            let seq = UInt64(index + 1)
            let input = request(sequence: seq)
            try receiver.expectResponse(to: input, sentAtNanoseconds: seq * 2)
            let reply = try wire(response(to: input, state: state, ticket: nil, order: nil, position: nil, sequence: seq))
            let accepted = receiver.receive(reply, receivedAtNanoseconds: seq * 2 + 1)
            #expect(accepted && contact(receiver, seq * 2 + 1).state == state)
            #expect(contact(receiver, seq * 2 + 1).ticket == nil)
        }
    }

}
