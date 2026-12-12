# Developing Signalbox Core

## Working with this checkout

The supported baseline is macOS 14 or later. Core uses the Swift 6.0 package toolchain;
the native apps require Xcode and their configured signing environment.
The current launchers also depend on the maintainer’s private `~/.claude/scripts` build
and verification tools. Those tools are not bundled here, so a fresh public clone does
not yet provide a standalone build-and-test setup. Read the linked component guide
before running a command; fixture previews do not establish real-host acceptance.

[Documentation index](README.md) · [Contributing](CONTRIBUTING.md)

## Component guide

Shared contracts let the Studio and worker Macs describe the same job without confusing
an observed test result with permission to land work.

**Core fixtures, identities, operation/trust, artifact eligibility, attempt authority, receipt completeness, semantic projections and versioned compatibility corpus implemented:** the Swift package, deterministic JSON command and real
Swift Testing suite are available. Native apps, services and live integration remain
planned; fixture results supply no product acceptance.

- [SPEC.md](../SPEC.md): this repository's scope and observable package behaviour.
- [Canonical architecture](ARCHITECTURE.md): the complete native product contract.
- [Integration map](INTEGRATION.md): actual repository owners and historical umbrella scope.
- [ROADMAP.md](../ROADMAP.md), [SLICES.md](../SLICES.md), [ROADMAP-LINKS.md](../ROADMAP-LINKS.md): planned v1.0.0 construction and separate acceptance.
- [Compatibility corpus](CONTRACT-COMPATIBILITY.md): frozen contract cases, evolution rules and native handoff.
- [CLAUDE.md](../CLAUDE.md): ownership, verification and landing instructions.
- [FIX-BACKLOG.md](../FIX-BACKLOG.md), [ISSUES.md](../ISSUES.md), [DECISIONS.md](../DECISIONS.md): standards gaps, local problems and actual direction.

The public repository is [signalbox-core](https://github.com/Pipe-Nightmare/signalbox-core).
The primary reading checkout is `~/Projects/Signalbox/signalbox-core`; edits belong in an
agent-owned linked worktree under `~/BuildDrive/codex-worktrees`.

[Signalbox Control](https://github.com/Pipe-Nightmare/signalbox-control) owns the Studio
app and control service. [Signalbox Worker](https://github.com/Pipe-Nightmare/signalbox-worker)
owns the menu app and worker service. Existing Python/shell observers and verifier policy
remain in `claude-config`; this package does not duplicate them.

Run `./test/run.sh test` or replay `./test/run.sh fixture Fixtures/active.json
--now-nanoseconds 125` from this checkout. See [the fixture command](FIXTURE-COMMAND.md)
for input/output, injected contracts and leased build storage. Live observations, signed apps, two-host execution,
whole-gate authority, first-look approval and a separate quiet rollout comparison are all
future acceptance, explicitly retained in the canonical architecture.

## GitHub CI

The required `test` check runs on pull requests. Documentation-only changes use a Linux
check, while code and test fixtures use the full gate. Merging to `master` no longer starts
another run.

If two pull requests touch the same code or behaviour and one lands before the other has
tested against it, update the second pull request from `master` and wait for its new
`test` result before merging it. If both have already landed, run the full gate on their
combined tree. From this repository, run:

```sh
gh workflow run ci.yml --ref master
```

Open the dispatched CI run in Actions and check that its commit contains both changes
and that `test on demand` passes.

## Repository hosting

GitHub under [Pipe Nightmare](https://github.com/Pipe-Nightmare) is the authoritative
source for Signalbox Core, Control and Worker. The earlier private GitLab repositories
are retained as migration recovery copies. This is a development preview; publication
does not establish live integration, real-host acceptance or release readiness.
