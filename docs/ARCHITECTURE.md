# Signalbox — native verification control and remote workers

Status: S-01..S-08 shared contracts and versioned compatibility corpus implemented; native/remote
construction and product acceptance remain pending. Product name: **Signalbox**. Requested by Greg,
2026-12-05. This document incorporates his direction to build native macOS applications,
with the Mac Studio controlling the system and installable clients on other Macs.

The Studio needs to show where work is waiting and use other Macs' simulator capacity
without giving up control of what lands. Signalbox adds a native overview and remote
test execution to the existing runners and leases.

## Product contract

- **Control application on the Studio:** one beautiful, quiet window showing all enrolled
  machines, lease pools, physical devices, active work, queues and recent outcomes.
- **Worker application on each additional Mac:** a small menu bar application for pairing,
  availability and diagnostics. The first worker is Greg's 16 GB MacBook Pro.
- **The Studio remains authoritative:** existing merge runners choose branches, rebase,
  batch, choose the required gate and push. Signalbox distributes work inside that gate.
- **Build once on the Studio:** compatible workers receive compiled simulator test
  products and execute assigned partitions using `test-without-building`.
- **The MacBook initially contributes one simulator globally**, shared across all apps
  and queues. It never compiles a partition or owns a repository's merge queue.
- **Fresh within a minute:** normally changes appear within 15 seconds, and every healthy
  source must appear within 60 seconds. Loss of observation is visible within that bound.
- **Closing a window does not stop work.** Persistent services have an explicit lifecycle
  separate from the two applications' windows.

Scope is a native Mac control/worker product and its shared-verifier integration. There
is no hosted website, cloud scheduler, GitLab Runner replacement, remote macOS pointer
automation, or change to existing landing/acceptance policy. A mobile viewer is outside
this version; the Studio's physical iPad remains a test destination.

## Existing systems and boundaries

These are source observations, not measured performance claims. Recheck them when building.

| Existing source | Reuse and constraint |
|---|---|
| `scripts/verify-app.sh`, `shard_plan`, `shard_part`, `shard_combine` | Builds products once, partitions unit tests, reads per-part results and issues one full-run verdict. Extend this boundary; a remote scoped run cannot issue its own landing proof. |
| `scripts/build-lease.sh` | Machine-local admission, numbered slots and reserved landing/UI/interactive/render capacity. Landing entitlement checks a local runner ancestor, not a portable PID. |
| `scripts/build-lease-status.sh` | Existing read-only diagnostic. Add/reuse a structured observation seam without scraping presentation text or changing its existing CLI. |
| `scripts/simulator-lease.py` | Simulator and physical-device claims/tickets. Existing `status()` uses a lock context; physical-device status prunes entries. Neither is assumed to be a pure observer. |
| `scripts/ui-test-gate.sh`, arena locking | Preserve local resource ordering, exclusivity and ownership checks. Show these waits distinctly. |
| `scripts/queue-log.sh` | Existing twelve-column event log. Preserve old readers and missing-value semantics. New correlation metadata is versioned separately rather than silently changing columns. |
| `scripts/scoreboard.py` and its fixtures | Existing historical delivery aggregation and queue-format adapters. Reuse proven parsing; do not rerun historical Git/log aggregation on each live refresh. |
| LVLA/Exodrive/Moon Cola queue JSONL, Matter's queue, YIELD queue records | Separate adapters and capabilities. LVLA's gate enters through `Tools/verify-queue.sh`; YIELD has its own verifier. Support is explicit per adapter, never inferred from a similar script name. Since 2026-12-11 their queue records are no longer observed ([D-04](../DECISIONS.md)); their gates still matter to remote execution until each queue moves to Lockkeeper. |
| Lockkeeper `queue-observation-v2.json` (`lockkeeper-observation/v2`) | The only merge-queue source ([D-04](../DECISIONS.md)). Lockkeeper is the one merge-queue runner every queue is moving to; each runner writes this file under its repository's git common directory every cycle and while a gate runs. Read the file; never call Lockkeeper or read its code. Its fixtures may be copied into these public repositories (example names only). |

Resolve each clone's common Git directory before finding state; `.git` can be a worktree
pointer file. Merge queues are observed only through Lockkeeper's status file
([D-04](../DECISIONS.md)): a queue still on its old runner is not shown until it moves, and the
old runners' journals, Matter's `matter-delivery/events.jsonl` and YIELD's queue log are no
longer read for queues. Which runner files Control reads is its caller's configuration, never
assumed or discovered. Initially opt only one proven shared-verifier queue into remote execution. Local refs without a fresh runner observation are labelled with
their age, not presented as a freshly fetched remote queue. Observation initiates no fetch.

Current Studio configuration is machine-local and must be discovered, not copied into
the UI or changed by this project. All existing slots, ticket positions and active work
are preserved. The rough 10 GB simulator budget discussed in this conversation is a
planning concern, not a constant memory charge or a substitute for live memory pressure.

## Native architecture

```mermaid
flowchart TD
    UI[Studio: Control application] <-->|local XPC| C[Studio: Control service]
    Q[Existing merge runners] --> V[Shared verifier: one gate]
    V <-->|local job protocol| C
    C --> O[Read-only lease and queue observers]
    V --> B[Build test products on Studio]
    B --> L[Local simulator partitions]
    B --> C
    C <-->|authenticated connection and artifacts| W[MacBook: Worker service]
    W <-->|local XPC| M[Worker menu bar application]
    W --> S[One locally leased simulator]
    L --> R[Studio: validate complete results]
    W --> R
    R --> V
    V --> Q
```

### Repositories and implementation ownership

The public GitHub repositories are registered as internal tool repositories. Each
owns its local roadmap and slice IDs; no source, services or package implementation exists
from onboarding alone. The core repository owns this canonical product architecture.

| Owner | Actual repository and primary checkout | Planned implementation ownership |
|---|---|---|
| Core | [signalbox-core](https://github.com/Pipe-Nightmare/signalbox-core), `~/Projects/Signalbox/signalbox-core` | Root `Package.swift`, `Sources/SignalboxCore/`, package tests and fixture transcript executable. Versioned models/protocol, trust and identities, artifact manifests, pure state and presentation models. No UI, service or lease implementation. |
| Control | [signalbox-control](https://github.com/Pipe-Nightmare/signalbox-control), `~/Projects/Signalbox/signalbox-control` | `SignalboxControl.xcodeproj`, `Apps/Control/`, `Services/ControlService/`, native UI/service tests and launcher. Studio observation, coordination, journal, pairing and aggregate-verifier integration. |
| Worker | [signalbox-worker](https://github.com/Pipe-Nightmare/signalbox-worker), `~/Projects/Signalbox/signalbox-worker` | `SignalboxWorker.xcodeproj`, `Apps/Worker/`, `Services/WorkerService/`, native UI/service tests and launcher. Menu app, installation, worker admission, artifact cache and executor. |
| Shared verifier | `claude-config` (`~/.claude`) | Proposed `scripts/verification-fleet.py`, `scripts/verification_fleet/` observation/integration adapters and changes to existing lease/verifier scripts. |

The ownership table began as planned paths. Core S-01/S-02 now supply the package,
identity/snapshot contracts, tests and permanent [fixture command](FIXTURE-COMMAND.md); native paths remain planned. Both native repositories consume a committed compatible core revision; record the
actual dependency mechanism and exact revision when their skeletons are implemented. The
core's contract fixtures can land before consumers; actual consumer and whole-system
acceptance remain separate evidence, never cyclic construction prerequisites.

Prefer one narrow local JSON protocol between Swift services and the existing
shell/Python adapters over rewriting mature lease policy in Swift. Queue-specific
changes belong to their existing owning repositories and require separate landing proof.
A fixture transcript is the core package's observable skeleton; the first native product
skeleton remains the Control application's read-only Studio window below.

**Provenance and precedence.** This document preserves the full native product and remote
gate requirements from the original 2026-12-05 `Buildroom` design in claude-config,
`docs/verification-fleet/SPEC.md`, and its v1.10.0 umbrella cut S-68..S-83. Their proposed
single `~/Projects/Tools/buildroom` repository is superseded by the actual three owners
above. Local component plans supersede that umbrella construction allocation; do not run
both as duplicate implementation queues. The original planning documents and unfinished
earlier milestones remain historical records, unchanged by onboarding. See
[INTEGRATION.md](INTEGRATION.md) for the cross-repository map and acceptance order.

### Processes and installation

Use SwiftUI with native tables/lists and an inspector, plus AppKit where needed. Deliver
two signed application bundles from their respective repositories: **Signalbox Control.app**
and **Signalbox Worker.app**. Bundle identifiers and signing configuration follow the
existing developer setup at implementation; never embed credentials in the specification.

Each app bundles a per-user background service managed with `SMAppService` as a
LaunchAgent. The service does not require an open window, an active agent conversation,
or a root daemon. Local app/service communication uses XPC with same-team/client identity
checks. Signing, login-item registration and user-visible permission status are part of
installation, not assumed from a successful compile.

This is a directly installed internal tool. Its helpers need the existing user's access
to repositories, lease state and Xcode, so do not promise Mac App Store sandbox isolation
or add root elevation. Use signed bundles and the hardened runtime with only required
entitlements; document their access. Signing local installation artifacts is distinct
from an external notarization/release upload, which this planning task does not authorize.

Services start in their registered user session. Closing or quitting the UI leaves the
service running, and the quit menu says so. An explicit **Stop service after current
work** action drains admission. Logging out/rebooting is different from closing a window;
there is no promise of unattended execution before login, and no automatic weakening of
FileVault, password or screen-lock settings. Reopening the app reconnects to the service.

Physical-device and simulator execution retain their existing signing/session requirements.
App installation reports missing Xcode, runtime, permissions, service registration or
unsupported architecture as concrete setup states. It never reports a ready worker solely
because its process is alive. Builds/evidence use the configured BuildDrive roots; resolve
the volume and follow the internal-build-storage contract without repointing existing links.

## Walking skeleton

The first deliverable is an installable Studio-only native window backed by a genuinely
read-only live observer. It shows the Studio, discovered lease capacities and at least
one real active or waiting job; an idle machine displays an explicit empty state.
The working window, observer error state and fixture replay establish the full visible
path before remote dispatch is enabled. Application-target setup is planned in the Control repository
skeleton, with no migration of existing runners or live lease configuration.

Collectors do not acquire, reap, prune, create lease lock files or invoke an acquisition
path. They tolerate a partially written owner file and identify a source as temporarily
unreadable. Add pure snapshots to lease modules instead of calling mutating status
methods. Observation fixtures fingerprint source files before and after, including
missing directories, stale owners and PID reuse. Only the existing resource owner may
clean up its lease state.

## Identity and queues

### Stable correlation

Introduce a versioned run envelope at the verifier/queue boundary, propagated through
its child stages and sidecars. Required keys are controller instance/epoch, `run_id`,
repository key, branch and submitted commit, candidate commit/tree, batch members,
gate/plan/configuration, stage, partition ID and attempt generation. Each batch member
has zero or more work-item references: kind, ID and human-readable title.

Machine identity is an installation UUID; a boot/session generation plus process start
time qualifies every PID. Resource identity is `(machine_id, pool_kind, local_resource_id)`.
Identical PIDs, simulator names and slice IDs on different machines must not collide.

Prefer explicit metadata emitted by the queue and verifier. A legacy record may use
an unambiguous branch/commit/tracker lookup, marked **inferred** in details. Unknown
metadata displays **Unlinked job** with its known label; do not fabricate a slice. Cache
title lookups by repository and source revision. A batch shows all included slices/bugs,
with one readable title and `+2 items` expanding the remainder. A slot running tests is
labelled **Testing**, not **Building**.

### Two different queues

**Merge queues** show submitted work waiting to land: repository, work-item titles,
branch, submission age, effective plan, runner state, current batch and returns. Preserve
each runner's states, including batching/settling, conflicting, rejected, blocked,
needs intervention, gating, push failed, landed and unknown. A test pass is not a
landing; landed requires the runner's verified remote-ancestry result.

Since 2026-12-11 Control draws merge queues as their Lockkeeper runners, the machine view:
each runner's state, its batch and tier, the gate's stage and elapsed time, the lease slot the
gate holds (labelled `lockkeeper <repo-key> <batch-id>`), the members waiting and held, the
last red with its failing test ids, and the prose lane. An item's journey to master is drawn
by Croisquessein, a separate application, not by Signalbox ([D-04](../DECISIONS.md)).

**Resource queues** show requests waiting for a machine resource: resource kind,
request/ticket identity, age, job, actual admission lane and known blocker. The UI must
not flatten priority, reserved and exclusive queues into a fictional global FIFO or
promise an ETA from ticket order. Show `Waiting for simulator · 4m` or
`Waiting for iPad · held by …`; show a ticket position only when the source defines it.

### Resource accounting

Show numbered build slots, reserved landing slots, interactive capacity, macOS UI and
iOS simulator UI gates, render/exclusive admission, simulator places, physical devices
and arena waits. Display only resource types supported on that machine. Reserved slots
are labelled separately; they are not quietly included in the numbered cap.

A parent gate may own several child partitions and resource claims. The main work count
counts the gate once; resource occupancy counts each actual claim. Selecting any claim
opens the parent gate and its whole execution graph. A logical gate reservation must not
look like a CPU core continuously busy compiling. Do not multiply simulator or device
usage when two nested owner records refer to the same physical resource.

## Physical devices

Physical iPads/iPhones appear under the Mac to which they are attached, never as remote
Macs or as interchangeable simulator slots. Initially support the configured Studio iPad.
Show friendly name, model/OS where available, lease holder and waiting jobs, connection,
trust/lock readiness when observable, latest test result and evidence source.

Use the existing device lease: one run per device. A held lease and connected hardware
are separate facts; a disconnected held device is not shown as ready. Device discovery
is low-frequency read-only observation and must not install/launch anything or trigger
provisioning. Unknown readiness says **Readiness unknown**, not **Locked** by inference.
Device verification remains separate evidence and does not mint a simulator landing
stamp or replace a simulator-specific gate. Hardware/reference-image requirements are
explicit execution eligibility constraints, not scheduler guesses.

## Worker enrolment

The Control app offers **Add Mac**; the Worker app offers **Connect to Studio**. Bonjour
discovery finds a potential controller, and a manual local-network address remains
available. Discovery alone confers no trust. A short-lived pairing flow presents matching
verification information on both Macs, pins their cryptographic identities, and records
an explicit approval. One worker belongs to one controller at a time. A controller
identity change needs re-pairing, not a silent new connection.

Use Network.framework with mutually authenticated TLS for a versioned framed protocol.
The worker initiates/re-establishes the connection to the Studio; no worker listening
port, Git credentials, shared home directory or exposed shell is needed. Stream bounded
artifact chunks separately from control traffic so a large transfer cannot suppress
heartbeats. Pairing keys live in each user's secure storage, not logs, URLs or the repo.
Control messages name supported operations, never arbitrary shell commands. Reject
unpaired peers, unsupported protocol majors, malformed messages and unexpected paths.

Capabilities include CPU architecture, OS, exact Xcode build, simulator runtimes/model
types, verifier/protocol versions, available storage, configured capacities and allowed
work types. One logical worker supervisor per machine/user owns a global admission pool,
so two controller jobs cannot each believe they have the laptop's sole simulator.
Initially enrol one execution user per physical Mac; multiple user sessions are not
independent capacity. The cap also accounts for existing unmanaged simulators using the
machine's authoritative lease observation rather than starting a second simulator beside
an unrecognised first one.

The initial laptop profile is one simulator, no remote compilation, unit tests first,
and work only on external power by default. Pairing does not change Studio slot limits.
Battery use is an explicit worker preference. **Pause new work** drains existing work;
an explicit stop of current work is a separate action, preserving the inconclusive
attempt and its logs. A paused worker remains observable. Pressure/disk thresholds
block new dispatch, not forcibly evict a running test. Sleep, logout and loss of power
are represented as availability events; no wake-on-network promise is required.

## Artifact contract

One authoritative Studio build produces immutable simulator test products plus the
`.xctestrun` description, dependent frameworks/resources and any required test fixtures.
The manifest binds their content hashes to the exact candidate tree, plan, configuration,
SDK/architecture, Xcode build and partition selection. UI products may have their own
build/signing preparation, as the current verifier requires; "build once" means workers
never rebuild and a prepared product is shared, not removal of existing signing stages.

Transfer a complete, relocatable package, not the entire DerivedData directory or source
checkout. Audit absolute paths and local-file dependencies; rewrite only declared manifest
paths and preserve required symlinks/executable modes/signatures. Do not copy provisioned
accounts, repository tokens, signing private keys, unrelated logs or package caches.

The worker verifies compatibility and checksums before atomically admitting a package
into its content-addressed cache. Reject traversal/symlink escape, incomplete packages,
unsupported architectures and unavailable runtimes before running a test. Match the exact
Xcode build initially; broader compatibility needs separate evidence. If a fixture needs
source files, declare and package those files or keep that suite local. A path-sensitive
or hardware-specific suite remains local until its eligibility is demonstrated.

Cache contents are immutable and active packages are pinned. Cleanup is bounded to this
product's owned cache, with an explicit size/age policy and active-reference checks.
Never clean global DerivedData, simulator devices or another app's evidence. Transfer
and result collection get their own visible stages and resource limits; neither consumes
a numbered compilation slot or a Studio simulator place.

## Partition execution

The Studio creates one whole-plan partition manifest using the verifier's existing
completeness rules. Keep the residual partition that runs everything not explicitly
assigned elsewhere, so newly added tests cannot disappear through enumeration errors.
The partition selection and its expected bundles are identical whether executed locally
or remotely. A partition can be assigned only once to a current attempt generation.

The worker validates a job, acquires its local simulator lease, prepares one compatible
owned simulator, and runs `test-without-building` with the approved test selection. It
uses the same result extraction, zero-test, skipped-bundle and teardown checks as local
execution. Local lease policy remains authoritative; the controller cannot override it.
Do not export a Studio PID as `BUILD_LEASE_FRONT_PID` on another Mac. A remote test
partition does not need a compilation slot or a forged local landing entitlement.

The first remote path runs unit partitions only. A later slice admits simulator UI
partitions through that worker's local UI gate, with unchanged UI signing/preparation,
fixtures and result checks. macOS tests that drive the real pointer stay local in this
version. Physical-device partitions stay with their attached Studio device.

Use the existing duration weights with separate per-machine speed observations. Prefer
bounded suite groups so a slower worker can take a smaller partition and then request
another. Never split a suite in a way that changes its shared setup/isolation semantics.
Local execution proceeds while a worker connects/transfers; an offline worker cannot
hold a Studio simulator place. A worker that is available but busy has a real ticket,
not repeated submissions or a bypass of an existing admission order.

## Result authority

Only the Studio verifier aggregates the gate and writes its final pass stamp. The worker
returns structured results, raw `.xcresult` bundles, bounded logs, expected/actual bundle
counts, test/skip/failure identities, execution environment, manifest hash and attempt ID.
Validate the raw results using the same local rules rather than trusting a client's
single `passed` boolean. Failure to collect/parse evidence is inconclusive.

Acceptance requires complete nonoverlapping required partitions and configurations,
expected bundles/tests executed under existing skip policy, valid current attempt
generation, compatible environment, matching artifact hashes and unchanged candidate tree.
No scoped partition issues a full-run proof. Missing, zero-test, all-skipped, unexpected
or duplicate test coverage is rejected or explicitly reconciled under existing semantics;
counts alone cannot establish the expected tests ran.

Normal verdicts retain the existing contract: 0 all requested stages passed, 1 an actual
verification failure, 2 unable to verify. The app distinguishes **Tests passed**,
**Gate passed**, **Landed** and **Accepted**. The merge runner remains responsible for
prose-only handling, required Smoke/Full selection, special gate checks, master moving,
replay rules, final pre-push validation and verified remote landing. Remote capacity
does not weaken any of them. YIELD and other custom gates opt in only after their own
adapter tests prove equivalent whole-gate evidence; merely observing them needs no opt-in.

## Failure and recovery

Control observations and job authority are separate. Heartbeats arrive every 10 seconds;
the UI marks a source stale after 30 seconds without a successful observation and
unavailable after 60. A job's renewable execution authorization expires after 90 seconds
without controller renewal, configurable and independent of a normal lease wait.

On expiry the worker stops only its owned attempt/process group, preserves evidence and
releases only its owned claims after confirming its test process stopped. Sleeping or
disconnected workers cannot extend authority using their wall clock; use local monotonic
deadlines. The controller can invalidate a generation immediately and reassign it;
results from an old generation can never satisfy the gate. An unreachable worker is
quarantined for new jobs until it reconnects and reconciles/stops its old attempt. When
cleanup cannot be confirmed, its slot remains unavailable rather than falsely free.

A genuine failed test is not automatically rerun until green by remote recovery. Preserve
and apply the existing failure policy. Only infrastructure-inconclusive or never-started
partitions are rescheduled automatically, with attempt history visible. Completed valid
partitions need not rerun when an unrelated worker disappears. Exhausted safe recovery
leaves the gate unable to verify; it never lands a partial pass. Existing local admission
waits retain their tickets; worker availability bounds do not create new build deadlines.

The control service journals jobs and attempt generations durably before dispatch.
After restart it reconciles existing run owners, current candidate, worker state and
artifacts before resuming; controller epochs reject delayed responses from a prior
instance. A result the same controller already reported for the same run before the
restart is kept: it still counts toward that run's gate unless a newer attempt of its
partition exists, and the partition is not rerun ([D-05](../DECISIONS.md)). If the
application service disappears, existing runners and local leases
continue. Opt-in remote gates either recover valid results or become inconclusive through
the integration wrapper; the app crashing must not manufacture a pass or stop other queues.

## Live dashboard

### Observation and freshness

The Control service owns an incremental current-state model and bounded event journal,
with explicit per-source status. Local collectors observe at most every 5 seconds where
cheap; expensive device/repository queries run no more than every 15 seconds and share
cached results. Workers heartbeat every 10 seconds and push significant state changes.
Only changed models are sent over XPC to the app, with a 15-second snapshot reconciliation.
Healthy changes must render within 60 seconds, normally within 15. Background timers
are lightweight telemetry, not scheduled builds, benchmarks, audits or Git fetches.

Every snapshot carries source generation/sequence, observed time and controller receipt
time. Ordering and staleness use receipt/monotonic time, not synchronized machine clocks.
Lost/dropped/out-of-order events trigger a full snapshot. Incremental log readers handle
rotation, truncation, partial trailing records and restart without duplicating jobs.
Unavailable source data does not freeze the rest of the dashboard. Display last-known
state with its age; never replace it with zero, idle, empty queue or a green health badge.

The window remains responsive with large queues: virtualized rows, bounded retained
history, paginated details and no unbounded log streaming on the UI thread. Observer
failure is separate from runner failure. Parent gates and child partition rows are
linked without double counting throughput or queued work.

### Default window

The first screen answers: **What is running? Where is it running? What is waiting?
Is anything preventing progress?** Its stable layout is:

1. A native toolbar: **Signalbox**, live/stale status and last-success age, search and
   the standard inspector toggle. Three destinations: Overview, Queues, Activity.
2. **Overview:** a broad machine list with one quiet card per Mac; physical devices sit
   beneath their host. A narrow **Waiting** column groups merge queues and resource waits.
3. **Machine card:** name/role, connection and eligibility, memory pressure and configured
   capacity, then aligned resource rows. Expand for reserved pools and individual leases.
   Never show fake empty slot tiles for unavailable resources.
4. **Selected-job inspector:** title, every batch work item, stage, branch/candidate,
   machine/partition/attempt graph, observed progress, blocker, source freshness and
   links to log/result evidence. Technical identities are disclosed here, not in every row.

Conceptual hierarchy (illustrative values, not captured live state):

```text
Signalbox                                      Live · updated 4s ago     Search
Overview   Queues   Activity

Mac Studio                         Controller       Waiting
Memory pressure: normal                             LVLA · merge queue · 3 items
Build 01     Moon Cola · S-103 · …       Building     S-458 · …              12m
Gate LVLA    S-456 + 2 items             Testing      S-459 · …               9m
Simulator 03 LVLA · partition 2          Testing      Resource waits
Simulator 04 Available                               iPad · held by …        3m
Studio iPad  RideGlass · S-…             Testing

MacBook Pro                        Worker · Online
Simulator 01 LVLA · partition 1          Testing
Accepting work · External power
```

Rows show the repository, linked work ID/title, stage, duration and blocker when any.
Use real test counts/finished partitions for determinate progress. Otherwise use a
subtle indeterminate indicator; elapsed time is not percent complete. A detail may
show the current suite only if genuinely observed. Never invent a currently running
individual test from a buffered log. Per-machine memory shows pressure, compressed/swap
usage where observed and total physical memory; available/free bytes alone are not health.

The Queues destination has separate sections for merge and resource queues, repository
and machine filters, returned work and exact wait reasons. No drag reordering, cancellation,
requeue, slot resizing or landing actions in this version. Those remain in the existing
tools. Pause/drain and service/pairing management are narrowly scoped worker controls.
Activity shows recent lifecycle/outcome events with attempt relationships and provenance,
not a terminal wall. Selecting a failed/inconclusive attempt reveals the useful error
before raw logs. Reveal in Finder/open Xcode resolves approved evidence paths and never
treats a branch name or log string as a shell command.

## Interface and review

### Visual direction

Native, minimal, calm and precise. Use the system font, SF Symbols and macOS controls;
no browser shell, terminal styling, network graph wallpaper, speedometer gauges or
decorative gradients. The hierarchy is machines → resources → work. A work title and
its current stage should be readable before any metric.

- Warm near-white content in light mode, neutral charcoal in dark mode, adaptive system
  materials only in toolbar/sidebar. Semantic colors adapt to increased contrast.
- Generous outer margins (24 pt), compact aligned resource rows (44–52 pt), restrained
  rounded machine containers (12 pt), hairline separators, minimal shadow.
- Machine names 18–20 pt semibold; job titles 13–14 pt; secondary labels 11–12 pt.
  Monospaced digits only for elapsed time and counts; no blanket monospace body text.
- One quiet green/teal accent for healthy activity, amber for waiting that needs
  attention, red for a verified failure, gray for idle, stale or unknown with distinct
  text/symbols. Ordinary waiting is neutral, not an alarm.
- Stable machine/slot order. Update values in place without rearranging under the
  pointer, stealing selection or resetting scroll. Respect Reduce Motion.
- Overview works at 1100×760; at narrower widths Waiting becomes a separate section.
  An optional inspector reduces available width gracefully. No horizontal scrolling
  for basic job/queue information. Long titles truncate with accessible full text.

Keyboard navigation, VoiceOver, system text sizing, reduced motion, light/dark and
increased contrast are required. Status is never conveyed only by color. All app strings,
accessibility labels and plural forms use string catalogs with en/es/de/fr/ja coverage
under the portfolio rules; source slice titles retain their original text.

### Worker interface

Menu bar icon reflects available/busy/paused/unavailable without animation noise. The
popover shows its controller, active work title, transfer/testing/result stage, latest
contact, one-slot occupancy, power/setup state and **Pause new work / Resume**. A small
settings window provides pairing, eligibility, storage/evidence locations, service status
and diagnostics. Starting a second UI instance reconnects to the same supervisor.

### Review gate

Build a fixture-backed native preview set for idle, mixed load, long titles, all pools
full, a disconnected worker, unavailable observer, blocked physical device and a failed
partition. Capture at the stated window sizes and in both appearances, inspect and refine,
then present one consolidated evidence set for Greg's first-look approval. Fixture
screens must be labelled; they are not evidence of remote execution. Tests and agent
inspection do not substitute for that approval. Review is owed before calling the visual
design accepted, not before doing the implementation/capture work.

## Rollout and acceptance

Observation ships independently of remote execution. Remote execution is opt-in per
repository/worker/work type, defaults off, and an unsupported custom verifier stays
local. The initial implementation proves one real remote unit partition, then a complete
gate with local and remote partitions; remote simulator UI follows its own proof.

The implementation must produce this evidence before the system is called ready:

| Acceptance | Required evidence |
|---|---|
| Truthful live overview | Real Studio jobs/queues correlate to source records; all supported pools and the iPad appear; changes and stale/unavailable transitions satisfy the 60-second bound. |
| Observation safety | Fixture source fingerprints unchanged; no lease, simulator boot, cleanup, fetch, build or test occurs from opening/refreshing the dashboard. |
| One laptop slot | Simultaneous requests from two gates never run two laptop simulators; the second request has an observable admission wait. |
| Same built product | Exact manifest/content hash and Xcode/runtime compatibility recorded on both hosts; no remote compile or package resolution. |
| Whole gate | Actual local+remote partition results satisfy unchanged coverage and candidate checks; only Studio writes proof; queue verifies its normal final remote landing. |
| Failure safety | Disconnect, sleep, worker/service restart, controller restart, duplicate/late results, corrupted artifacts and zero-test cases produce the specified fencing/recovery verdicts. |
| Honest test failures | A deliberately failing assigned test fails the gate and remains visible; a subsequent pass cannot silently erase it through infrastructure recovery. |
| Native lifecycle | Installing/pairing, closing both windows, reopening, pause/drain, logout/restart and revoked background-service permission have explicit observed results. |
| Visual acceptance | Captured native evidence, accessibility/localization checks and Greg's explicit first-look approval recorded separately from implementation. |

Fixture suites use injected clock, filesystem roots, runner records, process identities,
transport and artifact executor. Do not use real Xcode jobs to test observation or admission
logic. Native app verification uses the canonical app gate in its owned worktree; any
standalone Swift build/test is leased. Preserve the existing script regression suites
and custom queue checks whenever their contracts change.

A single representative rollout experiment compares the same revision/plan locally and
with the MacBook assisting. Record full gate elapsed time including transfer/collection,
Studio and laptop memory pressure/swap, occupied simulators, artifacts transferred and
all verdict/coverage differences. This is a separate `spike` under the existing quiet-lease
rules on each participating host, quoting occupancy with every timing; ordinary slice
checks do not acquire new benchmark obligations. The dashboard observes rather than
schedules this experiment. No speedup or 16 GB feasibility claim precedes the evidence.

If the laptop becomes the slowest partition or swaps heavily, reduce its assigned work
or leave remote execution disabled while retaining the useful dashboard. Drain/disable
stops new remote assignments; existing valid attempts finish or are explicitly cancelled
and fenced. All affected repositories' shared prerequisites and adapter changes must
land and be verified before enabling them for another queue. No automatic fallback
starts a second merge runner on the laptop.

## Build references

- [Apple: separate build and test machines](https://developer.apple.com/videos/play/wwdc2019/413/),
  especially the `build-for-testing` / `test-without-building` discussion.
- [Apple: SMAppService](https://developer.apple.com/documentation/servicemanagement/smappservice)
  and [ongoing background processes](https://developer.apple.com/documentation/appkit/managing-ongoing-background-processes-in-your-mac).
- [Apple: Network framework](https://developer.apple.com/documentation/network)
  and [local-network TLS identities](https://developer.apple.com/documentation/network/creating-an-identity-for-local-network-tls).

The implementation plans are the components' v1.0.0 milestones:
[Core slices](../SLICES.md), [Core feature coverage](../ROADMAP-LINKS.md),
[Control slices](https://github.com/Pipe-Nightmare/signalbox-control/blob/master/SLICES.md)
and [Worker slices](https://github.com/Pipe-Nightmare/signalbox-worker/blob/master/SLICES.md).
The historical claude-config v1.10.0 S-68..S-83 mapping is in [INTEGRATION.md](INTEGRATION.md).
Construction beyond Core contracts, installation, real remote tests, visual approval and
acceptance remain pending. A future release or external upload needs its own authorization.
