# Stable admission exchanges — Core B-02

A controller could not reserve a simulator or retain its waiting ticket through the shared
wire. This repairs the existing SPEC “Trusted versioned operations” and architecture
“Worker enrolment”/“Remote execution” promises: one supervisor per enrolled machine/user,
exact owned reservations and original waiting order. It adds no capacity or execution policy.

## Version and public API

Explicit **protocol 1.2** adds `ControlOperation.admissionRequest(AdmissionRequest)` and
`.admissionResponse(AdmissionResponse)`. The ordinary `ProtocolVersion()` remains 1.0;
readiness remains 1.1. New admission operations in minor 0/1 reject `unsupportedMinor`.
Unknown major, operation, enum case or undeclared field, including nested optional fields,
fails closed. Known shapes may retain the existing future-minor compatibility. Native
owners enable admission only with explicitly upgraded endpoints; a heartbeat does not
negotiate it. Older endpoints reject these operations. No private JSON fallback is valid.
The control codec caps JSON at 4,259,840 bytes (65,536 before B-03) and requires the four-byte header
check before allocation. It preserves deterministic sorted encoding and the frozen
ContractV1 corpus. Swift consumers must update exhaustive operation/kind switches.

`AdmissionBinding` reuses existing `AttemptIdentity` (run/controller machine, instance and
epoch, partition and generation), a `ResourceIdentity`, and one `backendAttemptID` UUID.
The resource must be pool `simulator` with its canonical uppercase UUID as local resource ID;
the machine is the enrolled Worker installation, never the Studio. Partition text is
1–256 printable Unicode scalars. No other resource or compilation entitlement is supported.

Native services journal an immutable one-to-one mapping from the complete binding and
actual authenticated origin to the backend's canonical lowercase UUID attempt ID. Allocate
one UUID once; do not hash/truncate a slice name, regenerate it on poll, reuse it across
controller epochs/generations, or let a caller rebind a known UUID to another identity.
Reject a collision before calling the backend. Controller and local XPC callers use the
same shared values and sole service; a local request must be bound by native same-user
checks to the service's trusted current run/controller context. Local classification is
derived by that authenticated route, never accepted as a request field.

`AdmissionAction` explicitly separates `acquire(label:)`, `poll(ticket:)`,
`cancelReservation(ticket:)` and `release(ticket:)`. Labels contain 1–256 printable Unicode
scalars (matching backend v1); control, format, private-use and separator characters other
than ordinary space reject. There is no arbitrary command/path, caller PID/process start,
UID, session, root, enrollment, frontend PID, local/controller classification, Studio slot
or build field. Unknown fields reject. Labels and diagnostics are inert display evidence;
native owners sanitize secrets/paths and localize semantic presentation.

Each `AdmissionRequest.sequence` is positive and strictly increasing within its binding.
The sender journals it across reconnects, uses a fresh frame request UUID per exchange and
serializes one exchange at a time. A replacement correlation uses a greater sequence; it
neither cancels nor recreates a waiting ticket. No request timestamp, wait deadline or
retry timer is introduced. `cancelAttempt` remains the separate execution-authority message.

## Reply evidence and correlation

A new response frame has its own independent request UUID. Its `AdmissionResponse` echoes
`inReplyTo`, `requestSequence`, `action` and the **entire binding**. It carries the actual
service `source`, authenticated-session `generation`, strictly increasing service
`sequence`, explicit state, optional opaque visible ticket, defined queue order/position
and up to 16 diagnostics of 1–512 printable Unicode scalars. The service must preserve
actual backend evidence rather than assume success from transport or a free count.

| Backend API v1 evidence | Shared state | Required evidence |
|---|---|---|
| queued | waiting | Stable visible ticket, original positive order, current positive position |
| granted | admitted | Same exact binding and ticket; no queue position |
| blocked | blocked | Preserve bounded blockers; retain known ticket/order if available |
| rejected | refused | Bounded refusal; never inferred as an available simulator |
| cancelled | cancelled | Actual cancellation of the matching waiting ticket |
| released | released | Actual exact owned release after confirmed Shutdown |
| quarantined | quarantined | Release still held because cleanup is unconfirmed |
| Missing/EOF/unsupported/unavailable | unknown | No invented grant or release; retain last-known evidence separately |

Acquire/poll replies may be waiting, admitted, blocked, refused or unknown. Cancellation
may be cancelled, blocked, refused or unknown; release may be released, quarantined,
blocked, refused or unknown. Required tickets and positive queue values are validated by
the codec. Queue position exists only when backed by a defined order; admission/terminal
cleanup replies cannot claim a waiting position. Optional order on a later admitted reply
may be absent because backend v1 does not repeat it; receivers retain the earlier order.

**The visible ticket is a service-created opaque handle, distinct from the private backend
ownership token.** Native service storage binds both to the complete attempt/resource,
authenticated origin and actual helper owner. Resolve it there; never send the private
backend token/owner over this wire, or treat possession/decoding of the visible handle as
authority. Repeated acquire/poll returns the same handle and order. Native services retain
the mapping through waiting/running/cleanup and reconcile service restart explicitly.
A forged handle, wrong binding or controller epoch cannot release anything.

`ControlFrameCodec.authorize` checks controller approval/pin and binds **every admission
request** to the actually presented controller identity/epoch, as it does execution
requests. It is not Worker authentication and does not fence duplicate requests. Native
owners bind request resources to their actual installation and run ownership, journal
request UUID/sequence and exact payload, return cached results for an identical retry,
reject reused correlation with changed payload and serialize backend calls. Never repeat
release/cancel blindly after ambiguous transport; reconcile actual state first.

`AdmissionReceiver(binding:source:generation:)` is a bounded pure response correlator,
not a scheduler or local lease manager. Create it only after real Worker authentication
and source/session binding; never select its generation from an unsolicited reply.
Register the outgoing typed frame with `expectResponse(to:sentAtNanoseconds:)` using the
receiver's local monotonic time. Registration validates the frame, exact binding,
increasing request sequence and known ticket; it replaces only the pending correlation.
`receive(_:receivedAtNanoseconds:)` accepts only an outstanding exact reply with matching
source/session, request UUID/sequence, action, full attempt/resource/backend UUID, stable
ticket/order, increasing service sequence and nonregressing local receipt. Rejected,
unsolicited, consumed, old-session or superseded replies never refresh evidence. An
unknown/refused reply is still valid evidence of that state. Caller-provided values are
validated here as well as through wire decoding.

`contact(clock:)` retains last response/ticket/order and local receipt/age. Its effective
state becomes unknown while pending, before receipt, with a regressed clock, at 30 seconds
stale or at 60 seconds unavailable. The historical `lastResponse` may still say admitted;
it must never be used alone as current admission. These freshness bounds describe evidence,
not a deadline on a queued claim. Even a current admitted observation grants no execution,
artifact eligibility, renewable attempt, whole-gate, landing or Ready authority.

## Backend and native continuation

The already landed backend is claude-config `9ce89dc892f865b2c068b54a815b33e01c944a1f`,
`simulator-lease.py` SHA-256
`94532e4f67565fb6210b1248b28c421ec40f3f1e531a6abdff20c9a3a5e166d2`, API/schema 1.
One trusted long-lived `worker-service` child behind WorkerService owns its actual local
PID/start, enrollment, machine/user/root and one-simulator policy. This Core change
neither modifies nor activates it. Keep its independent 4096-byte request-line bound.
Translate the UUID attempt to lowercase, simulator ID to its canonical uppercase form,
authenticated route to `client`, and public handle to the private token only in the service.
Poll passes the original attempt ID; cancel/release pass its private token. Responses do
not echo request identity themselves: the serial native adapter attaches only the exact
in-flight binding/correlation after validating source/API/schema/state/owner and UDID.
Unknown versions, malformed responses, mismatched ownership/resource, EOF or transport
failure become unknown/refused evidence without starting a replacement owner or claiming
cleanup. Queued/admitted responses preserve the backend token and order through that map.

Worker S-05 must pin the **actual final landed Core commit**, update exhaustive switches,
add authenticated network/XPC routing, journal binding/handles, integrate the pinned
backend supervisor and preserve ticket polling/cancellation/release state. Validate owner
provenance and actual Shutdown before accepting cleanup. Do not use a frontend or Studio
PID as the local owner, create another lease pool, adopt occupied simulators or bypass
local admission. Pause/power/pressure/readiness and artifact/attempt checks stay native.
Control must implement the authenticated sender and correlated reply route at the same
explicit version. Both native owners must run their actual app gates at that pinned SHA.

Permanent package demonstration:

```sh
./test/run.sh test --filter AdmissionTests --enable-code-coverage
```

The `ADMISSION_DEMONSTRATION=` JSON line records actual encoded/decoded acquire, waiting,
same-ticket poll, admitted, release quarantine and actual released data. It is labelled
fixture evidence with synthetic identities; no backend, filesystem, transport, clock,
process, lease or simulator effect runs in Core. Tests reject wrong attempt/resource,
controller epoch, session, correlation, token/order, malformed boundaries and replay.
The unchanged full corpus and readiness suites run in the final canonical package gate.

Native consumer builds, real supervisor/default activation, intended MacBook enrollment,
two actual contenders, unmanaged local occupancy, failure recovery, pairing, physical
hardware, native first-look, whole-gate and runner acceptance remain separately pending.
No consumer pin or native/config source was changed by this package repair.
