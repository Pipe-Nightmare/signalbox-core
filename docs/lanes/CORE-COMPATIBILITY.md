# CORE-COMPATIBILITY

Pending and landed lists below record the state at the layout change. Consult the live slice and issue records for current status.

## Lane ownership

| Lane | Slices in order | Exclusive source and test ownership | Entry and handoff |
|---|---|---|---|
| CORE-COMPATIBILITY | S-08 | `Tests/SignalboxCoreTests/Fixtures/ContractV1/`, `Tests/SignalboxCoreTests/CompatibilityTests.swift`; `docs/CONTRACT-COMPATIBILITY.md` | Requires landed S-03/S-04/S-05/S-06/S-07. Freeze the versioned corpus for pinned native consumers; actual consumer acceptance remains pending evidence. |

## Verification observations

After S-15, take S-16’s new `Tests/SignalboxCoreTests/Fixtures/ObservationsV1/`,
`Tests/SignalboxCoreTests/CompatibilityTests.swift`, `Sources/SignalboxCore/Compatibility.swift`
and `docs/CONTRACT-COMPATIBILITY.md`. Reuse the existing compatibility command.
Freeze reviewed examples separately from ContractV1 for both consumer pins.
