import Foundation

/// One durable reservation identity. The service journals a unique backend UUID for this
/// exact attempt/resource; decoding neither creates that mapping nor grants ownership.
public struct AdmissionBinding: Codable, Sendable, Equatable {
    public let attempt: AttemptIdentity
    public let backendAttemptID: UUID
    public let resource: ResourceIdentity
    public init(attempt: AttemptIdentity, backendAttemptID: UUID, resource: ResourceIdentity) {
        self.attempt = attempt; self.backendAttemptID = backendAttemptID; self.resource = resource
    }
    fileprivate var isValid: Bool {
        admissionText(attempt.partitionID, limit: 256) && resource.poolKind == "simulator" &&
            UUID(uuidString: resource.localResourceID)?.uuidString == resource.localResourceID
    }
}

/// Tickets are opaque public correlation handles, never the backend's private ownership
/// token. The native service resolves a handle only in its authenticated attempt mapping.
public enum AdmissionAction: Codable, Sendable, Equatable {
    case acquire(label: String)
    case poll(ticket: UUID)
    case cancelReservation(ticket: UUID)
    case release(ticket: UUID)
    public enum Kind: String, Codable, Sendable, CaseIterable { case acquire, poll, cancelReservation, release }
    public var kind: Kind {
        switch self {
        case .acquire: .acquire
        case .poll: .poll
        case .cancelReservation: .cancelReservation
        case .release: .release
        }
    }
    public var ticket: UUID? {
        switch self {
        case .acquire: nil
        case .poll(let ticket), .cancelReservation(let ticket), .release(let ticket): ticket
        }
    }
}

public struct AdmissionRequest: Codable, Sendable, Equatable {
    public let binding: AdmissionBinding
    /// Strictly increasing per binding, retained by the sender across reconnects.
    public let sequence: UInt64
    public let action: AdmissionAction
    public init(binding: AdmissionBinding, sequence: UInt64, action: AdmissionAction) {
        self.binding = binding; self.sequence = sequence; self.action = action
    }
    func validate() throws {
        guard binding.isValid, sequence > 0 else { throw FrameRejection.malformed }
        if case .acquire(let label) = action, !admissionText(label, limit: 256) { throw FrameRejection.malformed }
    }
}

/// These are backend/native observations. Even `admitted` is not an execution, artifact,
/// renewable attempt, whole-gate or landing authorization.
public enum AdmissionState: String, Codable, Sendable, CaseIterable {
    case waiting, admitted, blocked, refused, cancelled, released, quarantined, unknown
}

public struct AdmissionResponse: Codable, Sendable, Equatable {
    public let binding: AdmissionBinding
    public let inReplyTo: UUID
    public let requestSequence: UInt64
    public let action: AdmissionAction.Kind
    public let source: SourceIdentity
    /// Supplied from the authenticated service session; never adopted from an unsolicited reply.
    public let generation: UUID
    public let sequence: UInt64
    public let state: AdmissionState
    public let ticket: UUID?
    public let order: UInt64?
    public let position: UInt64?
    /// Bounded display evidence, not commands or paths to open. Native owners redact/localize it.
    public let diagnostics: [String]
    public init(binding: AdmissionBinding, inReplyTo: UUID, requestSequence: UInt64,
                action: AdmissionAction.Kind, source: SourceIdentity, generation: UUID,
                sequence: UInt64, state: AdmissionState, ticket: UUID? = nil,
                order: UInt64? = nil, position: UInt64? = nil, diagnostics: [String] = []) {
        self.binding = binding; self.inReplyTo = inReplyTo; self.requestSequence = requestSequence
        self.action = action; self.source = source; self.generation = generation; self.sequence = sequence
        self.state = state; self.ticket = ticket; self.order = order; self.position = position; self.diagnostics = diagnostics
    }
    func validate() throws {
        guard binding.isValid, source.machine == binding.resource.machine,
              admissionText(source.localSourceID, limit: 256), sequence > 0, requestSequence > 0,
              diagnostics.count <= 16, diagnostics.allSatisfy({ admissionText($0, limit: 512) }),
              order == nil || (ticket != nil && order! > 0),
              position == nil || (order != nil && position! > 0) else { throw FrameRejection.malformed }
        switch state {
        case .waiting:
            guard ticket != nil, order != nil, position != nil else { throw FrameRejection.malformed }
        case .admitted, .cancelled, .released, .quarantined:
            guard ticket != nil, position == nil else { throw FrameRejection.malformed }
        case .blocked, .refused, .unknown: break
        }
        let validState: Bool
        switch action {
        case .acquire, .poll: validState = [.waiting, .admitted, .blocked, .refused, .unknown].contains(state)
        case .cancelReservation: validState = [.cancelled, .blocked, .refused, .unknown].contains(state)
        case .release: validState = [.released, .quarantined, .blocked, .refused, .unknown].contains(state)
        }
        guard validState else { throw FrameRejection.malformed }
    }
}

public enum AdmissionRejection: String, Error, Sendable { case wrongBinding, wrongTicket, outOfOrder }

public struct AdmissionContact: Codable, Sendable, Equatable {
    /// Unknown while pending, stale, unavailable, or before receipt. Never implies execution authority.
    public let state: AdmissionState
    public let availability: AttemptAvailability?
    public let lastResponse: AdmissionResponse?
    public let ticket: UUID?
    public let order: UInt64?
    public let receivedAtNanoseconds: UInt64?
    public let ageNanoseconds: UInt64?
    public let responsePending: Bool
}

/// A bounded single-exchange correlator, not a lease/scheduler state machine. Native code
/// authenticates the Worker and binds its source/session before supplying these values.
/// A new session requires reconciliation by that owner, never automatic foreign cleanup.
public struct AdmissionReceiver: Sendable {
    public let binding: AdmissionBinding
    public let source: SourceIdentity
    public let generation: UUID
    private var pending: (UUID, AdmissionRequest)?
    private var requestSequence: UInt64 = 0
    private var lastLocalTime: UInt64?
    private var response: AdmissionResponse?
    private var received: UInt64?
    private var ticket: UUID?
    private var order: UInt64?
    public init(binding: AdmissionBinding, source: SourceIdentity, generation: UUID) {
        self.binding = binding; self.source = source; self.generation = generation
    }

    /// A replacement supersedes only correlation, never cancels/recreates a backend ticket.
    /// Persist sender sequence and use a new frame request UUID for each exchange.
    public mutating func expectResponse(to frame: ControlFrame, sentAtNanoseconds sent: UInt64) throws {
        _ = try ControlFrameCodec.encode(frame)
        guard case .admissionRequest(let request) = frame.operation else { throw FrameRejection.malformed }
        guard request.binding == binding else { throw AdmissionRejection.wrongBinding }
        guard request.sequence > requestSequence, lastLocalTime == nil || sent >= lastLocalTime! else {
            throw AdmissionRejection.outOfOrder
        }
        if let known = ticket, let supplied = request.action.ticket, known != supplied { throw AdmissionRejection.wrongTicket }
        pending = (frame.requestID, request); requestSequence = request.sequence; lastLocalTime = sent
    }

    @discardableResult public mutating func receive(_ frame: ControlFrame, receivedAtNanoseconds receipt: UInt64) -> Bool {
        guard (try? ControlFrameCodec.encode(frame)) != nil,
              case .admissionResponse(let reply) = frame.operation, let pending,
              reply.binding == binding, reply.source == source, reply.generation == generation,
              reply.inReplyTo == pending.0, reply.requestSequence == pending.1.sequence,
              reply.action == pending.1.action.kind,
              response == nil || reply.sequence > response!.sequence,
              lastLocalTime == nil || receipt >= lastLocalTime!,
              ticket == nil || reply.ticket == nil || reply.ticket == ticket,
              pending.1.action.ticket == nil || reply.ticket == nil || reply.ticket == pending.1.action.ticket,
              order == nil || reply.order == nil || reply.order == order else { return false }
        response = reply; received = receipt; lastLocalTime = receipt; self.pending = nil
        if let value = reply.ticket { ticket = value }
        if let value = reply.order { order = value }
        return true
    }

    public func contact(clock: any MonotonicClock) -> AdmissionContact {
        let now = clock.nowNanoseconds()
        let age = received.flatMap { now >= $0 ? now - $0 : nil }
        let availability: AttemptAvailability? = age.map {
            $0 >= 60_000_000_000 ? .unavailable : ($0 >= 30_000_000_000 ? .stale : .fresh)
        }
        return AdmissionContact(state: availability == .fresh && pending == nil ? (response?.state ?? .unknown) : .unknown,
            availability: availability, lastResponse: response, ticket: ticket, order: order,
            receivedAtNanoseconds: received, ageNanoseconds: age, responsePending: pending != nil)
    }
}

/// Python's backend uses printable Unicode scalars and a 256-character label bound.
/// Also bound UTF-8 size through the outer codec; no control/format/private-use text.
private func admissionText(_ value: String, limit: Int) -> Bool {
    guard !value.isEmpty, value.unicodeScalars.count <= limit else { return false }
    return value.unicodeScalars.allSatisfy { scalar in
        if scalar == " " { return true }
        switch scalar.properties.generalCategory {
        case .control, .format, .surrogate, .privateUse, .unassigned, .lineSeparator, .paragraphSeparator, .spaceSeparator: return false
        default: return true
        }
    }
}
