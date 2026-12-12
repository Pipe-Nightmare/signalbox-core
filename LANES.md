# Signalbox Core — implementation lanes

[Lane records](docs/lanes/) define ownership alongside the shared rules below. Readiness lists here record the state at the layout change. For current work, read the live slice and issue records.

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
| [CORE-FOUNDATION](docs/lanes/CORE-FOUNDATION.md) | — | — | — |
| [CORE-PROTOCOL](docs/lanes/CORE-PROTOCOL.md) | — | — | — |
| [CORE-AUTHORITY](docs/lanes/CORE-AUTHORITY.md) | — | — | — |
| [CORE-PRESENTATION](docs/lanes/CORE-PRESENTATION.md) | — | — | — |
| [CORE-COMPATIBILITY](docs/lanes/CORE-COMPATIBILITY.md) | — | — | — |

The definitive file ownership for each slice remains its unchanged **Owns** brief.
Cross-lane imports consume landed versions. A later lane does not edit an earlier lane's
files silently: record a scoped handoff with the exact paths, owning worker and prerequisite
commit, finish that change serially, then resume. Never use another worker's branch or stash.

## Future items

Pending items: none. A new issue (`B-NN`/`H-NN`) or slice carries one explicit lane: the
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
- **Tracker records:** Workers update their own item records. Shared package API changes follow the existing ownership and freeze rules.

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
