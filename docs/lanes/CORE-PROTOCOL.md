# CORE-PROTOCOL

Pending and landed lists below record the state at the layout change. Consult the live slice and issue records for current status.

## Lane ownership

| Lane | Slices in order | Exclusive source and test ownership | Entry and handoff |
|---|---|---|---|
| CORE-PROTOCOL | S-03, S-04 | `Sources/SignalboxCore/Protocol.swift`, `Sources/SignalboxCore/Trust.swift`, `Sources/SignalboxCore/Capabilities.swift`, `Sources/SignalboxCore/ArtifactManifest.swift`, `Sources/SignalboxCore/Eligibility.swift`; `Tests/SignalboxCoreTests/ProtocolTrustTests.swift`, `Tests/SignalboxCoreTests/ArtifactEligibilityTests.swift` | Requires landed S-02. Land S-03's operations/capabilities before S-04; land S-04's manifests before CORE-AUTHORITY. |

## Paired exchanges

After S-08, one writer extends `Sources/SignalboxCore/Protocol.swift` and
`Tests/SignalboxCoreTests/ProtocolTrustTests.swift` at a time. This lane also owns
`PairedAuthority.swift`, `ProductTransfer.swift`, `UnitOrder.swift` and
`EvidenceExchange.swift` under `Sources/SignalboxCore/` and their matching
`*Tests.swift` under `Tests/SignalboxCoreTests/`. Consume CORE-AUTHORITY’s landed
policies unchanged. Preserve the compatibility corpus and existing operation encodings.
Hand off the minimum protocol version, redacted vectors and exact landed revision
[after each exchange](../INTEGRATION.md#paired-exchanges).

## Verification observations

After S-13, take S-14’s `Sources/SignalboxCore/PartitionProgress.swift`,
`Tests/SignalboxCoreTests/PartitionProgressTests.swift` and the same exclusive
codec and operation inventory paths as the paired exchanges. Freeze the minimum
negotiated minor and gap recovery vectors before CORE-PRESENTATION takes S-15.
