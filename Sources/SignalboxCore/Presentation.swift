import Foundation

public enum LeasePresentation: String, Codable, Sendable { case occupied, available, unknown, conflicting }
public enum ResourceClaimKind: String, Codable, Sendable { case physical, logicalReservation }

/// Describes the same last-accepted resource record as its source snapshot. No lease is acquired.
public struct ResourceSemantics: Codable, Sendable, Equatable {
    public let kind: ResourceClaimKind
    public let lease: LeasePresentation
    public init(kind: ResourceClaimKind = .physical, lease: LeasePresentation = .unknown) {
        self.kind = kind; self.lease = lease
    }
}

public enum QueueKind: String, Codable, Sendable { case merge, resource }
public struct QueueObservation: Codable, Sendable, Equatable {
    public let kind: QueueKind
    public let laneID: String
    /// Host that owns this lane; it may differ from the observing source host.
    public let machine: MachineIdentity
    public let ticketID: String
    public let jobKey: String?
    public let resource: ResourceIdentity?
    public let repository: RepositoryIdentity?
    public let branch: String?
    public let ageNanoseconds: UInt64?
    public let blocker: String?
    /// Runner vocabulary is preserved, including unfamiliar states; it implies no proof.
    public let runnerState: String?
    /// Only a positive source-defined position is displayed; never calculated across lanes.
    public let position: Int?
    public init(kind: QueueKind, machine: MachineIdentity, laneID: String, ticketID: String, jobKey: String? = nil,
                resource: ResourceIdentity? = nil, repository: RepositoryIdentity? = nil,
                branch: String? = nil, ageNanoseconds: UInt64? = nil, blocker: String? = nil,
                runnerState: String? = nil, position: Int? = nil) {
        self.kind = kind; self.machine = machine; self.laneID = laneID; self.ticketID = ticketID; self.jobKey = jobKey
        self.resource = resource; self.repository = repository; self.branch = branch
        self.ageNanoseconds = ageNanoseconds; self.blocker = blocker; self.runnerState = runnerState
        self.position = position
    }
}

public enum DeviceConnection: String, Codable, Sendable { case attached, disconnected, unknown }
public enum DeviceReadiness: String, Codable, Sendable {
    case ready, locked, developerModeDisabled, unpaired, unknown
}
public struct DeviceObservation: Codable, Sendable, Equatable {
    public let resource: ResourceIdentity
    public let connection: DeviceConnection
    public let readiness: DeviceReadiness
    public let lease: LeasePresentation
    public let blocker: String?
    public init(resource: ResourceIdentity, connection: DeviceConnection = .unknown,
                readiness: DeviceReadiness = .unknown, lease: LeasePresentation = .unknown,
                blocker: String? = nil) {
        self.resource = resource; self.connection = connection; self.readiness = readiness
        self.lease = lease; self.blocker = blocker
    }
}

/// An opaque evidence location supplied by its owner, never opened or authenticated by projection.
public struct PresentationProof: Codable, Sendable, Equatable {
    public let reference: String
    public init(reference: String) { self.reference = reference }
}
/// Only the runner can supply a real remote-ancestry observation. A test pass cannot create one.
public struct RunnerAncestryObservation: Codable, Sendable, Equatable {
    public let runnerID: String
    public let candidateCommit: String
    public let remoteCommit: String
    public let isVerifiedAncestor: Bool
    public let proof: PresentationProof
    public init(runnerID: String, candidateCommit: String, remoteCommit: String,
                isVerifiedAncestor: Bool, proof: PresentationProof) {
        self.runnerID = runnerID; self.candidateCommit = candidateCommit; self.remoteCommit = remoteCommit
        self.isVerifiedAncestor = isVerifiedAncestor; self.proof = proof
    }
}
public struct GateEvidenceObservation: Codable, Sendable, Equatable {
    public let run: RunIdentity
    public let tests: ResultCompleteness?
    public let fullGateProof: PresentationProof?
    public let remoteAncestry: RunnerAncestryObservation?
    public let acceptance: PresentationProof?
    public init(run: RunIdentity, tests: ResultCompleteness? = nil, fullGateProof: PresentationProof? = nil,
                remoteAncestry: RunnerAncestryObservation? = nil, acceptance: PresentationProof? = nil) {
        self.run = run; self.tests = tests; self.fullGateProof = fullGateProof
        self.remoteAncestry = remoteAncestry; self.acceptance = acceptance
    }
}

/// Native observers retain these annotations with the same accepted snapshot, including on read loss.
/// Snapshot jobs/resources supply identities; annotations never perform collection or infer readiness.
public struct PresentationSource: Codable, Sendable, Equatable {
    public let snapshot: SourceSnapshot
    public let resources: [String: ResourceSemantics]
    public let queues: [QueueObservation]
    public let devices: [DeviceObservation]
    public let evidence: [GateEvidenceObservation]
    public init(snapshot: SourceSnapshot, resources: [String: ResourceSemantics] = [:],
                queues: [QueueObservation] = [], devices: [DeviceObservation] = [],
                evidence: [GateEvidenceObservation] = []) {
        self.snapshot = snapshot; self.resources = resources; self.queues = queues
        self.devices = devices; self.evidence = evidence
    }
}

public struct JobSemanticLabel: Codable, Sendable, Equatable {
    public let key: String
    public let primaryItem: WorkItemReference?
    public let additionalItemCount: Int
    public let knownLabel: String?
}
public struct JobProjection: Codable, Sendable, Equatable {
    public let source: SourceIdentity
    public let localJobKey: String
    public let correlation: JobCorrelation
    public let label: JobSemanticLabel
    public let stageKey: String
    /// Unknown future envelope versions retain their input but cannot join a known gate.
    public let unsupportedEnvelope: Bool
}
public struct SourcedGateEvidence: Codable, Sendable, Equatable {
    public let source: SourceIdentity
    public let observation: GateEvidenceObservation
}
public struct GateProjection: Codable, Sendable, Equatable {
    public let identity: RunIdentity
    public let jobs: [JobProjection]
    public let evidence: [SourcedGateEvidence]
}
public struct ResourceClaimProjection: Codable, Sendable, Equatable {
    public let source: SourceIdentity
    public let localResourceKey: String
    public let observation: ResourceObservation
    public let semantics: ResourceSemantics
    public let job: JobProjection?
}
public struct ResourceProjection: Codable, Sendable, Equatable {
    public let identity: ResourceIdentity
    public let claims: [ResourceClaimProjection]
    /// Known last-observed physical occupancy, not a fresh capacity or CPU-utilization measurement.
    public let hasPhysicalOccupancy: Bool
    public let lease: LeasePresentation
}
public struct QueueProjection: Codable, Sendable, Equatable {
    public let source: SourceIdentity
    public let observation: QueueObservation
    public let job: JobProjection?
    public let position: Int?
    public let invalidPosition: Bool
}
public struct DeviceProjection: Codable, Sendable, Equatable {
    public let source: SourceIdentity
    public let observation: DeviceObservation
}
public struct PresentationProjection: Codable, Sendable, Equatable {
    /// Complete source snapshots preserve status, age, last values and continuity diagnostics.
    public let sources: [SourceSnapshot]
    public let gates: [GateProjection]
    public let jobs: [JobProjection]
    public let resources: [ResourceProjection]
    public let queues: [QueueProjection]
    public let devices: [DeviceProjection]
    public var logicalGateCount: Int { gates.count }
    public var knownOccupiedResourceCount: Int { resources.filter(\.hasPhysicalOccupancy).count }
}

public enum PresentationPolicy {
    public static func project(_ inputs: [PresentationSource]) -> PresentationProjection {
        var jobs: [JobProjection] = [], gateIDs: [RunIdentity] = [], seenGates: Set<RunIdentity> = []
        var gateJobs: [RunIdentity: [JobProjection]] = [:]
        var evidence: [RunIdentity: [SourcedGateEvidence]] = [:]
        var resourceIDs: [ResourceIdentity] = [], seenResources: Set<ResourceIdentity> = [], claims: [ResourceIdentity: [ResourceClaimProjection]] = [:]
        var queues: [QueueProjection] = [], devices: [DeviceProjection] = []
        func rememberGate(_ identity: RunIdentity) {
            if seenGates.insert(identity).inserted { gateIDs.append(identity) }
        }
        for input in inputs {
            let snapshot = input.snapshot, source = snapshot.source
            var localJobs: [String: JobProjection] = [:]
            for key in snapshot.values.jobs.keys.sorted() {
                let correlation = snapshot.values.jobs[key]!
                let envelope: RunEnvelope?
                let knownLabel: String?
                switch correlation {
                case .explicit(let value), .inferred(let value): envelope = value; knownLabel = nil
                case .unknown(let label): envelope = nil; knownLabel = label
                }
                let items = envelope?.batchMembers.flatMap(\.workItems) ?? []
                let unsupported = envelope.map { $0.version != 1 } ?? false
                let labelKey = envelope == nil ? "job.unlinked" : unsupported ? "job.unsupported" :
                    items.isEmpty ? "job.repository" : "job.workItems"
                let stageKey: String
                switch unsupported ? nil : envelope?.stage {
                case "testing": stageKey = "stage.testing"
                case "building": stageKey = "stage.building"
                case "waiting": stageKey = "stage.waiting"
                default: stageKey = "stage.unknown"
                }
                let job = JobProjection(source: source, localJobKey: key, correlation: correlation,
                    label: JobSemanticLabel(key: labelKey, primaryItem: items.first,
                        additionalItemCount: max(0, items.count - 1), knownLabel: knownLabel),
                    stageKey: stageKey, unsupportedEnvelope: unsupported)
                jobs.append(job); localJobs[key] = job
                if let envelope, !unsupported {
                    rememberGate(envelope.identity); gateJobs[envelope.identity, default: []].append(job)
                }
            }
            for key in snapshot.values.resources.keys.sorted() {
                let observation = snapshot.values.resources[key]!, id = observation.identity
                if seenResources.insert(id).inserted { resourceIDs.append(id) }
                claims[id, default: []].append(ResourceClaimProjection(source: source, localResourceKey: key,
                    observation: observation, semantics: input.resources[key] ?? ResourceSemantics(),
                    job: observation.jobKey.flatMap { localJobs[$0] }))
            }
            for queue in input.queues {
                queues.append(QueueProjection(source: source, observation: queue,
                    job: queue.jobKey.flatMap { localJobs[$0] }, position: queue.position.flatMap { $0 > 0 ? $0 : nil },
                    invalidPosition: queue.position.map { $0 <= 0 } ?? false))
            }
            devices += input.devices.map { DeviceProjection(source: source, observation: $0) }
            for value in input.evidence {
                rememberGate(value.run)
                evidence[value.run, default: []].append(SourcedGateEvidence(source: source, observation: value))
            }
        }
        let resources = resourceIDs.map { id in
            let records = claims[id]!
            let physical = records.filter { $0.semantics.kind == .physical }
            let states = Set(physical.map { $0.semantics.lease.rawValue })
            let lease: LeasePresentation = states.count > 1 ? .conflicting : physical.first?.semantics.lease ?? .unknown
            return ResourceProjection(identity: id, claims: records,
                hasPhysicalOccupancy: physical.contains { $0.semantics.lease == .occupied }, lease: lease)
        }
        return PresentationProjection(sources: inputs.map(\.snapshot),
            gates: gateIDs.map { GateProjection(identity: $0, jobs: gateJobs[$0] ?? [], evidence: evidence[$0] ?? []) },
            jobs: jobs, resources: resources, queues: queues, devices: devices)
    }
}

public struct PresentationFixture: Codable, Sendable, Equatable {
    public let version: Int
    public let sources: [PresentationSource]
    public init(version: Int = 1, sources: [PresentationSource]) { self.version = version; self.sources = sources }
}
public struct PresentationTranscript: Codable, Sendable, Equatable {
    public let version: Int
    public let mode: String
    public let provenance: FixtureProvenance
    public let receivedAtNanoseconds: UInt64
    public let projection: PresentationProjection
    public let logicalGateCount: Int
    public let knownOccupiedResourceCount: Int
    public let issue: FixtureIssue?
    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}
extension FixtureEnvironment {
    public func replayPresentation(_ url: URL) -> PresentationTranscript {
        func transcript(_ sources: [PresentationSource] = [], _ issue: FixtureIssue? = nil) -> PresentationTranscript {
            let projection = PresentationPolicy.project(sources)
            return PresentationTranscript(version: 1, mode: "presentation-fixture",
                provenance: FixtureProvenance(kind: "fixture", path: url.standardizedFileURL.path),
                receivedAtNanoseconds: clock.nowNanoseconds(), projection: projection,
                logicalGateCount: projection.logicalGateCount,
                knownOccupiedResourceCount: projection.knownOccupiedResourceCount, issue: issue)
        }
        let data: Data
        do { data = try reader.read(url) } catch { return transcript([], .unreadable) }
        let fixture: PresentationFixture
        do { fixture = try JSONDecoder().decode(PresentationFixture.self, from: data) }
        catch { return transcript([], .malformed) }
        guard fixture.version == 1 else { return transcript([], .unsupportedVersion) }
        guard fixture.sources.allSatisfy({ ($0.snapshot.receivedAtNanoseconds ?? 0) <= clock.nowNanoseconds() })
        else { return transcript([], .clockBeforeObservation) }
        return transcript(fixture.sources)
    }
}
