# Versioned shared corpus

The committed corpus lets both native consumers check the same meanings before they
change their exact Core dependency. Package replay supplies no native or live acceptance.

`Tests/SignalboxCoreTests/Fixtures/ContractV1/corpus.json` declares major 1, minor 0,
revision `contract-v1.0.0`, and the full S-07 commit used to author it:
`4b9d449e6f9de4c06caa5d7ac65bbccff2aa322d`. This is input provenance, not an
assertion about the executing binary. Record the actual final Core commit separately
when pinning a consumer. The S-08 landing commit is recorded by Git and the worker receipt;
a commit cannot embed its own hash. The transcript never runs Git or trusts this field
as authentication. Metadata is validated before being reflected.

The corpus reuses `InspectionFixture`, `SnapshotFixture`, `ProtocolFixture`,
`ArtifactFixture`, `AttemptFixture`, `ResultFixture`, and `PresentationFixture` directly
through `ContractFixture`. Its nine named cases each carry their own injected monotonic
clock. `expected.json` was captured from the unchanged S-07 executable and existing
fixtures, with only source paths normalized to `/contract-v1/<case-id>.json`.
It preserves protocol trust/version rejection, artifact digest and exact environment
binding, late-attempt rejection and cleanup quarantine, complete/failed/inconclusive
coverage, and source-aware resource projections. Pins and raw protocol frames stay
redacted through the existing `ProtocolTranscript`. Fixture identities are synthetic.

Run from an owned Core worktree:

```sh
./test/run.sh fixture compatibility Tests/SignalboxCoreTests/Fixtures/ContractV1/corpus.json --now-nanoseconds 0
./test/run.sh fixture compatibility Tests/SignalboxCoreTests/Fixtures/ContractV1/unsupported-major.json --now-nanoseconds 0
./test/run.sh test --filter CompatibilityTests --enable-code-coverage
```

The first command emits `CompatibilityTranscript` schema version 1, supported major,
corpus revision/provenance, and typed case outputs. The second emits `unsupportedVersion`
with no case replay. An inspection exit of zero means JSON was produced, including
rejections; it is never a gate verdict. Case clocks override the outer clock intentionally.
Malformed/unreadable corpus inputs remain explicit issues, and nested unknown fixture
versions retain their existing rejection transcripts. Unknown enum cases and missing
required fields fail closed. Empty or duplicate cases and unsafe identifiers reject.
Only the single supplied corpus file is read; child replay uses typed in-memory inputs,
never referenced files, transport, artifact execution, leases or remote processes.

## Evolution rules

- Existing major-1 inputs and frozen expected meanings must keep replaying. Nonnegative
  future minor versions and unknown optional fields may be accepted only when ignoring
  them preserves existing semantics. An added mandatory authority, capability, security
  or completeness requirement is incompatible and requires a new major.
- Renaming/removing required fields, enum cases or public symbols, changing verdict or
  identity meaning, weakening binding/fencing, or changing existing optional-field
  defaults is breaking. Add compatible declarations first or coordinate a new major
  and record every consumer still outstanding. Never rewrite golden outputs merely
  to make a regression green. New cases can be added with reviewed expected evidence;
  retain the historical corpus/revision when the contract major changes.
- Protocol frame major, nested fixture `version`, corpus major, transcript schema
  `version`, and the full Git commit are separate. A supported corpus does not make an
  unsupported nested message valid. These fixtures carry no permission or final proof.
- Consumers import `SignalboxCore`, pin the exact landed Git revision, and reuse the
  shared corpus as inputs. They must not copy Swift schemas or claim their build was
  checked because Core's package tests passed. No existing public API changed in S-08.

## Native handoff and outstanding acceptance

The presentation seam remains `PresentationPolicy.project([PresentationSource])` yielding
`PresentationProjection`; supply aged `SourceSnapshot` values from `SourceSnapshotReducer`
and coherent source annotations. The public S-07 projections and all prior fixture modes
retain their version-1 formats. New S-08 seams are `ContractCorpus`, `ContractCorpusCase`,
`ContractFixture`, `ContractReplayOutput`, `ContractCaseReplay`, `CompatibilityTranscript`,
and `FixtureEnvironment.replayCompatibility`.

Control's existing native launcher is `./test/run.sh`, which delegates to the canonical
`~/.claude/scripts/verify-app.sh --repo <owned-Control-worktree> --platform macos`.
Worker's native gate is `~/.claude/scripts/verify-app.sh --repo <owned-Worker-worktree>`;
its owner establishes and records the scheme/launcher. Both commands must run in their
respective owned consumer checkouts after pinning the final landed Core revision. They
were not run by Core S-08. Worker S-01 is concurrently consuming the already landed S-07
commit above; that dependency is not an S-08 consumer pass. Pending owner records must
name actual consumer commit, exact Core commit, command, outcome and evidence.

Both native gates, signed paired hosts, real artifact/environment checks, failure/restart
recovery, a real complete mixed gate, unchanged runner authority, lifecycle, visual
first-look approval and rollout measurements remain pending in the owning plans and
`ROADMAP-LINKS.md`. They are acceptance evidence, not backward Core construction edges.

## Additive readiness handoff (B-01)

[The ordered readiness extension](READINESS-CONTRACT.md) adds explicit protocol 1.1
context/report operations and a pure local-receipt receiver. The 1.0 initializers,
operations and frozen ContractV1 corpus retain their existing meanings. Native consumers
must update exhaustive enum switches, explicitly enable 1.1 only at upgraded endpoints,
and pin the actual landed Core revision. Unknown operations/fields fail closed; package
replay is no consumer or real-host acceptance. See that handoff for the exact mapping
from the preserved Worker candidate and required Control endpoint work.

## Additive admission handoff (B-02)

[Stable admission exchanges](ADMISSION-CONTRACT.md) add explicit protocol 1.2 request/reply
values and a pure bounded response correlator. The 1.0 default and operations, 1.1 readiness
traffic and frozen ContractV1 corpus are unchanged. Consumers update exhaustive switches,
explicitly enable 1.2 at both authenticated endpoints, pin the actual landed Core revision
and run their native gates. Unknown extensions fail closed. Visible tickets are opaque
correlation handles, never private backend tokens or execution/cleanup authority. The
handoff records exact backend mapping, replay/freshness rules and pending consumer/host
acceptance. No version queue, native effect or acceptance change is introduced.

## Kept results across controller restarts (B-03)

[D-05](../DECISIONS.md) lets `ResultCompletenessPolicy` count a partition whose current
attempt is a reported result kept from an earlier epoch of the gate's own controller machine,
instance and run ID, so a gate interrupted by a Control restart can complete. Earlier revisions
refused such a request as `invalidRequirements`. The attempt must still be the partition's
named current attempt with a matching receipt and a single reported record, and no attempt of
that partition may have a newer generation or a later epoch. Another machine, instance or run
ID, or an epoch after the gate's, is still refused, and `AttemptAuthority` fencing is
unchanged. No public declaration, receipt field or fixture version changed, and every frozen
ContractV1 input keeps its expected output, since none of them names an earlier epoch.
Consumers that keep results across a restart pin the landed Core revision.
