import Foundation
import Testing
@testable import SignalboxCore

private func id(_ value: Int) -> UUID {
    UUID(uuidString: "00000000-0000-0000-0000-00000000000\(value)")!
}
private let machine = MachineIdentity(installationID: id(1))
private let worker = MachineIdentity(installationID: id(2))
private let controller = ControllerIdentity(machine: machine, instanceID: id(3), epoch: 1)
private let session = ProductSession(controller: controller, presentationID: id(4), worker: worker)
private let other = ProductSession(controller: controller, presentationID: id(5), worker: worker)
private let content = Data([1, 2, 3, 4])
private let digest = ArtifactDigest(content: content)

private func offer(path: String = "run.xctestrun", link: String = "../run.xctestrun",
                   relocated: Bool = true, proof: ArtifactDigest? = nil, count: UInt64 = 4,
                   plan: String = "unit") throws -> ProductOffer {
    let manifest = ArtifactManifest(candidateTree: "fixture", plan: plan, configuration: "Debug",
        environment: ArtifactEnvironment(sdk: "simulator", architecture: "arm64", xcodeVersion: "27",
            xcodeBuild: "fixture", verifierVersion: "1"),
        xctestrunPath: path, requiredPaths: [], entries: [
            ArtifactEntry(path: path, kind: .file, digest: digest),
            ArtifactEntry(path: "Test", kind: .directory),
            ArtifactEntry(path: "Test/link", kind: .symbolicLink, linkTarget: link)
        ], partition: ArtifactPartition(identifier: "one", kind: .simulatorUnit,
            bundlePaths: ["Test"], testIdentifiers: ["suite"]))
    let evidence = try ArtifactRemoteEvidence(manifestDigest: proof ?? manifest.digest(), relocationVerified: relocated)
    return ProductOffer(session: session, manifest: manifest, evidence: evidence, byteCount: count, packageDigest: digest)
}

private func wire(_ operation: ControlOperation, minor: UInt16 = 4, request: UUID = id(6)) throws -> Data {
    try ControlFrameCodec.encode(ControlFrame(version: ProtocolVersion(minor: minor),
                                               requestID: request, operation: operation))
}
private func start() throws -> ProductTransfer {
    try ProductTransfer(request: wire(.productOffer(offer())), session: session)
}

@Suite struct ProductTransferTests {
    @Test func framedOperationsAreClosedAndVersioned() throws {
        let value = try offer()
        let receipt = try start().acknowledgement(for: value.manifest.digest(), source: .cacheHit)
        for operation in [ControlOperation.productOffer(value), .productAcknowledgement(receipt)] {
            #expect(throws: FrameRejection.unsupportedMinor) { try wire(operation, minor: 3) }
            let bytes = try wire(operation)
            #expect(try ControlFrameCodec.decode(bytes).operation == operation)
            let text = String(decoding: bytes.dropFirst(4), as: UTF8.self)
            let payload = Data(text.replacingOccurrences(of: #""session":{"#, with: #""session":{"bytes":"AQI=","#).utf8)
            var length = UInt32(payload.count).bigEndian
            let malformed = withUnsafeBytes(of: &length) { Data($0) } + payload
            #expect(throws: FrameRejection.malformed) { try ControlFrameCodec.decode(malformed) }
        }
        #expect(throws: FrameRejection.oversized) {
            try wire(.productOffer(offer(plan: String(repeating: "x", count: ControlFrameCodec.maximumPayloadBytes))))
        }
    }

    /// B-03: a real app-hosted unit product's manifest (941 entries, about 204 KB) is over the former
    /// 64 KiB frame. An offer carrying a manifest that size crosses the codec and opens a transfer.
    @Test func anOfferCarryingAManifestOverSixtyFourKiBCrossesTheCodec() throws {
        let base = try offer()
        let members = (0..<600).map { index in
            ArtifactEntry(path: "Test/" + String(format: "member-%04d-", index) + String(repeating: "m", count: 80),
                          kind: .file, digest: digest)
        }
        let manifest = ArtifactManifest(candidateTree: "fixture", plan: "unit", configuration: "Debug",
            environment: base.manifest.environment, xctestrunPath: base.manifest.xctestrunPath, requiredPaths: [],
            entries: base.manifest.entries + members, partition: base.manifest.partition)
        let large = try ProductOffer(session: session, manifest: manifest,
            evidence: ArtifactRemoteEvidence(manifestDigest: manifest.digest(), relocationVerified: true),
            byteCount: 4, packageDigest: digest)
        let bytes = try wire(.productOffer(large))
        #expect(bytes.count > 65_536 + 4)
        #expect(try ControlFrameCodec.decode(bytes).operation == .productOffer(large))
        #expect(try ProductTransfer(request: bytes, session: session).offer == large)
    }

    @Test func declarationMustBeSafeAndProved() throws {
        for invalid in try [offer(path: "../escape"), offer(link: "../../escape"), offer(relocated: false),
                            offer(proof: digest), offer(count: 0)] {
            #expect(throws: FrameRejection.malformed) { try wire(.productOffer(invalid)) }
        }
    }

    @Test func presentationPinsWorkerAndEpoch() throws {
        let pin = try PublicKeyFingerprint(sha256: String(repeating: "a", count: 64))
        let approval = ControllerApproval.approved(ControllerPin(machine: machine, instanceID: id(3), fingerprint: pin))
        let peer = PresentedController(identity: controller, fingerprint: pin)
        var paired = try PairedAuthority(presentation: wire(.presentController(controller), request: id(4)),
                                         approval: approval, peer: peer)
        let bytes = try wire(.productOffer(offer()))
        func receive(_ target: MachineIdentity, _ sender: PresentedController) throws -> ProductTransfer {
            try ProductTransfer(request: bytes, paired: paired, worker: target,
                                approval: approval, peer: sender)
        }
        #expect(try receive(worker, peer).offer == offer())
        #expect(throws: ProductTransferRejection.mismatch) { try receive(machine, peer) }
        let replacement = try PublicKeyFingerprint(sha256: String(repeating: "b", count: 64))
        #expect(throws: TrustRejection.pinMismatch) {
            try ProductTransfer(request: bytes, paired: paired, worker: worker,
                approval: .approved(ControllerPin(machine: machine, instanceID: id(3), fingerprint: replacement)),
                peer: PresentedController(identity: controller, fingerprint: replacement))
        }
        var authority = try AttemptAuthority(controller: controller)
        _ = try paired.receive(wire(.presentController(controller), request: id(5)), approval: approval,
                               peer: peer, authority: &authority, clock: FixedMonotonicClock(nanoseconds: 0))
        #expect(throws: ProductTransferRejection.mismatch) { try receive(worker, peer) }
        let restarted = ControllerIdentity(machine: machine, instanceID: id(3), epoch: 2)
        #expect(throws: TrustRejection.controllerMismatch) {
            try receive(worker, PresentedController(identity: restarted, fingerprint: pin))
        }
    }

    @Test func cacheHitRequiresExactManifestAndCorrelation() throws {
        let transfer = try start()
        let expected = try transfer.offer.manifest.digest()
        #expect(throws: ProductTransferRejection.mismatch) {
            try transfer.acknowledgement(for: digest, source: .cacheHit)
        }
        let hit = try transfer.acknowledgement(for: expected, source: .cacheHit)
        let bytes = try wire(.productAcknowledgement(hit), request: id(7))
        #expect(try transfer.confirm(bytes, from: session) == hit)
        let wrongPeer = ProductSession(controller: controller, presentationID: id(4), worker: machine)
        for origin in [other, wrongPeer] {
            #expect(throws: ProductTransferRejection.mismatch) { try transfer.confirm(bytes, from: origin) }
        }
        for invalid in [
            ProductAcknowledgement(session: other, inReplyTo: id(6), manifestDigest: expected, source: .cacheHit),
            ProductAcknowledgement(session: session, inReplyTo: id(7), manifestDigest: expected, source: .cacheHit),
            ProductAcknowledgement(session: session, inReplyTo: id(6), manifestDigest: digest, source: .cacheHit)
        ] {
            #expect(throws: ProductTransferRejection.mismatch) {
                try transfer.confirm(wire(.productAcknowledgement(invalid)), from: session)
            }
        }
    }

    @Test func invalidRecordsCloseTheStream() throws {
        for (position, bytes) in [(1, content), (0, Data()), (0, content + Data([0])),
                                  (0, Data(count: ProductTransfer.maximumChunkBytes + 1))] {
            var transfer = try start()
            #expect(throws: ProductTransferRejection.invalidChunk) { try transfer.append(at: UInt64(position), bytes: bytes) }
            #expect(throws: ProductTransferRejection.invalidChunk) { try transfer.append(at: 0, bytes: content) }
        }
    }

    @Test func confirmedOnlyAfterLastByteAndMatchingReply() throws {
        var sender = try start()
        var receiver = try start()
        let expected = try receiver.offer.manifest.digest()
        try receiver.append(at: 0, bytes: content.prefix(2))
        #expect(throws: ProductTransferRejection.incomplete) {
            try receiver.acknowledgement(for: expected, source: .received)
        }
        let heartbeat = try wire(.heartbeat(sequence: 7))
        #expect(try ControlFrameCodec.decode(heartbeat).operation == .heartbeat(sequence: 7))
        try receiver.append(at: 2, bytes: content.suffix(2))
        let receipt = try receiver.acknowledgement(for: expected, source: .received)
        let bytes = try wire(.productAcknowledgement(receipt), request: id(7))
        #expect(throws: ProductTransferRejection.incomplete) { try sender.confirm(bytes, from: session) }
        try sender.append(at: 0, bytes: content)
        #expect(throws: ProductTransferRejection.mismatch) { try sender.confirm(heartbeat, from: session) }
        let confirmed = try sender.confirm(bytes, from: session)
        #expect(confirmed.manifestDigest == expected)

        #expect(throws: ProductTransferRejection.invalidChunk) {
            try receiver.append(at: 4, bytes: Data([5]))
        }
        var altered = try start()
        do {
            try altered.append(at: 0, bytes: Data([1, 2, 3, 5]))
            Issue.record("Altered content accepted")
        } catch let refusal as ProductTransferRejection {
            #expect(refusal == .digestMismatch)
            #expect(throws: ProductTransferRejection.incomplete) {
                try altered.acknowledgement(for: expected, source: .received)
            }
            let json = try JSONSerialization.data(withJSONObject: [
                "confirmed": confirmed.manifestDigest.sha256, "changedByte": refusal.rawValue
            ], options: [.sortedKeys])
            print("PRODUCT_TRANSFER_DEMONSTRATION", String(decoding: json, as: UTF8.self))
        }
    }
}
