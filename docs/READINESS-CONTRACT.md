# Ordered readiness extension — Core B-01

Readiness and known work could not cross the shared wire because version 1.0 offered
capabilities, a sequence-only heartbeat and a full-snapshot request without a response.
This is a missing part of the existing promise, not a new admission policy: SPEC.md
“Correlation and observation” requires ordered snapshots and retained last-known data;
ARCHITECTURE.md “Worker enrolment” specifies exact capabilities, power preference,
pressure/storage blockers and authoritative observation; “Live observation” specifies
10-second heartbeats, significant changes, receipt-clock age and full reconciliation.

## Public values and version

The additive **protocol 1.1** operations are `readinessContext(ReadinessContext)` and
`readinessSnapshot(ReadinessSnapshot)`. Existing public initializers and version-1.0
operations, including `requestSnapshot(SourceIdentity)`, retain their encoded meanings.
`ProtocolVersion()` intentionally still defaults to 1.0. A new operation in a frame
claiming minor 0 rejects with `unsupportedMinor`; unknown major, operation, enum and
undeclared fields (even purported optional fields) still fail closed. Known optional
observation fields may be absent and mean unknown. The control codec's payload bound (65,536 bytes until B-03, now 4,259,840),
preallocation header check and separate artifact stream are unchanged.

Consumers must explicitly send 1.1 and upgrade both endpoints before enabling these
operations. An older decoder rejects unfamiliar operations; never fall back to an
unstructured payload, infer support from a heartbeat, or treat rejection as ready.
Existing future minors remain accepted for known shapes only. Added Swift enum cases
require consumers to update any exhaustive operation/kind/rejection switches.
The frozen `ContractV1` corpus and all its expected outputs remain unchanged.

`ReadinessRequirements` carries an opaque context UUID, the existing exact
`ArtifactEnvironment`, `WorkKind` and an explicitly supplied minimum storage value.
Control supplies it from trusted candidate/configuration state, including exact SDK,
architecture, Xcode version/build, runtime identifier/build/model and verifier/protocol
version. No synthetic fixture value is a production requirement. A nil context explicitly
clears it. Reports echo the complete requirements they assessed; equality includes every
field, not only the context UUID. Context replacement never refreshes an old report.

`ReadinessReport` holds optional exact `WorkerCapabilities`, inventory completeness,
power, pressure, awake/user observations, explicit battery preference, `LeasePresentation`,
semantic `ReadinessBlocker` values and native-supplied `ReadinessAdvice`. Unknown data stays
unknown. Core supplies no threshold evaluation, lease parser, free-slot calculation or
permission to dispatch. Native owners evaluate exact requirements, collect complete
runtime inventory, localize blockers and derive advice from authoritative observations.
Contradictory or unverified observations remain data, never authorization. In particular,
empty blockers, reported capacity, process existence or connectivity confer no permission.
The existing artifact, attempt, admission and whole-gate checks remain necessary.

## Ordered receive and reconciliation

A `ReadinessSnapshot` binds the report to one existing `SnapshotEvent`, carrying correlated
jobs/resources with the same source, opaque generation and sequence. Producers increment
sequence on each report/work event and choose a new generation on restart. Deltas include
a complete report and incremental work upserts/removals; full events include the complete
work snapshot. Partial/unreadable events never erase known work or replace an accepted report.

After actual peer authentication, the native boundary must bind `event.source.machine`
to that peer's installation and the allowed source ID. Control-to-Worker context/request
messages require controller approval; Worker-to-Control reports require the native
Worker pin. `ControlFrameCodec.authorize` checks a presented **controller**, and is not a
Worker authentication API. Typed decoding supplies neither identity authentication nor effects.

Use `ReadinessReceiver.receive(_:receivedAtNanoseconds:)` with the receiver's local
monotonic receipt, never a wire timestamp. It delegates generation/sequence/continuity to
`SourceSnapshotReducer`, replacing remote receipt time. The report changes only when its
matching event is accepted. Unknown, partial, unreadable, late, dropped and retired events
retain the last accepted report/work and its original age. `contact(clock:requirements:)`
ages the source at the local clock (stale at 30 seconds, unavailable at 60) and separately
reports matched/mismatched/unknown requirements. Retained ready advice must always be
rendered with source status, age and requirements match; it is not current admission.
Controller-contact age is a separate native connection observation, never inferred from
local receipt age or echoed source clocks.

When `contact.source.snapshotRequired` is true, send the existing `requestSnapshot`
frame for that source and register its request ID with `expectSnapshotResponse(requestID:)`.
The producer replies in a **new** 1.1 frame with a complete report/full event and
`inReplyTo` equal to the request's ID; its own frame requestID remains independent.
The full sequence must cover the reducer's highest observed sequence and pending generation.
Wrong source, unmatched reply ID, nonfull reply and already consumed replies are rejected.
A stale full reply leaves the expected request pending for a later valid full response.
A normal unsolicited full report can also heal continuity under the existing reducer;
it never consumes a registered correlated response. Register a replacement ID on retry.
There is no retry timer, transport or collection loop in Core.

## Permanent demonstration

```sh
./test/run.sh fixture readiness Fixtures/readiness-recovery.json --now-nanoseconds 35000000010
./test/run.sh fixture readiness Fixtures/readiness-recovery.json --now-nanoseconds 65000000010
./test/run.sh test --filter ReadinessTests --enable-code-coverage
```

Each supplied `ControlFrame` is actually encoded then decoded through the bounded codec
before receipt. The timeline demonstrates unknown requirements, exact and mismatched
context, ordered work, gap/late/partial/unreadable preservation, unmatched response,
full recovery and replay rejection. The final clocks demonstrate stale/unavailable
last-known work. An inspection exit 0 means JSON was produced, not a gate or acceptance.
The fixture supplies synthetic exact values and performs no transport, lease or executor effect.

## Native continuation at the exact landed Core commit

Worker candidate `dd7828da20df4bbd03f075729f2e039769602147` remains read-only evidence,
not adopted code. Replace its private report/publication/receiver values with these shared
semantic types. Map local host optional observations and complete capabilities directly;
map authoritative lease observation into `.available`/`.occupied`/`.unknown` without
reimplementing lease policy; translate native blocker causes to the semantic enum and
native localized labels. Keep the existing job/resource correlations in `SnapshotEvent`.
Map its private policy into controller-supplied `ReadinessRequirements` only after actual
requirements are supplied; do not promote its fixture disk threshold into product policy.
Preserve independently measured controller-contact age outside the shared report.

Control must implement the actual authenticated endpoint, trusted requirements publisher,
per-source receiver, request/response routing and source-aware native projection. Worker must
implement authenticated structured publication and full response routing, complete intended-host
runtime discovery and integrate the separately landed authoritative config observation contract.
Both consumers must pin the exact final landed Core SHA and run their actual native gates.
No native repo was edited here and no consumer build, paired host, signing, adapter, real
admission/execution, device, visual first-look, whole-gate or landing-authority acceptance
is supplied by this package repair. Those requirements remain pending in their owning items.
