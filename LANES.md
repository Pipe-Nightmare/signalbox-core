# Signalbox Core — implementation lanes

[Lane records](docs/lanes/) define ownership alongside the shared rules below. Readiness lists here record the state at the layout change. For current work, read the live slice and issue records.

Every v1.0.0 roadmap promise has its full construction slice set. These lanes assign
responsibility for those slices; they do not change scope, dependencies or acceptance.
S-01 through S-08 have landed. The paired exchanges share the same codec.
Before starting new work, read
its brief in [SLICES.md](SLICES.md) or its row in [ISSUES.md](ISSUES.md), then its
[feature mapping](ROADMAP-LINKS.md).

## Lane ownership

One assigned worker owns each active lane in its own worktree. After S-08,
CORE-PROTOCOL takes S-09 → S-10 → S-11 → S-12 serially. Each uses the preceding
landed protocol revision. Follow the [consumer handoffs](docs/INTEGRATION.md#paired-exchanges).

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

## Verification observations

Keep one Core writer through the [handoff](docs/INTEGRATION.md#verification-observations).
Each step consumes the previous landed public types and redacted examples. Keep the
shared command and versioned corpus frozen until the compatibility lane takes them.
Worker S-40 through S-42 and Control v1.2.0 from S-99 may independently replay
the same pinned S-16 revision before testing live delivery. No native prerequisite
holds Core open.

## Future items

Assign each new slice to its source owner in the Lane column. Start an issue’s evidence
cell with `Lane <NAME>.` Read current membership and readiness from item records.
Keep shared contract and fixture edits serial.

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

The [feature records](docs/features/) list all required slices. Native builds and live
two-host checks stay with the consumers. Neither is a prerequisite for pure Core work.

## System coordination

See [the system lane index](docs/INTEGRATION.md#system-lanes) for the three repo owners and
shared-script boundary. Native repositories may work on disjoint ready paths after their
specific core contracts land. Core contracts and shared fixture edits remain serial here.
One integration owner at a time changes shared `claude-config` observer/verifier/lease files;
Control and Worker cannot independently modify that shared gate or claim duplicate pilot work.
A worker/lane assignment neither acquires a build lease nor authorizes machine-driving UI.
Native and device gates retain their existing exclusivity; real unit acceptance precedes UI.
