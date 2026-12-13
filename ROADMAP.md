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

## Deliberately not doing

Native UI/services, network connections, key storage, collectors, leases, execution,
artifact cache/transfer and whole-run proof issuance belong to their existing owners.
No store/marketing enrollment, arbitrary shell protocol, remote macOS pointer automation,
worker compilation, releases or automatic benchmark scheduling belongs to this milestone.
