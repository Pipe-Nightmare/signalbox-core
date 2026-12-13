# Signalbox Core — Slices

The version directories below hold the live queue. Links under **Moved briefs** preserve existing references.

S-01 through S-08 built the v1.0.0 shared contracts and compatibility corpus.
S-09 through S-12 extend the messages exchanged by the paired services, ending in
a replayable evidence transfer. [SPEC.md](SPEC.md) wins. Native effects and live
acceptance stay with the consumers listed in [the integration map](docs/INTEGRATION.md).
There is no cost report/whole-scene benchmark and no per-slice timing obligation.

---

## About this file

`/cut-slices` writes it, one milestone at a time. `/do-slice` builds one row; `/work-slices`
builds the current version's rows in order. It has no frontmatter or direct dashboard
lane. Roadmap reconciliation reads its completion records to derive parent-feature
progress; every slice still carries what the next agent cannot work out alone.

### A slice

A slice is a unit of **construction**, not of product. One roadmap feature usually becomes
several. Each slice:

- **goes through every layer the repo has** and ends in something a person can watch
  happen — never "the model, then later the view";
- **fits one session** — read the brief, write the code and its tests, verify, land. A
  slice that needs two was cut wrong; split the row;
- **leaves the app building and running** when it lands. No screen half-wired, no model
  without its store.

### The table

| Column | Holds | Rule |
|---|---|---|
| `ID` | `S-NN` | Allocated in sequence, **never reused, never renumbered**. A struck ID is done; that is the only completion marker. |
| `Slice` | A short name | `Dynamic lighting, slice 3` is a slice; `Dynamic lighting` is a feature. |
| `Done when` | What a person sees happen, or a value that comes out | **Observable.** "Lighting improved" is not a `Done when`. |
| `Depends on` | Slice IDs, open decisions (`D-NN`), and data that must exist first | A slice whose decision is open, or whose data no earlier slice creates, is not ready. `—` when none. |
| `Landed` | `YYYY-MM-DD` | Empty until struck. |

### The brief

**Every slice has one.** It is keyed by ID so it is greppable, it sits in the order of the
table, and it carries these fields in this order. 15–35 lines: **links and traps, not
copied prose** — the agent can open the spec; it cannot open the decision you made while
cutting.

| Field | Holds |
|---|---|
| **Feature** | The roadmap row this serves, as written there, and its stable `F-NN` ID in `ROADMAP-LINKS.md`. Several parent features may be named. |
| **Owns** | Files created or changed. The collision map is built from this. |
| **Context** | What the builder cannot derive: the spec section (linked), decisions already ruled, landed code to reuse rather than rebuild, the trap that has bitten here before. |
| **Tests** | One line per behaviour the slice introduces, each a test that would **fail without this slice**; the edges the design implies; the suite and test file it belongs in; any seam that does not exist yet. User-facing strings name the five locales. |
| **Demonstrate** | How a person sees the `Done when` in the shipping app — the launcher, the clicks, what appears. |
| **Out of scope** | What the next slice does instead, so this one does not sprawl into it. |

A missing test seam is **its own slice, ordered first** — never "tests to follow". A
behaviour that genuinely cannot be tested here is named under **Tests** with the reason,
not left out.

**When a slice lands** its row is struck and stays in the table, and its brief moves,
heading struck, to `docs/slices/<version>.md` — `~/.claude/scripts/archive-slices.py`,
which `/work-slices` runs at the end of every run. This file holds the table and the open
briefs; `git grep -n 'S-NN' -- SLICES.md docs/slices/` finds a brief in either.

---

## v1.0.0 — Shared verification contracts

[Slice records](docs/slices/v1.0.0/). Each slice carries its status, lane and dependencies.

Read [LANES.md](LANES.md) before claiming a slice. The Lane column assigns path ownership;
`Depends on` still determines readiness. Core's current dependency chain is serial, so
only one core slice may be active; lane names do not create parallel eligibility.

| ID | Slice | Done when | Depends on | Landed | Lane |
|---|---|---|---|---|---|
<!-- tracker-records: docs/slices/v1.0.0/S-*.md rows -->

## v1.1.0 — Verification observations

[Slice records](docs/slices/v1.1.0/) follow the paired exchanges. One lane at a time
extends the frozen package, then hands off the [consumer vectors](docs/INTEGRATION.md#verification-observations).
A printed example proves package behaviour only.

| ID | Slice | Done when | Depends on | Landed | Lane |
|---|---|---|---|---|---|
<!-- tracker-records: docs/slices/v1.1.0/S-*.md rows -->

## Parked

No parked slices. Remote simulator UI is phase-two product work in the consumer/integration
owners, admitted only after actual unit-path acceptance; it is not hidden core construction.

## Moved briefs
