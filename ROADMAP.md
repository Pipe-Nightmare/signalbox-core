---
roadmap:
  updated: 2026-12-13
  milestone: "v1.0.0 — Shared verification contracts"
  state: in-progress
  target: null
  blocked_by: []
---

# Signalbox Core — Roadmap

Progress below records the 2026-12-13 plan. Run the canonical roadmap check with `--render` for current progress.

The first eight slices established the shared package and versioned corpus.
The paired services still need common messages for authority, products, unit orders
and evidence. [SPEC.md](SPEC.md) defines the boundaries. [ROADMAP-LINKS.md](ROADMAP-LINKS.md)
maps the remaining work. No date is committed.

## v1.0.0 — Shared verification contracts

| Feature | Notes | Progress |
|---|---|---|
| ~~Observable shared contracts~~ | Deterministic fixture transcript, stable identities, truthful projections. | F-01: 3/3 slices; acceptance: not-required |
| Trusted versioned operations | Bounded supported operations, capability and explicit trust states. | F-02: 2/6 slices; open: S-09, S-10, S-11, S-12; acceptance: not-required |
| Exact artifact eligibility | Immutable manifests and explicit local/remote execution restrictions. | F-03: 2/4 slices; open: S-10, S-11; acceptance: not-required |
| Fenced attempt authority | Current generations, monotonic authorization and recovery truth. | F-04: 2/4 slices; open: S-09, S-11; acceptance: not-required |
| Complete whole-gate evidence | Receipts and completeness retain the Studio verifier as sole authority. | F-05: 2/3 slices; open: S-12; acceptance: not-required |
| ~~Compatible native consumers~~ | Versioned corpus and exact committed consumer dependencies. | F-06: 1/1 slices; acceptance: accepted; 2026-12-11 agent sign-off (per Greg's ruling waiving human visual sign-off): Control and Worker build and pass their canonical gates against pinned core revision d56f1ca8e8930656581c3bac222c9e1b3608d4fd; live two-host checks remain tracked on F-01 to F-05. |

The [protocol lane](docs/lanes/CORE-PROTOCOL.md) owns all four extensions. Contract
construction lands before consumer implementations. Consumer builds and real-machine
acceptance are evidence requirements, not backward construction edges into Core.

## v1.1.0 — Verification observations

Parked 2026-12-15 ([D-06](DECISIONS.md)): not scheduled. Its slices are in [SLICES.md](SLICES.md#parked).

A waiting job can look stuck when all we know is that its worker is connected.
Expose what changed, how recently it was observed and which evidence is still missing.

| Feature | Notes | Progress |
|---|---|---|
| Advisory capacity by source | A resource shows its last observation, age, eligibility and blockers even when current availability is unknown. | F-07: 0/1 slices; parked: S-13; acceptance: not-required |
| Ordered partition progress | Each attempt distinguishes a new phase or completed test from mere contact, replay and missing updates. | F-08: 0/1 slices; parked: S-14; acceptance: not-required |
| Whole-gate evidence projection | Required and executed work sit beside the reported Studio outcome for the exact candidate and destination. | F-09: 0/1 slices; parked: S-15; acceptance: not-required |
| Observation compatibility corpus | Both consumers can replay the same versioned examples of current, older and invalid reports. | F-10: 0/1 slices; parked: S-16; acceptance: not-required |

After S-12, [the observation handoff](docs/INTEGRATION.md#verification-observations)
takes S-13 through S-16 from one resource to one complete replay. Worker S-40 through
S-42 supply live facts and Control v1.2.0 (from S-99) assembles the Studio view.
Both pin a landed Core revision and check the corpus before integration. Core needs
neither native app to replay fixtures. Observation is optional and cannot reserve
capacity, interrupt a wait, skip a check or certify a run.

## Deliberately not doing

Native UI/services, network connections, key storage, collectors, leases, execution,
artifact cache/transfer and whole-run proof issuance belong to their existing owners.
No store/marketing enrollment, arbitrary shell protocol, remote macOS pointer automation,
worker compilation, releases or automatic benchmark scheduling belongs to this milestone.
