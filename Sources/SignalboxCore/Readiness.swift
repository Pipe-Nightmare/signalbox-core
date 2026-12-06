import Foundation

/// Exact controller-supplied context, not a lease or an execution authorization.
/// There is deliberately no default disk threshold or synthesized environment.
public struct ReadinessRequirements: Codable, Sendable, Equatable {
    public let identifier: UUID
    public let environment: ArtifactEnvironment
    public let workKind: WorkKind
    public let minimumStorageBytes: UInt64
    public init(identifier: UUID, environment: ArtifactEnvironment, workKind: WorkKind, minimumStorageBytes: UInt64) {
        self.identifier = identifier; self.environment = environment
        self.workKind = workKind; self.minimumStorageBytes = minimumStorageBytes
    }
}

/// A nil requirement explicitly clears previously supplied context; it never means compatible.
public struct ReadinessContext: Codable, Sendable, Equatable {
    public let source: SourceIdentity
    public let requirements: ReadinessRequirements?
    public init(source: SourceIdentity, requirements: ReadinessRequirements?) {
        self.source = source; self.requirements = requirements
    }
}

public enum ReadinessAdvice: String, Codable, Sendable { case ready, blocked, unknown }
public enum ReadinessBlocker: String, Codable, Sendable, CaseIterable {
    case requirementsUnknown, environmentMismatch, capabilitiesUnavailable, runtimeInventoryIncomplete
    case toolsUnavailable, storageUnavailable, storageLow, leaseUnavailable, capacityOccupied
    case pressure, pressureUnknown, externalPowerRequired, powerUnknown, sleeping, presenceUnknown
    case executionUserUnavailable, paused, draining
}

/// Native-produced observations and advice. Nil observation fields mean unknown.
/// Core neither derives readiness from connectivity nor interprets authoritative lease policy.
public struct ReadinessReport: Codable, Sendable, Equatable {
    public let requirements: ReadinessRequirements?
    public let capabilities: WorkerCapabilities?
    public let runtimeInventoryComplete: Bool?
    public let externalPower: Bool?
    public let pressureNormal: Bool?
    public let awake: Bool?
    public let executionUserAvailable: Bool?
    public let batteryAllowed: Bool
    public let lease: LeasePresentation
    public let advice: ReadinessAdvice
    public let blockers: [ReadinessBlocker]
    public init(requirements: ReadinessRequirements? = nil, capabilities: WorkerCapabilities? = nil,
                runtimeInventoryComplete: Bool? = nil, externalPower: Bool? = nil,
                pressureNormal: Bool? = nil, awake: Bool? = nil, executionUserAvailable: Bool? = nil,
                batteryAllowed: Bool = false, lease: LeasePresentation = .unknown,
                advice: ReadinessAdvice = .unknown, blockers: [ReadinessBlocker] = []) {
        self.requirements = requirements; self.capabilities = capabilities
        self.runtimeInventoryComplete = runtimeInventoryComplete; self.externalPower = externalPower
        self.pressureNormal = pressureNormal; self.awake = awake; self.executionUserAvailable = executionUserAvailable
        self.batteryAllowed = batteryAllowed; self.lease = lease; self.advice = advice; self.blockers = blockers
    }
}

/// Report and work/resource changes share one source, generation and sequence.
/// A reconciliation response echoes ControlFrame.requestID and must contain a full event.
public struct ReadinessSnapshot: Codable, Sendable, Equatable {
    public let event: SnapshotEvent
    public let report: ReadinessReport
    public let inReplyTo: UUID?
    public init(event: SnapshotEvent, report: ReadinessReport, inReplyTo: UUID? = nil) {
        self.event = event; self.report = report; self.inReplyTo = inReplyTo
    }
}

public enum ReadinessRequirementsMatch: String, Codable, Sendable { case matched, mismatched, unknown }
public struct ReadinessContact: Codable, Sendable, Equatable {
    public let source: SourceSnapshot
    /// Retained with the last accepted event, even when the source is stale or unreadable.
    public let report: ReadinessReport?
    public let requirementsMatch: ReadinessRequirementsMatch
}

/// A pure receiver: the authenticated native boundary supplies its own receipt clock.
/// It must bind source.machine to the authenticated peer before calling this seam.
public struct ReadinessReceiver: Sendable {
    private var reducer: SourceSnapshotReducer
    private var report: ReadinessReport?
    private var expectedResponse: UUID?
    public init(source: SourceIdentity) { reducer = SourceSnapshotReducer(source: source) }
    public mutating func expectSnapshotResponse(requestID: UUID) { expectedResponse = requestID }

    /// Returns whether both the report and event were accepted. Rejection retains known data.
    @discardableResult public mutating func receive(_ input: ReadinessSnapshot, receivedAtNanoseconds receipt: UInt64) -> Bool {
        guard input.event.source == reducer.source else { return false }
        if let response = input.inReplyTo {
            guard response == expectedResponse, input.event.kind == .full else { return false }
        }
        let event = input.event
        reducer.apply(SnapshotEvent(source: event.source, generation: event.generation, sequence: event.sequence,
            observedAtNanoseconds: event.observedAtNanoseconds, receivedAtNanoseconds: receipt,
            kind: event.kind, values: event.values, removedJobs: event.removedJobs, removedResources: event.removedResources))
        let state = reducer.snapshot(clock: FixedMonotonicClock(nanoseconds: receipt))
        guard !state.snapshotRequired, state.issue == nil,
              state.generation == event.generation, state.sequence == event.sequence else { return false }
        report = input.report
        if input.inReplyTo != nil { expectedResponse = nil }
        return true
    }

    public func contact(clock: any MonotonicClock, requirements: ReadinessRequirements? = nil) -> ReadinessContact {
        let match: ReadinessRequirementsMatch
        if let requirements, let reported = report?.requirements { match = requirements == reported ? .matched : .mismatched }
        else { match = .unknown }
        return ReadinessContact(source: reducer.snapshot(clock: clock), report: report, requirementsMatch: match)
    }
}
