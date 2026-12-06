# Signalbox Core — Fix Backlog

Open findings against [app-standards](https://gitlab.com/tools5921030/app-standards).
**Evidence verified:** first portfolio audit on 2026-12-05 against published `4bfa549`
and the primary registry-path checkout. The audit passed REPO-01/02/03/04/07 and failed
REPO-05 with exact evidence: `no test/run.sh at the repo root`. No native build or tests ran.
Durable audit evidence: `~/BuildDrive/evidence/signalbox-onboarding-20261205/audit.json`.
This paragraph preserves the initial audit observation; current open findings follow.

Applicable rulebooks are `standards/repo.md` and internal-tool scope in the registry.
`standards/app.md` describes the native App Store utility pipeline; Core is a shared tool
package with no app target. Store, Firebase, IAP, marketing and satellite enrollment are
outside its scope. The internal tool is not a public product under `ALL-01`.

Priority: P1 data loss/required-delivery risk; P2 correctness/reproducibility; P3 hygiene.
Open work only. Fix the named rule against its exact Check, then update portfolio evidence.
Passing/not-applicable rules are omitted. Product construction stays in the roadmap.

## P1 — Submission risk

| Rule | State | Current evidence and next action |
|---|---|---|

## P2 — Correctness and reproducibility

No open rows. S-01 establishes the executable `test/run.sh` with 11 real Swift Testing
tests and four built-command checks, all passed on 2026-12-06. No CI is introduced.
This closes the local missing-entrypoint finding; portfolio re-audit remains separate.

## P3 — Hygiene

| Rule | State | Current evidence and next action |
|---|---|---|

## Verification required

| Rule | State | What is unverified, and how to verify it |
|---|---|---|

## No rule yet

No additional demonstrated standards gap. Native service signing/lifecycle and paired-host
acceptance remain product requirements owned by Control/Worker; Core does not pretend to
satisfy them. Actual consumer compatibility remains pending in ROADMAP-LINKS.md.
