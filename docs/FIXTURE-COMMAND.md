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
entrypoint runs actual Swift Testing tests plus seven executable integration tests and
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
