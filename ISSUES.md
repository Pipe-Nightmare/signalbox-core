# Signalbox Core — Issues

Open local defects (`B-NN`) and housekeeping (`H-NN`) only. IDs are permanent and never
reused. Standards violations belong in [FIX-BACKLOG.md](FIX-BACKLOG.md); planned product
work belongs in [ROADMAP.md](ROADMAP.md). A repeated issue in another repo is a standards
promotion candidate, not a second local copy. Remove completed rows; Git is the record.
Priority: P1 loses data or blocks required delivery; P2 correctness/reproducibility; P3 hygiene.

S-01 supplies the fixture implementation.

## Bugs

| ID | Sev | Evidence and next action |
|---|---|---|
| B-03 | P2 | Lane CORE-AUTHORITY. A gate that was part-way through when Control restarted can never complete: `ResultCompletenessPolicy.evaluate` in `Sources/SignalboxCore/Completeness.swift` requires every required partition's `currentAttempt.run` to equal the request's run, and a `RunIdentity`'s `ControllerIdentity` carries `epoch`, so a success kept from before the restart is refused as `invalidRequirements`, while `AttemptAuthority` refuses to re-assign a partition that succeeded (`retryNotAllowed`). Raised by signalbox-control:B-01 (read at Core `d56f1ca`); Greg ruled on 2026-12-11 that completeness accepts such kept results ([D-05](DECISIONS.md)). Next action: accept a current attempt from an earlier epoch of the same controller machine, instance and run ID, keep refusing a different machine, instance or run ID and a superseded or fenced attempt, and test each in `Tests/SignalboxCoreTests/ResultCompletenessTests.swift`. |

## Housekeeping

| ID | Sev | Evidence and next action |
|---|---|---|
