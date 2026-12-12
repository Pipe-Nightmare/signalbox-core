# CORE-FOUNDATION

Pending and landed lists below record the state at the layout change. Consult the live slice and issue records for current status.

## Lane ownership

| Lane | Slices in order | Exclusive source and test ownership | Entry and handoff |
|---|---|---|---|
| CORE-FOUNDATION | S-01, S-02 | `Package.swift`, `Sources/SignalboxCore/FixtureContracts.swift`, `Sources/SignalboxCore/Identity.swift`, `Sources/SignalboxCore/Snapshot.swift`; `Tests/SignalboxCoreTests/FixtureTests.swift`, `Tests/SignalboxCoreTests/IdentitySnapshotTests.swift`; `test/run.sh` | S-01 starts without a prerequisite. Land S-01's seams before S-02; land S-02's identities/snapshots before CORE-PROTOCOL. |
