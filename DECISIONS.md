# Signalbox Core — Decisions

Actual direction is recorded below as a paraphrase, not an invented quotation. IDs are
permanent and local. No unanswered product ruling is required to begin the first slice.
The source design's requirements remain in [ARCHITECTURE.md](docs/ARCHITECTURE.md).

## D-01 · Which repository owns the shared contracts? — RESOLVED

**RESOLVED 2026-12-05 by Greg's onboarding direction:** create Signalbox Core,
Signalbox Control and Signalbox Worker as separate private internal-tool repositories.
Core owns shared protocol, identities, manifests, trust and pure state/presentation models.

**Superseded alternative:** the original Buildroom design proposed one Tools repository
containing both apps, services and package. The later explicit three-repository direction
replaces that proposal; retain the native product contract without duplicating that build.
See [INTEGRATION.md](docs/INTEGRATION.md) for ownership of the umbrella S-68..S-83 scope.

## D-02 · Does this cut build or install the product? — RESOLVED

**RESOLVED 2026-12-05 by Greg's task scope:** onboard each repository and write its roadmap
and complete slice briefs. All construction and acceptance stay pending.

**Excluded alternative:** implementing Swift/package targets, installing services or calling
fixture results real-machine acceptance would exceed this planning task. No new product
rule, shipping date, external identity, release or user approval is inferred here.

## D-03 · Where is the public project hosted? — RESOLVED

**RESOLVED 2026-12-06 by Greg:** move Signalbox from GitLab to public GitHub
repositories owned by Pipe Nightmare (`Pipe-Nightmare`). Preserve the three repository
owners and their existing histories. GitHub becomes authoritative; the private GitLab
repositories remain recovery copies. Local Git operations use the authorised SSH account.
This supersedes the earlier private-hosting direction without changing construction,
verification, installation or product-acceptance requirements.

## D-04 · Where do merge queues come from, and which app draws an item's way to master? — RESOLVED

**RESOLVED 2026-12-11 by Greg:** Signalbox reads only Lockkeeper's status file,
`queue-observation-v2.json` (`lockkeeper-observation/v2`), which each Lockkeeper runner writes
under its repository's git common directory, with no backwards compatibility: no old
`queue-owner-observation/v1` file and no claude-config queue report is read, and a queue still on
its old runner is not shown until it moves. Signalbox Control shows the runners; Croisquessein
shows each item's journey to master. In his words: "we haven't started using either of these
tools yet so let's not put too much work into making them backwards compatible."

**Superseded alternative:** the architecture's five explicit queue adapters (LVLA, Exodrive,
Moon Cola, Matter, YIELD), and reading old and new formats side by side until the last queue
moves. Recorded in full, with what each ruling rejected, as Control's
[D-38 and D-39](https://github.com/Pipe-Nightmare/signalbox-control/blob/master/DECISIONS.md);
Control builds it (its S-75 to S-82). No Core contract changes: merge queues keep Core's
`merge` queue kind, and no shared type models the Lockkeeper file.

## D-05 · Does result completeness accept kept results from an earlier controller restart? — RESOLVED

**RESOLVED 2026-12-11 by Greg**, in chat, on the question raised by
[signalbox-control:B-01](https://github.com/Pipe-Nightmare/signalbox-control/blob/master/ISSUES.md).
Asked "A: Core accepts kept results from an earlier restart of the same machine and the same
run. B: keep the current rule.", he answered: "A". Until then `ResultCompletenessPolicy`
required every partition's current attempt to carry the gate's own run, epoch included, and
Core refuses to re-assign a partition that already succeeded (`retryNotAllowed`), so a gate
interrupted by a Control restart could never complete. Core builds it as B-03.

**Superseded alternative:** B, keeping the rule that every counted attempt carries the gate's
current epoch, which leaves a restarted gate unable to verify for good.

**Unattended agent decision (2026-12-12, not Greg's ruling):** "the same machine and the same
run" means the attempt's controller has the gate's machine identity and instance ID, its run
has the gate's run ID, and only the epoch differs, and it is not later than the gate's epoch.
Such an attempt counts only through the existing receipt checks: it must be the partition's
named current attempt, its record must be a reported success or test failure, and no attempt
for that partition and run may have a higher generation or a later epoch. A different machine,
instance or run ID is still refused, and the attempt reducer's fencing is unchanged: work still
running when the controller changes ends inconclusive and its late success is refused.
