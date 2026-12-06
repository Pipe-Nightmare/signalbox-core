import Foundation

public struct ReadinessFixtureStep: Codable, Sendable, Equatable {
    public let frame: ControlFrame
    public let receivedAtNanoseconds: UInt64
    public init(frame: ControlFrame, receivedAtNanoseconds: UInt64) {
        self.frame = frame; self.receivedAtNanoseconds = receivedAtNanoseconds
    }
}
public struct ReadinessFixture: Codable, Sendable, Equatable {
    public let version: Int
    public let source: SourceIdentity
    public let requirements: ReadinessRequirements?
    public let steps: [ReadinessFixtureStep]
    public init(version: Int = 1, source: SourceIdentity, requirements: ReadinessRequirements? = nil,
                steps: [ReadinessFixtureStep]) {
        self.version = version; self.source = source; self.requirements = requirements; self.steps = steps
    }
}
public struct ReadinessReplayStep: Codable, Sendable, Equatable {
    public let operation: ControlOperation.Kind
    public let accepted: Bool
    public let frameRejection: FrameRejection?
    public let contact: ReadinessContact
}
public struct ReadinessTranscript: Codable, Sendable, Equatable {
    public let version: Int
    public let mode: String
    public let provenance: FixtureProvenance
    public let timeline: [ReadinessReplayStep]
    public let contact: ReadinessContact?
    public let issue: FixtureIssue?
    public func json() throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}
extension FixtureEnvironment {
    /// Encodes and decodes every supplied typed frame through the actual bounded codec.
    /// This deterministic transcript authenticates no peer and sends no transport traffic.
    public func replayReadiness(_ url: URL) -> ReadinessTranscript {
        func output(_ timeline: [ReadinessReplayStep] = [], _ contact: ReadinessContact? = nil,
                    _ issue: FixtureIssue? = nil) -> ReadinessTranscript {
            ReadinessTranscript(version: 1, mode: "readiness-fixture",
                provenance: FixtureProvenance(kind: "fixture", path: url.standardizedFileURL.path),
                timeline: timeline, contact: contact, issue: issue)
        }
        let bytes: Data
        do { bytes = try reader.read(url) } catch { return output([], nil, .unreadable) }
        let input: ReadinessFixture
        do { input = try JSONDecoder().decode(ReadinessFixture.self, from: bytes) }
        catch { return output([], nil, .malformed) }
        guard input.version == 1 else { return output([], nil, .unsupportedVersion) }
        guard input.steps.allSatisfy({ $0.receivedAtNanoseconds <= clock.nowNanoseconds() })
        else { return output([], nil, .clockBeforeObservation) }
        var receiver = ReadinessReceiver(source: input.source)
        var timeline: [ReadinessReplayStep] = []
        for step in input.steps {
            var accepted = false
            var rejection: FrameRejection?
            do {
                let frame = try ControlFrameCodec.decode(ControlFrameCodec.encode(step.frame))
                switch frame.operation {
                case .requestSnapshot(let source) where source == input.source:
                    receiver.expectSnapshotResponse(requestID: frame.requestID); accepted = true
                case .readinessSnapshot(let snapshot):
                    accepted = receiver.receive(snapshot, receivedAtNanoseconds: step.receivedAtNanoseconds)
                default: break
                }
            } catch { rejection = error as? FrameRejection ?? .malformed }
            timeline.append(ReadinessReplayStep(operation: step.frame.operation.kind, accepted: accepted,
                frameRejection: rejection, contact: receiver.contact(
                    clock: FixedMonotonicClock(nanoseconds: step.receivedAtNanoseconds), requirements: input.requirements)))
        }
        return output(timeline, receiver.contact(clock: clock, requirements: input.requirements))
    }
}
