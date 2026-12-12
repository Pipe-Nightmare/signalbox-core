# CORE-PROTOCOL

Pending and landed lists below record the state at the layout change. Consult the live slice and issue records for current status.

## Lane ownership

| Lane | Slices in order | Exclusive source and test ownership | Entry and handoff |
|---|---|---|---|
| CORE-PROTOCOL | S-03, S-04 | `Sources/SignalboxCore/Protocol.swift`, `Sources/SignalboxCore/Trust.swift`, `Sources/SignalboxCore/Capabilities.swift`, `Sources/SignalboxCore/ArtifactManifest.swift`, `Sources/SignalboxCore/Eligibility.swift`; `Tests/SignalboxCoreTests/ProtocolTrustTests.swift`, `Tests/SignalboxCoreTests/ArtifactEligibilityTests.swift` | Requires landed S-02. Land S-03's operations/capabilities before S-04; land S-04's manifests before CORE-AUTHORITY. |
