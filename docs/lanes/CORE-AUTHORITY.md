# CORE-AUTHORITY

Pending and landed lists below record the state at the layout change. Consult the live slice and issue records for current status.

## Lane ownership

| Lane | Slices in order | Exclusive source and test ownership | Entry and handoff |
|---|---|---|---|
| CORE-AUTHORITY | S-05, S-06 | `Sources/SignalboxCore/AttemptState.swift`, `Sources/SignalboxCore/Authority.swift`, `Sources/SignalboxCore/ResultReceipt.swift`, `Sources/SignalboxCore/Completeness.swift`; `Tests/SignalboxCoreTests/AttemptStateTests.swift`, `Tests/SignalboxCoreTests/ResultCompletenessTests.swift` | Requires landed S-04. Land S-05's fencing before S-06; land S-06's evidence contract before CORE-PRESENTATION. |
