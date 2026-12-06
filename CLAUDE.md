# Signalbox Core — agent instructions

This repository contains S-01/S-02 fixtures and identities plus S-03 operation/trust and S-04 artifact/eligibility and S-05 pure attempt authority contracts;
S-05 attempt authority, S-06 receipt completeness and S-07 semantic projections are implemented; later contracts and native integration remain planned. Read [SPEC.md](SPEC.md), the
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
Enable code coverage to verify new source is exercised. If CI is introduced, it must
invoke the same executable test entrypoint and obey its runner's build-resource contract.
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

## Landing

This repo has no merge queue. After the authorized change and its proportionate checks,
commit only owned paths in the worktree, fetch, rebase onto `origin/master`, then push
`HEAD:refs/heads/master`. Never force push or edit/merge the primary checkout.
Fetch again and verify `git rev-list --count origin/master..HEAD` prints `0`.
Docs-only ranges need no build gate. Reconcile ROADMAP/SLICES/ROADMAP-LINKS together before
landing. Remote publication does not complete any planned feature or acceptance check.
