import Foundation

/// Dictionary keys are local to SourceIdentity; global identity lives in each value.
public struct SnapshotValues: Codable, Sendable, Equatable {
    public var jobs: [String: JobCorrelation]
    public var resources: [String: ResourceObservation]
    public init(jobs: [String: JobCorrelation] = [:], resources: [String: ResourceObservation] = [:]) {
        self.jobs = jobs; self.resources = resources
    }
}

public enum SnapshotEventKind: String, Codable, Sendable { case full, delta, partial, unreadable }

public struct SnapshotEvent: Codable, Sendable, Equatable {
    public let source: SourceIdentity
    /// Opaque generation token. A collector restart must choose a new token.
    public let generation: UUID
    public let sequence: UInt64
    /// Source clock value retained for provenance only, never compared with controller time.
    public let observedAtNanoseconds: UInt64?
    /// Controller's monotonic clock domain, supplied by the collector boundary.
    public let receivedAtNanoseconds: UInt64
    public let kind: SnapshotEventKind
    public let values: SnapshotValues
    public let removedJobs: [String]
    public let removedResources: [String]
    public init(source: SourceIdentity, generation: UUID, sequence: UInt64,
                observedAtNanoseconds: UInt64? = nil, receivedAtNanoseconds: UInt64,
                kind: SnapshotEventKind, values: SnapshotValues = SnapshotValues(),
                removedJobs: [String] = [], removedResources: [String] = []) {
        self.source = source; self.generation = generation; self.sequence = sequence
        self.observedAtNanoseconds = observedAtNanoseconds; self.receivedAtNanoseconds = receivedAtNanoseconds
        self.kind = kind; self.values = values; self.removedJobs = removedJobs
        self.removedResources = removedResources
    }
}

public enum SourceStatus: String, Codable, Sendable { case current, empty, partial, stale, unavailable, unknown }
public enum SnapshotIssue: String, Codable, Sendable {
    case snapshotRequired, outOfOrder, generationChanged, partial, unreadable, clockBeforeReceipt, unsupportedEnvelope
}

public struct SourceSnapshot: Codable, Sendable, Equatable {
    public let source: SourceIdentity
    public let generation: UUID?
    public let sequence: UInt64?
    public let observedAtNanoseconds: UInt64?
    public let receivedAtNanoseconds: UInt64?
    public let ageNanoseconds: UInt64?
    public let status: SourceStatus
    public let snapshotRequired: Bool
    public let issue: SnapshotIssue?
    public let values: SnapshotValues
}

/// Pure receipt-clock reducer. Full snapshots heal continuity; rejected deltas never erase state.
public struct SourceSnapshotReducer: Sendable {
    public let source: SourceIdentity
    private var generation: UUID?
    private var retiredGenerations: Set<UUID> = []
    private var sequence: UInt64?
    private var observed: UInt64?
    private var received: UInt64?
    private var latestReceipt: UInt64?
    private var highestSequence: [UUID: UInt64] = [:]
    private var pendingGeneration: UUID?
    private var required = true
    private var issue: SnapshotIssue? = .snapshotRequired
    private var values = SnapshotValues()

    public init(source: SourceIdentity) { self.source = source }

    public mutating func apply(_ event: SnapshotEvent) {
        guard event.source == source else { return }
        if retiredGenerations.contains(event.generation) { required = true; issue = .outOfOrder; return }
        if let latestReceipt, event.receivedAtNanoseconds < latestReceipt {
            required = true; issue = .outOfOrder; return
        }
        latestReceipt = event.receivedAtNanoseconds
        if event.kind == .unreadable { issue = .unreadable; required = true; return }
        if event.kind == .partial { issue = .partial; required = true; return }
        if event.values.jobs.values.contains(where: { link in
            switch link {
            case .explicit(let envelope), .inferred(let envelope): return envelope.version != 1
            case .unknown: return false
            }
        }) { issue = .unsupportedEnvelope; required = true; return }
        let previousHigh = highestSequence[event.generation]
        highestSequence[event.generation] = max(previousHigh ?? 0, event.sequence)
        if let previousHigh, event.sequence < previousHigh ||
            (event.kind == .delta && event.sequence == previousHigh) {
            required = true; issue = .outOfOrder; return
        }
        if event.kind == .full {
            // A restart first seen in a delta cannot be healed by the old generation, but a
            // full from any new generation (including a second restart) heals it.
            if pendingGeneration != nil, event.generation == generation {
                required = true; issue = .generationChanged; return
            }
            if event.generation == generation, let sequence, event.sequence <= sequence {
                required = true; issue = .outOfOrder; return
            }
            if let generation, generation != event.generation { retiredGenerations.insert(generation) }
            // A restart that never sent a full is superseded too, so its late traffic is refused.
            if let pendingGeneration, pendingGeneration != event.generation {
                retiredGenerations.insert(pendingGeneration)
            }
            generation = event.generation; sequence = event.sequence
            pendingGeneration = nil; values = event.values
            observed = event.observedAtNanoseconds; received = event.receivedAtNanoseconds
            required = false; issue = nil
            return
        }
        guard let generation, let sequence else { issue = .snapshotRequired; required = true; return }
        guard event.generation == generation else {
            if let pendingGeneration, pendingGeneration != event.generation {
                retiredGenerations.insert(pendingGeneration)
            }
            pendingGeneration = event.generation; issue = .generationChanged; required = true; return
        }
        guard !required, sequence < UInt64.max, event.sequence == sequence + 1 else {
            issue = event.sequence <= sequence ? .outOfOrder : .snapshotRequired
            required = true; return
        }
        for key in event.removedJobs { values.jobs.removeValue(forKey: key) }
        for key in event.removedResources { values.resources.removeValue(forKey: key) }
        values.jobs.merge(event.values.jobs) { _, new in new }
        values.resources.merge(event.values.resources) { _, new in new }
        self.sequence = event.sequence; observed = event.observedAtNanoseconds
        received = event.receivedAtNanoseconds; issue = nil
    }

    public func snapshot(clock: any MonotonicClock, staleAfterNanoseconds: UInt64 = 30_000_000_000,
                         unavailableAfterNanoseconds: UInt64 = 60_000_000_000) -> SourceSnapshot {
        let now = clock.nowNanoseconds()
        let age = received.flatMap { now >= $0 ? now - $0 : nil }
        let status: SourceStatus
        var outputIssue = issue
        if received != nil && age == nil { status = .unknown; outputIssue = .clockBeforeReceipt }
        else if issue == .unreadable { status = .unavailable }
        else if let age, age >= max(staleAfterNanoseconds, unavailableAfterNanoseconds) { status = .unavailable }
        else if let age, age >= staleAfterNanoseconds { status = .stale }
        else if issue == .partial { status = .partial }
        else if required || received == nil { status = .unknown }
        else { status = values.jobs.isEmpty && values.resources.isEmpty ? .empty : .current }
        return SourceSnapshot(source: source, generation: generation, sequence: sequence,
            observedAtNanoseconds: observed, receivedAtNanoseconds: received, ageNanoseconds: age,
            status: status, snapshotRequired: required, issue: outputIssue, values: values)
    }
}

public struct SnapshotFixture: Codable, Sendable, Equatable {
    public let version: Int
    public let sources: [SourceIdentity]
    public let events: [SnapshotEvent]
    public init(version: Int = 1, sources: [SourceIdentity], events: [SnapshotEvent]) {
        self.version = version; self.sources = sources; self.events = events
    }
}

public struct SnapshotTranscript: Codable, Sendable, Equatable {
    public let version: Int
    public let mode: String
    public let provenance: FixtureProvenance
    public let sources: [SourceSnapshot]
    /// One intermediate state for every input event, allowing inspection of a gap and recovery.
    public let timeline: [SourceSnapshot]
    public let issue: FixtureIssue?
    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

extension FixtureEnvironment {
    public func replaySnapshots(_ url: URL) -> SnapshotTranscript {
        let provenance = FixtureProvenance(kind: "fixture", path: url.standardizedFileURL.path)
        func unknown(_ issue: FixtureIssue) -> SnapshotTranscript {
            SnapshotTranscript(version: 1, mode: "snapshot-fixture", provenance: provenance,
                sources: [], timeline: [], issue: issue)
        }
        let data: Data
        do { data = try reader.read(url) } catch { return unknown(.unreadable) }
        let fixture: SnapshotFixture
        do { fixture = try JSONDecoder().decode(SnapshotFixture.self, from: data) }
        catch { return unknown(.malformed) }
        guard fixture.version == 1 else { return unknown(.unsupportedVersion) }
        var reducers: [SourceIdentity: SourceSnapshotReducer] = [:]
        var order: [SourceIdentity] = []
        for source in fixture.sources + fixture.events.map(\.source) where reducers[source] == nil {
            reducers[source] = SourceSnapshotReducer(source: source); order.append(source)
        }
        var timeline: [SourceSnapshot] = []
        for event in fixture.events {
            reducers[event.source]?.apply(event)
            if let snapshot = reducers[event.source]?.snapshot(
                clock: FixedMonotonicClock(nanoseconds: event.receivedAtNanoseconds)) {
                timeline.append(snapshot)
            }
        }
        return SnapshotTranscript(version: 1, mode: "snapshot-fixture", provenance: provenance,
            sources: order.compactMap { reducers[$0]?.snapshot(clock: clock) }, timeline: timeline, issue: nil)
    }
}
