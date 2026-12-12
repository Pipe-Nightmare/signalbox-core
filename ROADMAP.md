---
roadmap:
  updated: 2026-12-11
  milestone: "v1.0.0 — Shared verification contracts"
  state: in-progress
  target: null
  blocked_by: []
---

# Signalbox Core — Roadmap

Progress below records the state at the tracker layout change. Run the canonical roadmap check with `--render` for current progress.

All eight shared-contract construction slices are complete, including the versioned
corpus; all product acceptance remains pending. No date is committed. This milestone builds
the shared package's observable contract path; it neither releases apps nor enables remote
execution. [SPEC.md](SPEC.md) wins; [ROADMAP-LINKS.md](ROADMAP-LINKS.md) retains full scope.

## v1.0.0 — Shared verification contracts

| Feature | Notes | Progress |
|---|---|---|
| ~~Observable shared contracts~~ | Deterministic fixture transcript, stable identities, truthful projections. | F-01: 3/3 slices; acceptance: not-required |
| ~~Trusted versioned operations~~ | Bounded supported operations, capability and explicit trust states. | F-02: 2/2 slices; acceptance: not-required |
| ~~Exact artifact eligibility~~ | Immutable manifests and explicit local/remote execution restrictions. | F-03: 2/2 slices; acceptance: not-required |
| ~~Fenced attempt authority~~ | Current generations, monotonic authorization and recovery truth. | F-04: 2/2 slices; acceptance: not-required |
| ~~Complete whole-gate evidence~~ | Receipts and completeness retain the Studio verifier as sole authority. | F-05: 2/2 slices; acceptance: not-required |
| ~~Compatible native consumers~~ | Versioned corpus and exact committed consumer dependencies. | F-06: 1/1 slices; acceptance: accepted; 2026-12-11 agent sign-off (per Greg's ruling waiving human visual sign-off): Control and Worker build and pass their canonical gates against pinned core revision d56f1ca8e8930656581c3bac222c9e1b3608d4fd; live two-host checks remain tracked on F-01 to F-05. |

All eight Core construction slices are complete, including the frozen versioned corpus.
There is no remaining eligible Core construction slice in this milestone. Contract
construction lands before consumer implementations. Consumer builds and real-machine
acceptance are evidence requirements, not backward construction edges into Core.

## Deliberately not doing

Native UI/services, network connections, key storage, collectors, leases, execution,
artifact cache/transfer and whole-run proof issuance belong to their existing owners.
No store/marketing enrollment, arbitrary shell protocol, remote macOS pointer automation,
worker compilation, releases or automatic benchmark scheduling belongs to this milestone.
