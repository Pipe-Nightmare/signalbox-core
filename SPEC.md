# Signalbox Core — Specification

Status: S-01..S-08 shared contracts and versioned corpus implemented; actual consumer
and product acceptance remain pending. This internal shared Swift package belongs to the
three-repository Signalbox product. The [canonical architecture](docs/ARCHITECTURE.md)
wins on product behaviour; this file assigns its contracts to the core owner.

## Ownership and boundaries

Core owns protocol and trust/identity models, immutable artifact descriptions, pure job
and attempt state, result requirements and pure presentation projections. It owns no
native window, persistent service, transport connection, secure key storage, filesystem
collector, artifact transfer/cache, process launcher or lease acquisition. Those effects
belong to the native services or the existing `claude-config` integration.

S-01 establishes root `Package.swift`, `Sources/SignalboxCore/`,
`Sources/SignalboxFixture/`, `Tests/SignalboxCoreTests/` and the leased `test/run.sh`
launcher. Later uncompleted slice paths remain planned. Swift Testing is the package
test framework; [the fixture command](docs/FIXTURE-COMMAND.md) documents its stable seams.
The fixture command is a permanent developer inspection tool, not temporary app wiring.

## Observable skeleton and seams

A developer can replay one fixture and inspect stable JSON showing a Studio resource,
one correlated job and its source freshness. Empty and unreadable input have distinct
outputs. The first slice establishes injected monotonic clock, filesystem roots, process
identities, transport and artifact-executor contracts before later logic needs them.
All doubles are in-memory or rooted in a supplied temporary directory; reading a fixture
must never spawn Xcode, fetch Git, boot a simulator or alter lease state.

The package has no UI: a deterministic fixture transcript is the end-to-end visible
package path. Control's native Studio window remains the first native product skeleton.
There is no cost report or whole-scene benchmark yet, and no per-slice timing requirement.
The representative real rollout comparison belongs to separate acceptance in the
[canonical rollout contract](docs/ARCHITECTURE.md#rollout-and-acceptance).

## Correlation and observation

Implement [stable correlation](docs/ARCHITECTURE.md#stable-correlation), including controller
epoch, job/candidate/batch/attempt metadata, machine installation UUID, boot generation,
process start identity and machine-qualified resources. Slice IDs alone are never global
identities. Explicit, inferred and unknown work links remain distinguishable.

Snapshots carry generation/sequence and observed/received time. Order and freshness use
receipt/monotonic time, never cross-machine wall-clock order. Lost or out-of-order deltas
request a full snapshot. Preserve last-known values and age for unreadable/stale sources.
The native collector's read-only safety is verified by its owner, not asserted by decoding.

## Trusted versioned operations

Implement pure models for the [enrolment contract](docs/ARCHITECTURE.md#worker-enrolment):
versioned bounded frames, supported operations, exact capabilities, pairing approval,
pinned identities, revocation and one-controller ownership. Unknown majors and malformed
messages fail closed. Core accepts no arbitrary shell command operation. Real mutual TLS,
Bonjour/manual address discovery, XPC client checks, cryptographic identity validation and
secure storage are service responsibilities; fixture trust states cannot prove them.

## Artifact and eligibility contracts

Implement the [artifact contract](docs/ARCHITECTURE.md#artifact-contract): content hashes,
exact candidate tree, plan/configuration, SDK/architecture, exact Xcode build, declared
paths, required bundles/resources and partition selection. Express incompatible, missing
and unverified states concretely. Workers never resolve packages or rebuild products.

Pure path policy rejects traversal, absolute undeclared paths and escaping link targets;
actual extraction, atomic cache insertion, signature checks and disk cleanup are Worker
responsibilities. Root identity, immutable entries and active pins are contract inputs.
Remote unit, remote simulator UI, local pointer UI and attached physical-device execution
are distinct eligibility kinds. Hardware/path-sensitive suites stay local until proved.

## Attempt authority and recovery

Implement the [failure/recovery model](docs/ARCHITECTURE.md#failure-and-recovery): controller
epoch and attempt generation fencing, monotonic renewable authorization, pause/drain,
quarantine and cleanup-unconfirmed states. A stale success cannot satisfy a newer attempt.
The product defaults remain 10-second heartbeats, stale at 30 seconds, unavailable at 60,
and renewable authorization expiry after 90; injected-clock tests verify transitions,
not machine speed. Normal local lease waits keep their ticket without new deadlines.

Pure transitions distinguish a real test failure from infrastructure-inconclusive work.
Only the latter or never-started work is eligible for automatic reassignment. Existing
valid partition evidence survives unrelated worker loss. Services own journals, process
groups, cancellation, reconnection and owned-claim cleanup; a state value is not proof
that a process stopped or a claim became free.

## Results and presentation

Implement [result authority](docs/ARCHITECTURE.md#result-authority): receipts identify
manifest, candidate, configuration, current generation, environment and exact expected
coverage. Missing, zero-test, all-skipped, unexpected or overlapping coverage cannot
silently pass. Preserve the existing skip/completeness semantics from the verifier.
Core evaluates structured evidence; only Studio's existing verifier parses real results
and issues whole-run proof. Exit meanings remain 0 passed, 1 failed, 2 unable to verify.

Pure projections preserve [two queue kinds](docs/ARCHITECTURE.md#two-different-queues),
resource identity, parent/child accounting and source uncertainty. A gate is counted once;
claims reflect actual resources without duplicate nested ownership. Tests passed, gate
passed, remotely landed and accepted remain separate states. Only an actual runner
remote-ancestry observation can supply landed evidence. Presentation emits semantic values
and string keys; native apps own en/es/de/fr/ja catalog and accessibility rendering.

The [ordered readiness extension](docs/READINESS-CONTRACT.md) closes the missing structured
report/full-response wire path with pure protocol 1.1 values; actual native routing and
authoritative observation remain consumer work.

The [stable admission extension](docs/ADMISSION-CONTRACT.md) supplies pure protocol 1.2
acquire/poll/cancel-reservation/release exchanges with exact attempt/resource correlation;
actual authenticated routing, durable ownership and lease effects remain native/backend work.

## Compatibility and acceptance

The [versioned canonical fixture corpus and compatibility rules](docs/CONTRACT-COMPATIBILITY.md)
are implemented by S-08. Consumers pin an
actual committed core revision and reuse the same contracts rather than copy types.
Breaking public changes require compatible evolution or coordinated consumer landings
and explicit outstanding consumers. A core suite passing is not a consumer build pass.

[ROADMAP-LINKS.md](ROADMAP-LINKS.md) keeps every feature's construction and acceptance
pending. Required acceptance includes both native consumers against the pinned revision,
a real source-to-card correlation/freshness journey, signed paired hosts, matching artifact
hashes, one-worker admission, real mixed local/remote complete gate, old-attempt rejection
and unchanged runner landing authority. Native UI first-look approval, service lifecycle
and the quiet rollout experiment remain separately required product acceptance under the
canonical architecture. The original onboarding cut authorized plans only; the subsequent construction task
authorizes local implementation and verified remote landing. App/service installation,
live remote enablement, external uploads and releases require their own scope.
