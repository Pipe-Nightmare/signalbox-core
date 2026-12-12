# Signalbox Core — agent instructions

Outside contributors and their agents: start with [CONTRIBUTING.md](CONTRIBUTING.md). The lease, BuildDrive, `~/.claude/scripts` and push-to-`master` rules below are the maintainer's machine rules; `test/run.sh` runs without them, and outside work lands by pull request.

This repository implements S-01..S-08 shared contracts, semantic projections and the
versioned compatibility corpus. Native integration and product acceptance remain pending. Read [SPEC.md](SPEC.md), the
[canonical architecture](docs/ARCHITECTURE.md), [integration map](docs/INTEGRATION.md),
[lane ownership and handoffs](LANES.md), and the selected brief in [SLICES.md](SLICES.md)
before claiming work or editing. One worker owns each active lane; core construction is
serial under the current dependencies and shared fixture-command ownership.

## Ownership

Own only the shared Swift package and deterministic inspection fixtures. No SwiftUI app,
service, network listener, keychain access, lease observer or verifier script belongs here.
Control/Worker own native effects; `claude-config` owns mature Python/shell integration.
Only completed slice paths exist today. Do not invent evidence or runnable commands.

Use an agent-owned linked worktree under `~/BuildDrive`; the primary checkout is a shared
reading surface. Preserve unrelated work. Each repo lands separately in dependency order.
Record exact core revisions used by both consumers; compatible contracts land first.

## Verification

Use executable `./test/run.sh test` for the real Swift Testing package suite and
`./test/run.sh fixture <path> --now-nanoseconds <uint64>` for deterministic JSON replay.
See [fixture command and seams](docs/FIXTURE-COMMAND.md). The launcher wraps Swift
commands with the configured build lease and BuildDrive arena; do not bypass it.
Use the touched suite while developing; one real full package gate precedes code landing.
Enable code coverage to verify new source is exercised. GitHub Actions
(`.github/workflows/ci.yml`) runs this same `test/run.sh` on pull requests: a filter, not the gate.
Run canonical roadmap reconciliation and mechanical ID/brief/link/dependency checks.
Docs-only ranges run no build gate. No native launcher, cost report or benchmark exists.
Native consumers separately use `~/.claude/scripts/verify-app.sh --repo <owned-worktree>`;
a package pass proves no app/service/transport or hardware acceptance.

No ordinary slice asks for timings. The separate rollout comparison uses quiet `spike`
leases on participating hosts and records occupancy with every figure.

## Safety and evidence

Fixture observers do not acquire/prune locks, fetch, boot, install, build or launch tests.
Core trust/cleanup/landing values describe validated inputs; they do not perform OS effects.
Never conflate passed tests, whole gate, verified remote landing and human acceptance.
A skipped, timed-out or inconclusive check stays inconclusive. All acceptance is pending.
Actual signing, service permission, TLS and device evidence belongs to the native owners.


## Tracker records

Use the version directories in [SLICES.md](SLICES.md) and the record directories for
[issues](docs/issues/), [decisions](docs/decisions/) and [lanes](docs/lanes/).
In an implementation pull request, mark the slice landed or strike the issue ID in
its record. Keep completed briefs and closed issue records in place. Read readiness from the item
records and the existing dependency and concurrency rules. The lane snapshots record
historical assignments. Edit lane ownership only when it changes. Run the canonical
roadmap check and use `roadmap-links.rb --render` for current progress. Change the roadmap
and its mappings when the plan, feature mapping or acceptance record changes.

## Landing

Every change lands by pull request: `master` is protected, refuses direct and force pushes, and
merges only a pull request whose CI `test` check has passed. No approving review is required. After
the authorized change and its proportionate checks, commit only owned paths on a branch in the
owned worktree, fetch, rebase onto `origin/master` and push the branch. Open one pull request per
slice or issue against `master`, titled as a Conventional Commit ending in its ID, listing the
checks run, then merge it yourself with `gh pr merge <n> --squash --auto`, which squash-merges once
the check passes. A change has landed when its pull request shows merged and its merge commit is on
`origin/master`; a queued auto-merge is not landed. If CI fails, fix the branch and push again.
Never bypass the protection, never force push, and never edit or merge in the primary checkout.
Docs-only ranges need no local build; the CI check still runs.
Remote publication does not
complete any planned feature or acceptance check.
An outside pull request lands the same way once the gate passes on its branch: merge that pull request through GitHub rather than pushing its commits.
