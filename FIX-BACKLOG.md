# Signalbox Core — Fix Backlog

Open findings against [app-standards](https://gitlab.com/tools5921030/app-standards).
**Evidence verified:** first portfolio audit on 2026-12-05 against published `4bfa549`
and the primary registry-path checkout. The audit passed REPO-01/02/03/04/07 and failed
REPO-05 with exact evidence: `no test/run.sh at the repo root`. No native build or tests ran.
Durable audit evidence: `~/BuildDrive/evidence/signalbox-onboarding-20261205/audit.json`.
Only the open failure is recorded below; passing checks are not backlog items.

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

### 1. `REPO-05` · A real executable test entrypoint is absent

**Evidence:** `test/run.sh`, `Package.swift`, `Sources/` and `Tests/` do not exist in this
planning repository. No suite or CI pipeline has run. This is an expected open failure,
not a skipped pass. S-01 owns the real package and meaningful test harness; no dummy suite
or CI file is created merely to change the status.

**Fix:** implement S-01's fixture behaviour and tests, establish executable `test/run.sh`;
if a GitLab pipeline is introduced, make it invoke that entrypoint.

**Done when:** `test/run.sh` exists at the repo root, is executable, and when
`.gitlab-ci.yml` exists its `script` section references `test/run.sh`.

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
