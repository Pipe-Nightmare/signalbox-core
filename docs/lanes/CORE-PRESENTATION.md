# CORE-PRESENTATION

Pending and landed lists below record the state at the layout change. Consult the live slice and issue records for current status.

## Lane ownership

| Lane | Slices in order | Exclusive source and test ownership | Entry and handoff |
|---|---|---|---|
| CORE-PRESENTATION | S-07 | `Sources/SignalboxCore/Presentation.swift`; `Tests/SignalboxCoreTests/PresentationTests.swift` | Requires landed S-06. Hand off semantic projections and golden transcript changes at landed S-07. |

## Verification observations

After S-12, take S-13’s new `Sources/SignalboxCore/CapacityObservation.swift` and
`Tests/SignalboxCoreTests/CapacityObservationTests.swift`. Hand off source age and
eligibility semantics to CORE-PROTOCOL. After S-14, take S-15’s new
`Sources/SignalboxCore/GateEvidenceProjection.swift` and
`Tests/SignalboxCoreTests/GateEvidenceProjectionTests.swift`. Consume the existing
CORE-AUTHORITY policy unchanged. Pass the combined examples to CORE-COMPATIBILITY.
