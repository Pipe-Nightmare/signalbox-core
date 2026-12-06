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
entrypoint runs actual Swift Testing tests plus four executable integration tests and
propagates failures. The latter launch only the built fixture product. No CI is introduced.

The replay clock is explicit, in nanoseconds in the fixture's own monotonic domain.
Replaying the same path, bytes and clock produces identical sorted JSON. No live clock,
PID or random value is added to the transcript. Moving a fixture changes its recorded
source path. It is not a synchronized remote wall clock or a product timing measurement.

Input version 1 contains `observedAtNanoseconds`, `resources` and `jobs`; see the two
committed examples. Resource `jobID` may be absent for an unlinked resource. These are
presentation fixture values; production identities and correlation arrive in S-02.

Output always labels `mode` and provenance `kind` as `fixture`, with the exact standardized
input path. A nonempty resource or job list is `active`; two empty lists are `empty`.
Unreadable/malformed/unsupported input is `unknown` with a concrete `issue` and no invented
observation time or age. A clock preceding the observation retains supplied values but
reports unknown state and omits age. There is no stale threshold yet; S-02 owns age-based
snapshot semantics. Unknown output is a successful inspection with uncertainty, never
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
