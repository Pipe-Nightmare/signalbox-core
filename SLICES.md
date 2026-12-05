# Signalbox Core — Slices

These eight planned slices build v1.0.0 shared verification contracts. The stream ends in
an observable, fixture-backed Swift package and committed compatibility corpus, not a
native application or enabled remote fleet. [SPEC.md](SPEC.md) wins. All paths are planned;
no source, test target, framework convention or injection seam exists before S-01.
Real consumer and product acceptance remain pending in [ROADMAP-LINKS.md](ROADMAP-LINKS.md).
There is no cost report/whole-scene benchmark and no per-slice timing obligation.

---

## About this file

`/cut-slices` writes it, one milestone at a time. `/do-slice` builds one row; `/work-slices`
builds the current version's rows in order. It has no frontmatter or direct dashboard
lane. Roadmap reconciliation reads its completion records to derive parent-feature
progress; every slice still carries what the next agent cannot work out alone.

### A slice

A slice is a unit of **construction**, not of product. One roadmap feature usually becomes
several. Each slice:

- **goes through every layer the repo has** and ends in something a person can watch
  happen — never "the model, then later the view";
- **fits one session** — read the brief, write the code and its tests, verify, land. A
  slice that needs two was cut wrong; split the row;
- **leaves the app building and running** when it lands. No screen half-wired, no model
  without its store.

### The table

| Column | Holds | Rule |
|---|---|---|
| `ID` | `S-NN` | Allocated in sequence, **never reused, never renumbered**. A struck ID is done; that is the only completion marker. |
| `Slice` | A short name | `Dynamic lighting, slice 3` is a slice; `Dynamic lighting` is a feature. |
| `Done when` | What a person sees happen, or a value that comes out | **Observable.** "Lighting improved" is not a `Done when`. |
| `Depends on` | Slice IDs, open decisions (`D-NN`), and data that must exist first | A slice whose decision is open, or whose data no earlier slice creates, is not ready. `—` when none. |
| `Landed` | `YYYY-MM-DD` | Empty until struck. |

### The brief

**Every slice has one.** It is keyed by ID so it is greppable, it sits in the order of the
table, and it carries these fields in this order. 15–35 lines: **links and traps, not
copied prose** — the agent can open the spec; it cannot open the decision you made while
cutting.

| Field | Holds |
|---|---|
| **Feature** | The roadmap row this serves, as written there, and its stable `F-NN` ID in `ROADMAP-LINKS.md`. Several parent features may be named. |
| **Owns** | Files created or changed. The collision map is built from this. |
| **Context** | What the builder cannot derive: the spec section (linked), decisions already ruled, landed code to reuse rather than rebuild, the trap that has bitten here before. |
| **Tests** | One line per behaviour the slice introduces, each a test that would **fail without this slice**; the edges the design implies; the suite and test file it belongs in; any seam that does not exist yet. User-facing strings name the five locales. |
| **Demonstrate** | How a person sees the `Done when` in the shipping app — the launcher, the clicks, what appears. |
| **Out of scope** | What the next slice does instead, so this one does not sprawl into it. |

A missing test seam is **its own slice, ordered first** — never "tests to follow". A
behaviour that genuinely cannot be tested here is named under **Tests** with the reason,
not left out.

**When a slice lands** its row is struck and stays in the table, and its brief moves,
heading struck, to `docs/slices/<version>.md` — `~/.claude/scripts/archive-slices.py`,
which `/work-slices` runs at the end of every run. This file holds the table and the open
briefs; `git grep -n 'S-NN' -- SLICES.md docs/slices/` finds a brief in either.

---

## v1.0.0 — Shared verification contracts

Read [LANES.md](LANES.md) before claiming a slice. The Lane column assigns path ownership;
`Depends on` still determines readiness. Core's current dependency chain is serial, so
only one core slice may be active; lane names do not create parallel eligibility.

| ID | Slice | Done when | Depends on | Landed | Lane |
|---|---|---|---|---|---|
| S-01 | One fixture produces a truthful transcript | A deterministic fixture command emits one Studio job or an explicit empty/unreadable state | — |  | CORE-FOUNDATION |
| S-02 | A source identifies its exact job | Reused PIDs and slice IDs remain distinct across machines while stale snapshots retain their last values | S-01 |  | CORE-FOUNDATION |
| S-03 | Only declared operations decode | The fixture transcript accepts a paired supported message and explains each rejected peer/version/frame | S-02 |  | CORE-PROTOCOL |
| S-04 | An artifact names one eligible product | A manifest fixture yields eligible or a concrete path/hash/environment rejection for its selected partition | S-03 |  | CORE-PROTOCOL |
| S-05 | An old attempt loses authority | A replay fences an expired generation and rejects its late success without freeing uncertain claims | S-04 |  | CORE-AUTHORITY |
| S-06 | Incomplete results cannot satisfy a gate | A receipt replay reports passed, failed or unable to verify from exact current required coverage | S-05 |  | CORE-AUTHORITY |
| S-07 | One gate has truthful resource rows | A projection transcript counts one parent gate while preserving separate queues, claims and source uncertainty | S-06 |  | CORE-PRESENTATION |
| S-08 | Consumers share one versioned corpus | The compatibility transcript names the contract version and rejects incompatible corpus revisions | S-03, S-04, S-05, S-06, S-07 |  | CORE-COMPATIBILITY |

### S-01 — One fixture produces a truthful transcript

**Feature** F-01 — Observable shared contracts, mapped in `ROADMAP-LINKS.md`.

**Owns** new root `Package.swift`, `Sources/SignalboxCore/FixtureContracts.swift`,
`Sources/SignalboxFixture/main.swift`, `Tests/SignalboxCoreTests/FixtureTests.swift`, executable `test/run.sh`.

**Context** [observable skeleton](SPEC.md#observable-skeleton-and-seams). No package or tests exist.
Establish Swift Testing and injected monotonic clock, roots, process identity, transport and executor seams.
The permanent JSON inspection command must work without a network, service or Xcode job.

**Tests** planned Swift Testing in `Tests/SignalboxCoreTests/FixtureTests.swift`:
- supplied Studio/job fixture emits stable JSON; repeated replay has identical semantic output;
- empty fixture reports empty; unreadable fixture reports unknown with provenance;
- injected doubles observe no lease writes, Git fetch, process execution or simulator actions.
The harness must run these real checks; no placeholder suite or CI is part of this cut.

**Demonstrate** after implementation, run the fixture executable through the leased package launcher
established in this slice; replay active, empty and unreadable inputs and inspect their JSON.

**Out of scope** Correlated production records are S-02. Native app skeletons belong to Control/Worker.
The fixture command is permanent tooling, not temporary scaffolding.

### S-02 — A source identifies its exact job

**Feature** F-01 — Observable shared contracts, mapped in `ROADMAP-LINKS.md`.

**Owns** new `Sources/SignalboxCore/Identity.swift`, `Snapshot.swift`,
`Tests/SignalboxCoreTests/IdentitySnapshotTests.swift`; extend S-01 fixture command.

**Context** [correlation and observation](SPEC.md#correlation-and-observation). Reuse S-01 seams.
Machine UUID, boot/session and process start qualify PIDs; repository scopes every work-item ID.
Receipt/monotonic time orders observations, not an assumed synchronized remote wall clock.

**Tests** Swift Testing in `Tests/SignalboxCoreTests/IdentitySnapshotTests.swift`:
- identical PIDs/resource labels/work-item IDs on distinct hosts or repositories do not collide;
- batch members retain each title; missing metadata stays unknown and inferred links stay labelled;
- generation/sequence gaps request snapshots; late deltas cannot replace newer state;
- empty, partial and stale inputs retain known values and explicit source age using S-01 clock.

**Demonstrate** replay two hosts with repeated IDs, then drop/reorder deltas; inspect distinct identities
and the snapshot-required/unknown output. Use the leased S-01 fixture launcher.

**Out of scope** Actual read-only collectors belong to claude-config/Control. Message framing is S-03.

### S-03 — Only declared operations decode

**Feature** F-02 — Trusted versioned operations, mapped in `ROADMAP-LINKS.md`.

**Owns** new `Sources/SignalboxCore/Protocol.swift`, `Trust.swift`, `Capabilities.swift`,
`Tests/SignalboxCoreTests/ProtocolTrustTests.swift`; extend fixture operations.

**Context** [trusted operations](SPEC.md#trusted-versioned-operations). Reuse identities from S-02.
Core models approval, pins and supported operations; it does not perform TLS, discovery or key storage.
The worker initiates its connection; one worker has one approved controller at a time.

**Tests** Swift Testing in `Tests/SignalboxCoreTests/ProtocolTrustTests.swift`, using S-01 transport double:
- declared supported frames round-trip with bounds; malformed, oversized and unknown-major input rejects;
- pending/unpaired/revoked and mismatching controller identity refuse job authorization;
- accepted capability messages preserve exact Xcode, runtime, architecture, capacity and work kinds;
- arbitrary shell operations cannot decode; identities/keys never appear as secret material in transcripts.
Real mutual TLS/XPC/client approval is separately exercised by service owners.

**Demonstrate** replay paired, revoked, wrong-major and malformed frames with the S-01 launcher;
inspect concrete rejected reasons and the approved operation output.

**Out of scope** Artifact policy is S-04. Secure pairing implementation remains Control/Worker work.

### S-04 — An artifact names one eligible product

**Feature** F-03 — Exact artifact eligibility, mapped in `ROADMAP-LINKS.md`.

**Owns** new `Sources/SignalboxCore/ArtifactManifest.swift`, `Eligibility.swift`,
`Tests/SignalboxCoreTests/ArtifactEligibilityTests.swift`; extend fixture manifest replay.

**Context** [artifact eligibility](SPEC.md#artifact-and-eligibility-contracts), reusing S-03 capabilities.
Manifest binds exact tree/plan/configuration/products and selection; workers cannot rebuild.
Pure declared-path policy is not a substitute for Worker extraction and on-disk link validation.

**Tests** Swift Testing in `Tests/SignalboxCoreTests/ArtifactEligibilityTests.swift` with S-01 roots:
- declared complete fixture matches hashes/tree/plan/configuration and exact environment;
- missing entry, digest mismatch, wrong Xcode/runtime/architecture reject with specific reasons;
- traversal, absolute undeclared path and escaping symlink targets reject;
- unit/UI eligibility differs; pointer UI/device/path-sensitive jobs remain local until explicitly proved.
Real relocatable products/signatures/cache admission remain Worker acceptance.

**Demonstrate** replay valid, tampered and incompatible fixture manifests; inspect the digest binding
and each eligibility reason through the S-01 fixture command.

**Out of scope** Cache/transfer/extraction and disk cleanup belong to Worker. Attempt authority is S-05.

### S-05 — An old attempt loses authority

**Feature** F-04 — Fenced attempt authority, mapped in `ROADMAP-LINKS.md`.

**Owns** new `Sources/SignalboxCore/AttemptState.swift`, `Authority.swift`,
`Tests/SignalboxCoreTests/AttemptStateTests.swift`; extend transition transcript.

**Context** [attempt authority](SPEC.md#attempt-authority-and-recovery). Reuse S-01 monotonic clock
and S-02/S-03 epoch identities. Test product time thresholds by advancing the clock, not elapsed timings.
Pure cleanup-unconfirmed state never claims an owned process stopped or resource became free.

**Tests** Swift Testing in `Tests/SignalboxCoreTests/AttemptStateTests.swift`:
- heartbeat/stale/unavailable and 90-second authorization boundaries follow the injected clock;
- controller epoch change/new generation rejects delayed success and duplicate assignment;
- pause/drain blocks new admission while current work remains represented;
- lost/unconfirmed cleanup quarantines; only confirmed ownership cleanup permits reuse;
- real test failure is not retried as infrastructure; valid unrelated receipts survive loss.
No transition cancels a normal local resource ticket or imposes a new build wait deadline.

**Demonstrate** replay disconnect, expiry, reassignment, delayed success and cleanup confirmation;
inspect immutable attempt history with the leased S-01 fixture command.

**Out of scope** Actual journal/process cancellation/lease release belongs to services. Receipt checks are S-06.

### S-06 — Incomplete results cannot satisfy a gate

**Feature** F-05 — Complete whole-gate evidence, mapped in `ROADMAP-LINKS.md`.

**Owns** new `Sources/SignalboxCore/ResultReceipt.swift`, `Completeness.swift`,
`Tests/SignalboxCoreTests/ResultCompletenessTests.swift`; extend result replay.

**Context** [results and presentation](SPEC.md#results-and-presentation), S-04 manifests and S-05 authority.
Do not reimplement shell result parsing: carry existing verifier completeness/skip semantics.
Only Studio verifier can turn validated real evidence into final whole-run proof.

**Tests** Swift Testing in `Tests/SignalboxCoreTests/ResultCompletenessTests.swift`:
- matching current complete nonoverlapping required partitions/configurations yield passed;
- deliberate test failure yields failed and cannot be overwritten by a later recovery pass;
- missing, unparseable, zero-test, all-skipped, unexpected or duplicate required coverage refuses a pass;
- stale epoch/generation, wrong candidate/hash/environment and missing residual partition reject;
- result states preserve 0/1/2 meanings without authorizing worker proof or remote landing.
The real raw-xcresult parser and runner ancestry are external evidence requirements.

**Demonstrate** replay complete, failing, incomplete and late-result cases; inspect outcome plus
reason and required coverage through the leased S-01 fixture command.

**Out of scope** Actual final-stamp writes and gate integration remain claude-config/Control work. Projections are S-07.

### S-07 — One gate has truthful resource rows

**Feature** F-01 — Observable shared contracts, mapped in `ROADMAP-LINKS.md`.

**Owns** new `Sources/SignalboxCore/Presentation.swift`,
`Tests/SignalboxCoreTests/PresentationTests.swift`; extend fixture projections.

**Context** [results and presentation](SPEC.md#results-and-presentation), reusing S-02 identity and S-06 evidence.
Count logical gates once; actual machine-qualified claims separately. Never flatten resource lanes
into a global FIFO, infer readiness from connectivity, or infer landed from a test result.

**Tests** Swift Testing in `Tests/SignalboxCoreTests/PresentationTests.swift`:
- nested duplicate claim records count one physical resource; one gate may have several claims;
- merge/resource queues retain distinct lanes, blocker and defined ticket position only;
- unavailable source retains age/value; physical-device lease and readiness remain separate;
- tests passed, gate passed, landed and accepted require distinct supplied evidence;
- empty/batched/long-title/unlinked inputs preserve semantic labels without losing identity.
Native apps own five-locale catalogs, accessibility and visual review; no UI is rendered here.

**Demonstrate** replay mixed hosts, reserved pools, device waits and unavailable sources; inspect
the projection JSON with the leased S-01 fixture command.

**Out of scope** Native lists/inspectors/captures remain Control/Worker work. Versioned corpus compatibility is S-08.

### S-08 — Consumers share one versioned corpus

**Feature** F-02 — Trusted versioned operations; F-03 — Exact artifact eligibility;
F-04 — Fenced attempt authority; F-05 — Complete whole-gate evidence;
F-06 — Compatible native consumers, mapped in `ROADMAP-LINKS.md`.

**Owns** new `Tests/SignalboxCoreTests/Fixtures/ContractV1/`,
`Tests/SignalboxCoreTests/CompatibilityTests.swift`, `docs/CONTRACT-COMPATIBILITY.md`.

**Context** [compatibility and acceptance](SPEC.md#compatibility-and-acceptance). Reuse S-01..S-07.
Fixture versions are committed package inputs, not copied consumer schemas or fake gate receipts.
Core construction has no dependency on consumers; actual consumer gates remain separate pending acceptance.

**Tests** Swift Testing in `Tests/SignalboxCoreTests/CompatibilityTests.swift`:
- canonical fixture corpus decodes/replays under its declared supported contract version;
- unknown major rejects and supported optional-field evolution retains existing meanings;
- compatibility replay retains artifact binding, authority fencing and complete verdict semantics;
- corpus output records schema/core revision provenance without secret identity material.
Real Control/Worker builds against the landed pinned revision remain explicitly pending until run.

**Demonstrate** run the versioned corpus through the leased S-01 fixture command; inspect its
version/provenance plus valid and rejected outputs. Record actual consumer commands once available.

**Out of scope** Consumer implementation and real two-host/UI/lifecycle acceptance belong to their owners.
No release, upload or scheduled benchmark is included.

---

## Parked

No parked slices. Remote simulator UI is phase-two product work in the consumer/integration
owners, admitted only after actual unit-path acceptance; it is not hidden core construction.
