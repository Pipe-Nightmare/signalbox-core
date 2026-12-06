# Signalbox Core

Shared contracts let the Studio and worker Macs describe the same job without confusing
an observed test result with permission to land work.

**Core fixtures, identities, operation/trust, artifact eligibility, attempt authority, receipt completeness, semantic projections and versioned compatibility corpus implemented:** the Swift package, deterministic JSON command and real
Swift Testing suite are available. Native apps, services and live integration remain
planned; fixture results supply no product acceptance.

- [SPEC.md](SPEC.md): this repository's scope and observable package behaviour.
- [Canonical architecture](docs/ARCHITECTURE.md): the complete native product contract.
- [Integration map](docs/INTEGRATION.md): actual repository owners and historical umbrella scope.
- [ROADMAP.md](ROADMAP.md), [SLICES.md](SLICES.md), [ROADMAP-LINKS.md](ROADMAP-LINKS.md): planned v1.0.0 construction and separate acceptance.
- [Compatibility corpus](docs/CONTRACT-COMPATIBILITY.md): frozen contract cases, evolution rules and native handoff.
- [CLAUDE.md](CLAUDE.md): ownership, verification and landing instructions.
- [FIX-BACKLOG.md](FIX-BACKLOG.md), [ISSUES.md](ISSUES.md), [DECISIONS.md](DECISIONS.md): standards gaps, local problems and actual direction.

The private remote is [signalbox-core](https://gitlab.com/tools5921030/signalbox/signalbox-core).
The primary reading checkout is `~/Projects/Signalbox/signalbox-core`; edits belong in an
agent-owned linked worktree under `~/BuildDrive/codex-worktrees`.

[Signalbox Control](https://gitlab.com/tools5921030/signalbox/signalbox-control) owns the Studio
app and control service. [Signalbox Worker](https://gitlab.com/tools5921030/signalbox/signalbox-worker)
owns the menu app and worker service. Existing Python/shell observers and verifier policy
remain in `claude-config`; this package does not duplicate them.

Run `./test/run.sh test` or replay `./test/run.sh fixture Fixtures/active.json
--now-nanoseconds 125` from this checkout. See [the fixture command](docs/FIXTURE-COMMAND.md)
for input/output, injected contracts and leased build storage. Live observations, signed apps, two-host execution,
whole-gate authority, first-look approval and a separate quiet rollout comparison are all
future acceptance, explicitly retained in the canonical architecture.
