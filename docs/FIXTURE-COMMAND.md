# Deterministic fixture inspection

S-01 establishes the shared Swift package, Swift Testing suite and permanent JSON
inspection command. This is a fixture path; it proves no live collection, native gate,
service installation, remote execution, whole-gate verdict, landing or human acceptance.

From an owned worktree, use the executable launcher:

```sh
./test/run.sh test --enable-code-coverage
./test/run.sh fixture Fixtures/active.json --now-nanoseconds 125
./test/run.sh fixture Fixtures/empty.json --now-nanoseconds 125
./test/run.sh fixture Fixtures/missing.json --now-nanoseconds 125
```

The launcher obtains the configured build lease for each Swift command. Fixture stdout
contains only JSON; admission/build diagnostics go to stderr. Build products
stay under `~/BuildDrive/scratch/signalbox-core/<worktree-name>`; set an absolute
`SIGNALBOX_BUILD_PATH` to use another configured arena. It requires the existing
`~/.claude/scripts/build-lease.sh` and Swift 6 or newer plus Python 3 for command checks; it installs neither. The test
entrypoint runs actual Swift Testing tests plus sixteen executable integration tests and
propagates failures. The latter launch only the built fixture product. No CI is introduced.

The replay clock is explicit, in nanoseconds in the fixture's own monotonic domain.
Replaying the same path, bytes and clock produces identical sorted JSON. No live clock,
PID or random value is added to the transcript. Moving a fixture changes its recorded
source path. It is not a synchronized remote wall clock or a product timing measurement.

Input version 1 contains `observedAtNanoseconds`, `resources` and `jobs`; see the two
committed examples. Resource `jobID` may be absent for an unlinked resource. These retain the original presentation-only shape. The snapshots mode below supplies
qualified production correlation values without changing the S-01 JSON format.

Output always labels `mode` and provenance `kind` as `fixture`, with the exact standardized
input path. A nonempty resource or job list is `active`; two empty lists are `empty`.
Unreadable/malformed/unsupported input is `unknown` with a concrete `issue` and no invented
observation time or age. A clock preceding the observation retains supplied values but
reports unknown state and omits age. The original mode retains its original age-only semantics; use snapshots mode for
generation/sequence handling and stale/last-known state. Unknown output is a successful inspection with uncertainty, never
an exit-code-zero verification verdict. Bad command syntax exits 64 on stderr.

The injected public contracts are `MonotonicClock`, `FixtureRoots`, `ProcessIdentity`,
`FixtureReader`, `FixtureTransport` and `ArtifactExecutor`. `FixtureEnvironment.replay`
uses only its clock and reader. The file reader rejects non-file URLs. Transport and
executor have no production implementation here; the executable supplies rejecting
adapters. The executor accepts an opaque already-built artifact/partition selection,
never a shell command. Roots and process identity are supplied values; Core creates
no root, probes no process and reads no lease. Consumer owners supply actual effects.

Safety tests compare source bytes and directory entries, keep absent roots absent, and
assert transport/executor spies receive no calls. They do not prove the future live
collector's safety. Native consumers must name the exact landed Core revision and run
their own canonical gates. All feature acceptance in ROADMAP-LINKS remains pending.

## Identity and snapshot replay (S-02)

```sh
./test/run.sh fixture snapshots Fixtures/identity-two-hosts.json --now-nanoseconds 125
./test/run.sh fixture snapshots Fixtures/snapshot-recovery.json --now-nanoseconds 31000000114
```

`SnapshotFixture` version 1 supplies declared `sources` and ordered `events`. A source is
installation UUID plus its local source ID. Events carry an opaque generation UUID,
sequence, optional source observation time, local monotonic receipt time, kind, values
and explicit removed-job/resource keys. Kinds are `full`, `delta`, `partial`, `unreadable`.
Keys inside the job/resource dictionaries are source-local; resource and process values
carry qualified identities. The checked-in examples document Swift Codable's tagged
`explicit`, `inferred` and `unknown` job-link representation.

`MachineIdentity`, `QualifiedProcessIdentity` and `ResourceIdentity` prevent identical
PIDs and slot labels colliding across hosts, boots, process starts or resource pools.
`WorkItemIdentity` scopes every title to repository and source revision. `RunEnvelope`
version 1 retains controller instance/epoch, run UUID, repository, candidate/branch/commit,
batch members and titles, gate/plan/configuration/stage, partition and attempt generation.
Absent metadata stays nil; `JobCorrelation.unknown` preserves a known label without a
fabricated run. An inferred link stays explicitly tagged. Correlation is never authority.

`SourceSnapshotReducer` accepts a full snapshot before deltas. Only the next sequence in
the same generation applies. Gaps, reordering, duplicates and restarts request a full
snapshot while retaining accepted values. A healing full snapshot must cover the highest
observed sequence and pending generation; retired generations cannot replace new state.
Delta dictionaries merge upserts and apply explicit removals; only a full empty snapshot
or explicit removal means known empty. Partial/unreadable input preserves accepted state
and its receipt age while marking uncertainty and requesting a full snapshot.

Output `mode` is `snapshot-fixture`, with source-labelled provenance, final `sources` and
an intermediate `timeline` entry for each event. Declared sources with no input remain
unknown. Generation/sequence and observed/received time identify the last accepted state.
Freshness uses only local monotonic receipt time: stale at 30 seconds, unavailable at 60,
with configurable reducer thresholds. Unreadable is immediately unavailable; partial
becomes stale/unavailable at those same age boundaries. A local clock before receipt
produces unknown age, never unsigned subtraction. Remote observation time is provenance
and may be greater or less than controller time without changing ordering.

The first example retains two hosts' identical PID 42, slot-1 and S-02 labels under distinct
identities and repositories. Core's delta 3 is dropped ahead of 2: its known state remains
sequence 1 and requests a full snapshot. Control's link remains inferred. The recovery
example adds partial/unreadable Control input and a healing Core full snapshot; replayed
at the supplied later clock, Core is stale and Control unavailable, both with known rows.
The timeline shows current, snapshot-required, late, partial, unreadable and recovered
states. These JSON outputs prove deterministic contract behaviour, not live collection,
a service/transport/native gate or human acceptance.


## Declared operations and trust replay (S-03)

```sh
./test/run.sh fixture protocol Fixtures/protocol-trust.json --now-nanoseconds 125
```

`ProtocolFixture` version 1 supplies ordered `cases`, each with an explicit
`ControllerApproval`, `PresentedController` and base64 `frame` bytes. The example is
synthetic public metadata; it contains no private keys. The output has mode
`protocol-fixture`, fixture provenance and an indexed inspection for each case. It shows
accepted exact capabilities and heartbeat, revoked/pending/unpaired approval, mismatched
pin/controller, unsupported major, malformed JSON and an undeclared shell operation.
Unreadable/malformed/unsupported fixture containers retain an explicit `issue`.

`ControlFrameCodec` encodes one four-byte big-endian unsigned payload length and a UTF-8
JSON `ControlFrame`. The inclusive payload bound is 1–4,259,840 bytes (4 MiB + 64 KiB, B-03: a
`productOffer` carries one whole manifest, at most the native owners' 4 MiB metadata bound). A stream reader must
call `payloadLength(header:)` on its first four bytes **before allocating** a payload.
`decode` accepts one complete frame, rejecting truncated headers, empty/oversized lengths,
short/trailing bytes, malformed values, unknown major and undeclared fields (including
nested operation payloads). Major 1 supports any minor with this unchanged closed schema.
Artifacts use a separate service-owned stream, preserving the control channel's bound.

The closed `ControlOperation` vocabulary is capabilities, heartbeat, requestSnapshot,
executePartition, cancelAttempt, pause and drain. Its typed partition request names an
`AttemptReference` and opaque artifact ID. It contains no shell command, executable path
or build recipe. Decode performs no dispatch. Artifact policy, attempt freshness and
result authority remain separate subsequent contracts; a decodable request proves none.

`WorkerCapabilities` preserves architecture, OS version/build, exact Xcode version/build,
simulator runtime ID/build and model IDs, verifier/protocol versions, available bytes,
configured resource capacities and distinct `WorkKind` values. These are reported inputs,
never a ready state or eligibility inference. Zero capacity remains zero.

`ControllerApproval` is unpaired, pending, approved with exactly one `ControllerPin`, or
revoked. `authorize` refuses every nonapproved state and mismatched machine, controller
instance or canonical public SHA-256 fingerprint. Epoch changes leave the durable pin
valid; run-bearing requests must additionally name the presented full controller identity,
including epoch. Service owners supply authenticated peer/approval inputs and own actual
matching-code approval, mutual TLS, worker identity validation, discovery, secure storage,
revocation persistence and reconnection. Core validates values and performs none of them.

Transcripts expose only case ordinals, accepted operation kinds/capabilities and concrete
rejection enums. Controller IDs, pins, request/run/partition/artifact/source IDs and raw
rejected bytes are omitted. A rejected shell payload is never echoed or executed. Public
capability metadata and the fixture provenance path remain intentionally inspectable.
Replay never sends transport data or invokes the artifact executor; transport-double
round-trip tests exercise the frame separately. No native/TLS/real-host acceptance is
claimed, and F-02 still requires S-08 plus its signed paired-host acceptance.

## Artifact binding and eligibility replay (S-04)

```sh
./test/run.sh fixture artifacts Fixtures/artifact-eligibility.json --now-nanoseconds 125
```

`ArtifactFixture` version 1 supplies ordered cases containing an immutable manifest,
observed inventory, trusted eligibility request and exact S-03 worker capabilities.
Output mode is `artifact-fixture`: each case exposes the computed manifest digest,
partition ID, eligibility and a concrete rejection plus declared relative path where
relevant. The supplied clock is recorded as receipt time; unreadable/malformed/unsupported
fixture containers retain an explicit issue. No transport or executor is invoked.

`ArtifactManifest.digest()` hashes UTF-8 sorted-key JSON with unescaped slashes using
SHA-256. All encoded fields are bound, including the manifest version, exact candidate
tree, plan/configuration, environment, xctestrun and required paths, file hashes/modes,
link targets, bundle paths, include/exclude selection, residual flag and sensitivity flags.
Arrays preserve order. File digests hash actual content bytes; link targets/modes are
separate bound metadata. The checked-in ASCII example is also hashed independently in
Python by the permanent executable test. Its valid manifest digest is
`ee1d0580d507f35abe98988492db4f924c07a1f6b61aadd0537414671abbc189`.
A controller must supply the expected digest and candidate/plan/configuration/selection
from its trusted run state. Deriving the expected digest from an incoming artifact would
remove the binding check. A content hash supplies integrity, not authentication/signing.

`ArtifactEligibilityPolicy.evaluate` validates declared file/directory/link shapes and
required xctestrun, bundles and resources, then compares every observed entry. Missing,
unverified, changed and unexpected inventory entries refuse eligibility. The pure path
policy rejects absolute/traversing/ambiguous paths, escaping link targets, undeclared
link targets, cycles and descendants beneath files or links. Safe relative link chains
are allowed. It resolves no actual filesystem link. Worker still owns rooted extraction,
on-disk link/alias validation, signatures, relocatability, atomic immutable cache admission,
active pinning, disk capacity and cleanup. Supplied inventory is not proof of those effects.

The supplied actual execution environment must exactly match the bound SDK, architecture,
Xcode version/build, runtime build/model, verifier version and protocol major. Reported
worker capabilities must match every corresponding field; SDK is checked through the
separately supplied actual environment because S-03 capabilities have no SDK field.
Simulator runtime/model, allowed work kind and a positive configured simulator capacity
are checked explicitly. This is pure compatibility policy, not admission or availability;
actual leases, OS support checks, free space, power and pressure remain native concerns.

Remote unit execution requires supplied relocation evidence bound to the same manifest.
Remote simulator UI additionally needs its explicit phase-two verification claim.
Path-sensitive and hardware-specific simulator jobs remain local until the corresponding
manifest-bound evidence is supplied. Pointer UI and attached physical-device work always
stay local even with all evidence flags true. Native owners establish evidence truth;
these values cannot manufacture real two-host or signing acceptance.

The fourteen-case example shows valid unit eligibility; tampered manifest; wrong Xcode;
missing entry; changed content digest; wrong runtime and architecture; unsafe path;
escaping link; and separate UI/pointer/device/path-sensitive/hardware restrictions.
F-03 is 1/2 construction slices after S-04: S-08 and real product/environment acceptance
remain pending. Existing fixture modes and the S-03 opaque artifact reference are unchanged.

## Attempt authority replay (S-05)

```sh
./test/run.sh fixture attempts Fixtures/attempt-recovery.json --now-nanoseconds 104000000000
```

`AttemptFixture` version 1 supplies a controller, explicit `AttemptPolicy` and ordered
`AttemptEvent` values. Each event carries local monotonic `atNanoseconds` and a typed
`AttemptAction`; the example documents Swift's tagged-enum JSON representation.
The `AttemptTranscript` contains each event's immutable snapshot/rejection and a final
snapshot at the replay clock. Backwards events are rejected without mutation; a fixture
event after the replay clock reports `clockBeforeObservation`. Unreadable, malformed,
invalid-policy and unknown-version inputs retain explicit uncertainty. Existing fixture
modes and protocol operations are unchanged.

`AttemptAuthority` accepts an injected `MonotonicClock` or timestamped events. Each reducer
uses one local monotonic domain; service owners translate received observations and enforce
worker-local deadlines separately. Defaults are heartbeat every 10s, stale at 30s,
unavailable at 60s and renewable authorization expiry at 90s. Positive configurable policy
values are validated. Expiry precedes the event at its exact deadline; late renewal cannot
revive work. Heartbeats affect freshness independently of authorization renewal.

An attempt names the exact controller installation/instance/epoch, run UUID, partition and
increasing generation. Admission requires a fresh unquarantined worker with no unresolved
owned claim; one machine has at most one such attempt. Duplicate, regressing and active
assignments are rejected. Automatic retry requires infrastructure-inconclusive or
never-started work, never success or genuine test failure. Controller invalidation, epoch
change, disconnect and expiry preserve old records while rejecting their delayed successes.
Controller changes require a higher epoch on the same installation; trust/re-pairing remains
separate. Valid completed unrelated partition markers survive another worker's loss.

Pause/drain reject new admission and preserve active work, renewals and results.
`drainComplete` means no authority-active attempt remains, never cleanup or service shutdown.
Unavailable workers with unresolved claims and lost/unconfirmed cleanup remain quarantined.
A fresh heartbeat alone cannot clear quarantine. Supplied cleanup confirmation names the
exact terminal attempt and full owned process identity (machine, boot, PID and start).
Old epochs can be cleaned without regaining authority. Idle disconnected workers may
explicitly reconcile once fresh and free of unresolved claims. Service owners establish
actual process termination and owned-resource release; Core cannot verify those effects.

`AttemptOutcome.succeeded` is only an authority-eligible completion marker. Receipt validation
belongs to S-06; it provides no whole-gate proof or landing permission. No local ticket,
build deadline, journal, cancellation or lease-release API exists here. Replay makes no
transport/executor calls. Real restart, two-host cleanup and native acceptance remain pending.


## S-06 result completeness replay (version 1)

Run `./test/run.sh fixture results Fixtures/result-completeness.json --now-nanoseconds 10`.
The deterministic transcript assesses complete, failing, missing-residual, late-generation
and partially skipped cases, retaining exact required coverage and diagnostic reasons.
Its verdict values mean 0 passed structured evidence, 1 actual failure, 2 unable to verify.
The inspection command itself exits 0 for a readable transcript, including uncertainty;
it never writes a stamp or authorizes landing.

Studio supplies a trusted `ResultGateRequest`: fixed run/candidate/plan, every required
partition/configuration manifest and independently known digest, exact resolved test/bundle
identities, current attempt authority snapshot and append-only receipts. Residual selection
must be resolved into explicit expected identities even when its manifest uses an empty
selection. An incomplete required list cannot be detected by Core; the existing verifier
owns that plan and the raw result parser. Counts or a worker pass boolean cannot replace it.

Receipt validation binds full attempt identity and assigned machine/boot/PID/start,
manifest digest, candidate, plan, configuration and environment. Only a reported terminal
success/failure marker can contribute. Old generations, expired/invalidated/active
attempts and mismatched environments cannot pass. A current attempt may be one kept from an
earlier epoch of the same controller machine, instance and run ID ([D-05](../DECISIONS.md)):
it counts unless that partition has a newer generation or a later epoch, and an attempt from
another machine, instance or run, or from an epoch after the gate's, is refused. Trusted real failure history for the same
run and required partition survives controller restart and a later passing receipt.

Coverage is exact and nonoverlapping within each configuration. Missing, unexpected and
duplicate partitions/bundles/test identities refuse pass; every required bundle must run
at least one non-skipped test. Partial skips preserve `verify-app.sh`'s existing policy;
all-skipped/zero-test bundles remain unable to verify. The external parser maps expected
failures to passed, skips to skipped, other failures to failed, and reconciles repeated raw
nodes under existing worst-outcome semantics before emitting unique structured identities.
A genuine parsed failure narrows the verdict even beside incomplete coverage.

Result values and fixture decoding do not verify raw xcresult bytes, authenticate a worker,
write final whole-run proof or observe runner remote ancestry. Studio parser integration,
real mixed-gate evidence, both native consumers and product acceptance remain pending.
Replay performs no transport/executor calls; unreadable/malformed/unsupported inputs and
an authority observation later than the supplied clock retain explicit uncertainty.

## S-07 semantic presentation replay (version 1)

Run `./test/run.sh fixture presentation Fixtures/presentation-mixed-hosts.json --now-nanoseconds 125`.
`PresentationFixture` version 1 supplies `PresentationSource` values: each holds a last-accepted
`SourceSnapshot` plus resource semantics, queue observations, device observations and independently
supplied gate evidence. Output `PresentationTranscript` version 1 has `mode: presentation-fixture`,
input provenance, replay receipt time, the semantic projection and two explicit counts.
Unreadable/malformed/unsupported containers and a receipt after the replay clock remain explicit issues.

`PresentationPolicy.project` is the native integration seam. It preserves complete source snapshots,
including last-known values, local receipt age, status and continuity diagnostics. It does not collect,
refresh or age snapshots: the native owner runs `SourceSnapshotReducer.snapshot` at its actual receipt
clock before projecting, retains matching annotations on unreadable/partial reads, and supplies one
current snapshot per source. A retained occupied claim is known last occupancy, never proof of fresh
capacity. Consumers must render its source uncertainty, including on independently supplied evidence.

Jobs resolve only within their source's local job dictionary. Qualified `RunIdentity` deduplicates the
logical gate while all explicit/inferred parent and child envelopes stay visible. Unknown links retain
`job.unlinked` and their known label; no run or slice is invented. Future envelope versions retain their
input with `job.unsupported`, unknown stage and no gate association. Semantic labels preserve the first
structured work reference and additional-item count; complete batch members, titles, revisions and
identities remain in each correlation. Exact stages testing/building/waiting get semantic keys; unfamiliar
stages remain unknown. Native owners render localized strings and accessibility, with no truncation here.

Resource rows deduplicate the full `(machine, poolKind, localResourceID)` while retaining every source,
local key, process owner and resolved job. `ResourceSemantics` distinguishes physical occupancy from a
logical reservation; only known occupied physical rows contribute to `knownOccupiedResourceCount`.
`logicalGateCount` counts each qualified run once. Missing semantics stays unknown. Conflicting physical
states are explicitly conflicting. Numbered and reserved pools stay separate; a reservation is never a
CPU-utilization claim. Unsupported resource types and capacities are never invented.

`QueueObservation` preserves merge/resource kind and explicit owning machine, lane ID, ticket, job,
resource, repository/branch, known age, blocker and opaque runner state. A lane is identified by
`(machine, kind, laneID)`, independent of the observer's host. Rows retain source order; they form no
global FIFO and imply no ETA. `QueueProjection.position` contains only a supplied positive position;
invalid positions remain in the observation with a diagnostic and no displayed position. Native owners
use the projection position. `DeviceObservation` separately preserves attachment, readiness, lease and
blocker: attached or lease-available does not imply ready, and unavailable observation is not idle.

`GateEvidenceObservation` is scoped to the exact run, with separate optional structured test assessment,
full-gate proof reference, `RunnerAncestryObservation` and acceptance reference. `SourcedGateEvidence`
preserves source identity. No evidence field creates another; a runner's displayed state, including
landed, creates no remote ancestry. Runner observations retain candidate, remote commit, actual verified
ancestry result and proof location. Proof references are opaque owner inputs, not authenticated, opened
or issued by Core. Presentation supplies no whole-run proof or landing authority.

The mixed-host example shows one gate, two linked partitions, six distinct resource rows and four known
occupied physical resources. Nested simulator owners count once, the logical reservation counts no
physical occupancy, and identical local simulator IDs on another host remain distinct. It preserves
reserved/numbered/device/UI/arena queue lanes and an unavailable source's values/age. The attached iPad
is lease-available but locked. Supplied tests passed; full gate, ancestry and acceptance are absent.
Fixture inspection proves no native view, live source, signed service or actual device readiness.

## S-08 versioned compatibility replay

`./test/run.sh fixture compatibility Tests/SignalboxCoreTests/Fixtures/ContractV1/corpus.json --now-nanoseconds 0`
replays the shared typed version-1 corpus with per-case clocks and frozen prior-revision
outputs. The `unsupported-major.json` companion rejects without replaying. See
[compatibility rules and exact native handoff](CONTRACT-COMPATIBILITY.md). Transcript
schema and corpus versions are explicit; authored-against Core revision is supplied
provenance, never proof of the executing binary or native acceptance.

## Ordered readiness replay (protocol 1.1)

`./test/run.sh fixture readiness Fixtures/readiness-recovery.json --now-nanoseconds 65000000010`
encodes/decodes bounded typed report frames, preserves last-known work through gaps,
and applies the correlated full response before aging the source to unavailable.
See [the public API, version and native handoff](READINESS-CONTRACT.md). Existing modes
and frozen ContractV1 outputs are unchanged. Fixture values are synthetic, and the
inspection result supplies no transport, admission or product acceptance.
