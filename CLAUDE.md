# Signalbox Core — agent instructions

This repository is planning only. Read [SPEC.md](SPEC.md), the
[canonical architecture](docs/ARCHITECTURE.md), [integration map](docs/INTEGRATION.md),
[lane ownership and handoffs](LANES.md), and the selected brief in [SLICES.md](SLICES.md)
before claiming work or editing. One worker owns each active lane; core construction is
serial under the current dependencies and shared fixture-command ownership.

## Ownership

Own only the shared Swift package and deterministic inspection fixtures. No SwiftUI app,
service, network listener, keychain access, lease observer or verifier script belongs here.
Control/Worker own native effects; `claude-config` owns mature Python/shell integration.
All paths described as planned are absent today. Do not invent evidence or runnable commands.

Use an agent-owned linked worktree under `~/BuildDrive`; the primary checkout is a shared
reading surface. Preserve unrelated work. Each repo lands separately in dependency order.
Record exact core revisions used by both consumers; compatible contracts land first.

## Verification

Current onboarding is documentation only: run the canonical roadmap reconciliation and
mechanical ID/brief/link/dependency checks. Run no Swift/Xcode build or placeholder test.
No runnable package, `test/run.sh`, UI launcher, cost report or benchmark exists yet.

S-01 must establish a real Swift Testing package suite, deterministic fixture command and
executable `test/run.sh`. Once implemented, standalone Swift build/test commands must be
wrapped by `~/.claude/scripts/build-lease.sh --reason verify --label <purpose> -- ...`.
Use the narrow touched suite while developing; one real full package gate precedes code
landing. If CI is introduced, it must invoke the same executable test entrypoint and obey
its runner's build-resource contract. Do not install fake/no-op tests for standards status.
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
