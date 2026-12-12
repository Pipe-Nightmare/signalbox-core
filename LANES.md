# Signalbox Core — implementation lanes

Every v1.0.0 roadmap promise has its full construction slice set. These lanes assign
responsibility for those slices; they do not change scope, dependencies or acceptance.
S-01..S-08 have landed, so every core lane's construction is complete and no slice or
issue is pending. All native acceptance remains pending. Before starting new work, read
its brief in [SLICES.md](SLICES.md) or its row in [ISSUES.md](ISSUES.md), then its
[feature mapping](ROADMAP-LINKS.md).

## Lane ownership

One assigned worker owns each active lane in its own worktree. The v1.0.0 core graph was
serial, S-01 → S-02 → S-03 → S-04 → S-05 → S-06 → S-07 → S-08, and every lane in it has
landed. The table keeps each lane's exclusive paths so future items can be assigned.

| Lane | Slices in order | Exclusive source and test ownership | Entry and handoff |
|---|---|---|---|
| CORE-FOUNDATION | S-01, S-02 | `Package.swift`, `Sources/SignalboxCore/FixtureContracts.swift`, `Sources/SignalboxCore/Identity.swift`, `Sources/SignalboxCore/Snapshot.swift`; `Tests/SignalboxCoreTests/FixtureTests.swift`, `Tests/SignalboxCoreTests/IdentitySnapshotTests.swift`; `test/run.sh` | S-01 starts without a prerequisite. Land S-01's seams before S-02; land S-02's identities/snapshots before CORE-PROTOCOL. |
| CORE-PROTOCOL | S-03, S-04 | `Sources/SignalboxCore/Protocol.swift`, `Sources/SignalboxCore/Trust.swift`, `Sources/SignalboxCore/Capabilities.swift`, `Sources/SignalboxCore/ArtifactManifest.swift`, `Sources/SignalboxCore/Eligibility.swift`; `Tests/SignalboxCoreTests/ProtocolTrustTests.swift`, `Tests/SignalboxCoreTests/ArtifactEligibilityTests.swift` | Requires landed S-02. Land S-03's operations/capabilities before S-04; land S-04's manifests before CORE-AUTHORITY. |
| CORE-AUTHORITY | S-05, S-06 | `Sources/SignalboxCore/AttemptState.swift`, `Sources/SignalboxCore/Authority.swift`, `Sources/SignalboxCore/ResultReceipt.swift`, `Sources/SignalboxCore/Completeness.swift`; `Tests/SignalboxCoreTests/AttemptStateTests.swift`, `Tests/SignalboxCoreTests/ResultCompletenessTests.swift` | Requires landed S-04. Land S-05's fencing before S-06; land S-06's evidence contract before CORE-PRESENTATION. |
| CORE-PRESENTATION | S-07 | `Sources/SignalboxCore/Presentation.swift`; `Tests/SignalboxCoreTests/PresentationTests.swift` | Requires landed S-06. Hand off semantic projections and golden transcript changes at landed S-07. |
| CORE-COMPATIBILITY | S-08 | `Tests/SignalboxCoreTests/Fixtures/ContractV1/`, `Tests/SignalboxCoreTests/CompatibilityTests.swift`; `docs/CONTRACT-COMPATIBILITY.md` | Requires landed S-03/S-04/S-05/S-06/S-07. Freeze the versioned corpus for pinned native consumers; actual consumer acceptance remains pending evidence. |

The definitive file ownership for each slice remains its unchanged **Owns** brief.
Cross-lane imports consume landed versions. A later lane does not edit an earlier lane's
files silently: record a scoped handoff with the exact paths, owning worker and prerequisite
commit, finish that change serially, then resume. Never use another worker's branch or stash.

## Future items

Pending items: CORE-AUTHORITY, B-03. A new issue (`B-NN`/`H-NN`) or slice carries one explicit lane: the
lane that owns, in the table above, the paths its fix touches. An issue writes it as a
leading `Lane <NAME>.` in its evidence cell; a slice uses its Lane column. List each pending
item under its lane here, replacing "none". Core contracts and shared fixture edits stay
serial: one such item active at a time, with a scoped handoff for any other lane's paths.

## Shared paths and freeze points

- **Manifest and harness:** CORE-FOUNDATION creates `Package.swift`, `test/run.sh` and the
  package/test layout in S-01. Freeze the target graph and injection signatures at that
  landing. Later files normally join the same existing targets. A required manifest,
  harness or seam change is an explicit exclusive handoff, not concurrent ownership.
- **Fixture command:** `Sources/SignalboxFixture/main.swift` is shared integration scope.
  S-01 establishes it; the active slice's lane alone may extend its replay/output path.
  Freeze its supported output after each slice lands; the next worker rebases onto that
  exact version before editing. Consumers may read it; they do not patch this file in parallel.
- **Fixtures:** lane-specific test fixtures stay beside that lane's tests until CORE-COMPATIBILITY
  owns the committed `Fixtures/ContractV1/` corpus in S-08. Thereafter treat corpus inputs and
  expected outputs as versioned contracts. Changes need one owner, compatibility review and
  downstream revision updates, never an unreviewed golden-file refresh to hide a failure.
- **Tracker exception and package API:** tracker files are not frozen against required
  completion bookkeeping. The current slice owner may update its own SLICES completion row,
  archive its brief and reconcile its existing ROADMAP/ROADMAP-LINKS records in the same
  change; preserve every other row and mapping. Serialize these shared tracker edits rather
  than grant concurrent whole-file ownership. Source, manifest and fixture freezes above
  still apply. Public contracts freeze at each verified landing; consumers name exact revisions.

At every handoff, record completed slice, exact core commit, touched public declarations,
fixture version, checks actually run and remaining acceptance. The next worker checks current
worktrees/ownership, then rebases its own tree. No lane skips a prerequisite or reruns a green
gate merely because ownership changed. Use the repo's existing verification and landing rules.

## Complete roadmap coverage

| Feature | Complete local construction set | Unsliced construction | Acceptance |
|---|---|---|---|
| F-01 — Observable shared contracts | S-01, S-02, S-07 | none | pending actual native/source correlation |
| F-02 — Trusted versioned operations | S-03, S-08 | none | pending signed paired-host rejection checks |
| F-03 — Exact artifact eligibility | S-04, S-08 | none | pending real product/environment evidence |
| F-04 — Fenced attempt authority | S-05, S-08 | none | pending actual failure/restart/reassignment |
| F-05 — Complete whole-gate evidence | S-06, S-08 | none | pending real mixed gate and failure cases |
| F-06 — Compatible native consumers | S-08 | none | pending both native gates at the pinned core revision |

All six mappings have `remaining: []`; every core slice belongs to a feature and exactly
one lane. Empty remaining construction is a statement about the plan, not completion.
Actual consumer builds and two-host acceptance never become backward construction edges
into Core; they stay separately pending in ROADMAP-LINKS. No release/upload slice is added.

## System coordination

See [the system lane index](docs/INTEGRATION.md#system-lanes) for the three repo owners and
shared-script boundary. Native repositories may work on disjoint ready paths after their
specific core contracts land. Core contracts and shared fixture edits remain serial here.
One integration owner at a time changes shared `claude-config` observer/verifier/lease files;
Control and Worker cannot independently modify that shared gate or claim duplicate pilot work.
A worker/lane assignment neither acquires a build lease nor authorizes machine-driving UI.
Native and device gates retain their existing exclusivity; real unit acceptance precedes UI.
