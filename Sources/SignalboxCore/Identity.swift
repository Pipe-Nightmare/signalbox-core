import Foundation

/// Installation identity, independent of a host's mutable display name.
public struct MachineIdentity: Codable, Sendable, Hashable {
    public let installationID: UUID
    public init(installationID: UUID) { self.installationID = installationID }
}

public struct QualifiedProcessIdentity: Codable, Sendable, Hashable {
    public let machine: MachineIdentity
    public let bootGeneration: UUID
    public let processID: Int32
    public let startNanoseconds: UInt64
    public init(machine: MachineIdentity, bootGeneration: UUID, processID: Int32, startNanoseconds: UInt64) {
        self.machine = machine; self.bootGeneration = bootGeneration
        self.processID = processID; self.startNanoseconds = startNanoseconds
    }
}

public struct ResourceIdentity: Codable, Sendable, Hashable {
    public let machine: MachineIdentity
    public let poolKind: String
    public let localResourceID: String
    public init(machine: MachineIdentity, poolKind: String, localResourceID: String) {
        self.machine = machine; self.poolKind = poolKind; self.localResourceID = localResourceID
    }
}

public struct RepositoryIdentity: Codable, Sendable, Hashable {
    public let key: String
    public init(key: String) { self.key = key }
}

/// Revision scopes title lookup, so an old tracker title cannot silently name new work.
public struct WorkItemIdentity: Codable, Sendable, Hashable {
    public let repository: RepositoryIdentity
    public let sourceRevision: String
    public let kind: String
    public let id: String
    public init(repository: RepositoryIdentity, sourceRevision: String, kind: String, id: String) {
        self.repository = repository; self.sourceRevision = sourceRevision
        self.kind = kind; self.id = id
    }
}

public struct WorkItemReference: Codable, Sendable, Equatable {
    public let identity: WorkItemIdentity
    public let title: String?
    public init(identity: WorkItemIdentity, title: String?) { self.identity = identity; self.title = title }
}

public struct ControllerIdentity: Codable, Sendable, Hashable {
    public let machine: MachineIdentity
    public let instanceID: UUID
    public let epoch: UInt64
    public init(machine: MachineIdentity, instanceID: UUID, epoch: UInt64) {
        self.machine = machine; self.instanceID = instanceID; self.epoch = epoch
    }
}

public struct RunIdentity: Codable, Sendable, Hashable {
    public let controller: ControllerIdentity
    public let runID: UUID
    public init(controller: ControllerIdentity, runID: UUID) { self.controller = controller; self.runID = runID }
}

public struct BatchMember: Codable, Sendable, Equatable {
    public let repository: RepositoryIdentity
    public let branch: String?
    public let submittedCommit: String?
    public let workItems: [WorkItemReference]
    public init(repository: RepositoryIdentity, branch: String? = nil, submittedCommit: String? = nil,
                workItems: [WorkItemReference] = []) {
        self.repository = repository; self.branch = branch; self.submittedCommit = submittedCommit
        self.workItems = workItems
    }
}

/// Missing legacy metadata remains nil. These are correlation values, never gate authority.
public struct RunEnvelope: Codable, Sendable, Equatable {
    public let version: Int
    public let identity: RunIdentity
    public let repository: RepositoryIdentity
    public let branch: String?
    public let submittedCommit: String?
    public let candidateCommit: String?
    public let candidateTree: String?
    public let batchMembers: [BatchMember]
    public let gate: String?
    public let plan: String?
    public let configuration: String?
    public let stage: String?
    public let partitionID: String?
    public let attemptGeneration: UInt64?
    public init(version: Int = 1, identity: RunIdentity, repository: RepositoryIdentity,
                branch: String? = nil, submittedCommit: String? = nil, candidateCommit: String? = nil,
                candidateTree: String? = nil, batchMembers: [BatchMember] = [], gate: String? = nil,
                plan: String? = nil, configuration: String? = nil, stage: String? = nil,
                partitionID: String? = nil, attemptGeneration: UInt64? = nil) {
        self.version = version; self.identity = identity; self.repository = repository
        self.branch = branch; self.submittedCommit = submittedCommit; self.candidateCommit = candidateCommit
        self.candidateTree = candidateTree; self.batchMembers = batchMembers; self.gate = gate
        self.plan = plan; self.configuration = configuration; self.stage = stage
        self.partitionID = partitionID; self.attemptGeneration = attemptGeneration
    }
}

/// Enum cases preserve the evidence kind, including legacy labels with no invented run.
public enum JobCorrelation: Codable, Sendable, Equatable {
    case explicit(RunEnvelope)
    case inferred(RunEnvelope)
    case unknown(knownLabel: String)
}

public struct SourceIdentity: Codable, Sendable, Hashable {
    public let machine: MachineIdentity
    public let localSourceID: String
    public init(machine: MachineIdentity, localSourceID: String) {
        self.machine = machine; self.localSourceID = localSourceID
    }
}

public struct ResourceObservation: Codable, Sendable, Equatable {
    public let identity: ResourceIdentity
    public let process: QualifiedProcessIdentity?
    /// A key in this source's job dictionary, not a global slice ID.
    public let jobKey: String?
    public init(identity: ResourceIdentity, process: QualifiedProcessIdentity? = nil, jobKey: String? = nil) {
        self.identity = identity; self.process = process; self.jobKey = jobKey
    }
}
