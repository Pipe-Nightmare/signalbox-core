# Signalbox — integration ownership and order

The three actual repositories replace the original proposed single Buildroom repository.
The complete native contract is [ARCHITECTURE.md](ARCHITECTURE.md). Onboarding creates plans,
not package targets, installed services, run evidence or acceptance. Keep the original
claude-config design and umbrella S-68..S-83 as unchanged provenance; do not execute both
the umbrella cut and these component plans as duplicate construction queues.

## Actual owners

| Owner | Primary checkout | Remote and plan |
|---|---|---|
| Core | `~/Projects/Signalbox/signalbox-core` | [remote](https://gitlab.com/tools5921030/signalbox/signalbox-core), [S-01..S-08](../SLICES.md) |
| Control | `~/Projects/Signalbox/signalbox-control` | [remote](https://gitlab.com/tools5921030/signalbox/signalbox-control), [local slices](https://gitlab.com/tools5921030/signalbox/signalbox-control/-/blob/master/SLICES.md) |
| Worker | `~/Projects/Signalbox/signalbox-worker` | [remote](https://gitlab.com/tools5921030/signalbox/signalbox-worker), [local slices](https://gitlab.com/tools5921030/signalbox/signalbox-worker/-/blob/master/SLICES.md) |
| Shared scripts | `~/.claude` (`claude-config`) | Existing `scripts/verify-app.sh`, leases and UI gates; proposed `scripts/verification-fleet.py` and `scripts/verification_fleet/` |

## Historical umbrella allocation

These are prospective integration responsibilities, not completion claims. IDs are qualified
by owner; an unqualified ID in any component's SLICES.md always means that component.
Consumer local IDs are authoritative in their own plans; this table maps behaviour rather
than inventing nonexistent consumer rows. Every row is pending.

| Historical claude-config slice | Core contracts | Native/effect owner and remaining integration |
|---|---|---|
| claude-config:S-68 — read-only native Studio card | signalbox-core:S-01, S-02, S-07 | Control native skeleton; claude-config pure observer seams and source fingerprints. |
| claude-config:S-69 — exact job identity | signalbox-core:S-02 | Control correlation display; shared verifier/queue sidecars emit explicit envelopes. |
| claude-config:S-70 — slots and queues | signalbox-core:S-02, S-07 | Control observes all five queue formats and real capacities; claude-config nonmutating snapshots. |
| claude-config:S-71 — physical devices | signalbox-core:S-04, S-07 | Control shows attached Studio iPad separately; read-only inventory and existing device lease remain authoritative. |
| claude-config:S-72 — persistent Control service | signalbox-core:S-03 | Control signed per-user service, authenticated XPC, close/reopen semantics and removal of any temporary inline adapter launcher. |
| claude-config:S-73 — secure enrolment | signalbox-core:S-03 | Control and Worker pairing, pins, mutual TLS, secure storage, discovery/manual address, revoked-peer rejection. |
| claude-config:S-74 — one worker place | signalbox-core:S-03, S-05 | Worker global one-simulator admission, pause/drain/power/pressure; existing local lease policy. |
| claude-config:S-75 — exact artifact | signalbox-core:S-04 | Studio verifier builds/exports; Control transfers; Worker validates/extracts/pins owned cache. |
| claude-config:S-76 — remote unit partition | signalbox-core:S-04, S-05, S-06 | Worker executor and Control dispatch; claude-config test-without-building/result parser; actual unit acceptance checklist. |
| claude-config:S-77 — complete Studio verdict | signalbox-core:S-06 | Control coordination plus existing verifier completeness/final proof; runner retains landing authority. |
| claude-config:S-78 — fencing and recovery | signalbox-core:S-05, S-06 | Control durable epochs/journal and Worker owned-process cleanup; real interruption acceptance. |
| claude-config:S-79 — phase-two simulator UI | signalbox-core:S-04, S-06 | Worker local UI gate and unchanged signing/fixtures; only after real remote-unit acceptance. Pointer UI and devices stay local. |
| claude-config:S-80 — live cards | signalbox-core:S-02, S-07 | Both services emit actual freshness; Control renders within product bound without scheduled builds/fetches. |
| claude-config:S-81 — queue-to-proof navigation | signalbox-core:S-02, S-06, S-07 | Control filtering/inspector/safe evidence opens; all adapters retain provenance. |
| claude-config:S-82 — native first look | signalbox-core:S-07 fixture inputs | Control and Worker capture labelled fixtures, inspect/refine, present consolidated evidence; Greg approves separately. |
| claude-config:S-83 — real install and safe retirement | signalbox-core:S-08 compatibility corpus | Both signed apps/services on actual hosts; pilot gate/runner proof, lifecycle/failure/drain checks and separate quiet rollout comparison. |

## Acyclic construction and acceptance

1. Land the relevant compatible core contracts first. Core's construction graph has only
   local dependencies: S-01 → S-02 → S-03 → S-04 → S-05 → S-06 → S-07, then S-08 corpus.
2. Implement native fixture/local skeletons against exact committed contract revisions.
   Existing script read-only adapter changes land before live observation consumers.
3. Pair the real services; prove one laptop slot and exact artifact validation before
   remote unit execution. Existing local work/tickets/slot configuration stay intact.
4. Prove one real remote unit partition, then unchanged mixed local/remote complete gate,
   aggregation and recovery. Core test results alone satisfy none of these real checks.
5. Admit simulator UI only after recorded real unit acceptance. Preserve worker local UI
   gate, signing/fixture rules, attached physical-device ownership and local pointer UI.
6. Complete live/native lifecycle/visual approval and rollout evidence. Actual consumer
   builds and two-host acceptance are pending feature evidence, not backward dependency
   edges into core construction. No native service readiness or speedup is claimed early.

Cross-repository dependencies in implementation must name owner+ID and landed commit.
Do not use a matching title or queued branch as proof. Each affected repo gets an owned
worktree and its actual gate/landing proof; package checks never replace native gates.
No new source files or regression test names in this plan are claimed to exist today.

## Existing integration regressions to preserve

The original source inspection identified LVLA `Tools/verify-queue.sh`/`Tools/merge_queue.py`
and `Tools/merge_queue_shards_test.py`; Exodrive `Tools/verify-queue.sh`/`Tools/merge_queue.py`
and `Tools/merge_queue_test.py`; Moon Cola equivalent entrypoints with `Tools/verify_queue_test.py`
and `Tools/merge_queue_test.py`; Matter `scripts/verify-queue`/`scripts/merge_queue.py:event/rows`;
and YIELD `Tools/verify-app.sh`/`Tools/merge-queue.sh` with their queue/landing regressions.
Recheck these dated paths and actual emitters before implementation. Observe all five
formats; initially opt in only one proven shared-verifier queue for remote execution.
Matter's journal uses `<git-common-dir>/matter-delivery/events.jsonl`; YIELD's configured
log is discovered, not inferred from a glob. Preserve the twelve-column queue log and
existing missing-value semantics. No queue-specific change is owned by this core cut.
