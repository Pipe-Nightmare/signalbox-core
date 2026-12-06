---
roadmap:
  updated: 2026-12-06
  milestone: "v1.0.0 — Shared verification contracts"
  state: in-progress
  target: null
  blocked_by: []
---

# Signalbox Core — Roadmap

S-01/S-02 fixtures/identities and S-03 operation/trust plus S-04 artifact/eligibility and S-05 attempt authority plus S-06 receipt/completeness and S-07 semantic presentation construction are complete; remaining construction and all product acceptance
are pending. No date is committed. This milestone builds
the shared package's observable contract path; it neither releases apps nor enables remote
execution. [SPEC.md](SPEC.md) wins; [ROADMAP-LINKS.md](ROADMAP-LINKS.md) retains full scope.

## v1.0.0 — Shared verification contracts

| Feature | Notes | Progress |
|---|---|---|
| Observable shared contracts | Deterministic fixture transcript, stable identities, truthful projections. | F-01: 3/3 slices; acceptance: pending; Both native consumers render the same pinned fixture and a real correlated source without replacing stale values with idle. |
| Trusted versioned operations | Bounded supported operations, capability and explicit trust states. | F-02: 1/2 slices; open: S-08; acceptance: pending; Signed Control and Worker reject unpaired/revoked peers and an unsupported protocol major over the real connection. |
| Exact artifact eligibility | Immutable manifests and explicit local/remote execution restrictions. | F-03: 1/2 slices; open: S-08; acceptance: pending; Both hosts record the same actual product digest and exact Xcode/runtime compatibility; no worker compile or resolution occurs. |
| Fenced attempt authority | Current generations, monotonic authorization and recovery truth. | F-04: 1/2 slices; open: S-08; acceptance: pending; Real disconnect/restart/reassignment rejects old-attempt success and retains uncertain cleanup as unavailable. |
| Complete whole-gate evidence | Receipts and completeness retain the Studio verifier as sole authority. | F-05: 1/2 slices; open: S-08; acceptance: pending; A real mixed local/remote complete gate and deliberate failing/zero-test cases preserve existing verifier verdict and landing authority. |
| Compatible native consumers | Versioned corpus and exact committed consumer dependencies. | F-06: 0/1 slices; open: S-08; acceptance: pending; Control and Worker both build and pass their canonical gates against the recorded committed core revision; actual native/live/visual acceptance remains separately required. |

The next eligible slice is S-08, freezing the compatible versioned contract corpus. Contract
construction lands before consumer implementations. Consumer builds and real-machine
acceptance are evidence requirements, not backward construction edges into Core.

## Deliberately not doing

Native UI/services, network connections, key storage, collectors, leases, execution,
artifact cache/transfer and whole-run proof issuance belong to their existing owners.
No store/marketing enrollment, arbitrary shell protocol, remote macOS pointer automation,
worker compilation, releases or automatic benchmark scheduling belongs to this milestone.
