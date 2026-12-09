# Contributing to Signalbox Core

Thanks for looking. Signalbox Core is MIT licensed (see [LICENSE](LICENSE)); anything you
contribute is offered under the same licence.

## The short version

1. Fork the repository and branch from `master`.
2. Make your change, with tests for any behaviour it adds or changes.
3. Run `./test/run.sh test` until it passes.
4. Open a pull request against `master`.

GitHub Actions runs the same `./test/run.sh test` on every pull request. A first-time
contributor's run waits until the maintainer approves it.

## What you need

A Mac with Xcode, whose Swift toolchain supports `swift-tools-version: 6.0`, and `python3` for the fixture-command check. Build output goes to `.build/`.

## How a change lands

You never need to push to `master` or run the maintainer's tooling. Once a pull
request is green and reviewed, the maintainer runs the full gate on their own machines
and lands it. The pull request then shows as merged, or is closed with a note naming
the commit it landed as.

Green CI means the tests passed on GitHub's macOS runner, and nothing more.
It does not prove anything about the native apps that consume this package. Those are
[signalbox-control](https://github.com/Pipe-Nightmare/signalbox-control) and
[signalbox-worker](https://github.com/Pipe-Nightmare/signalbox-worker), and they pin a
Core commit, so a protocol change also needs a change there.

## If you work with an AI agent

`AGENTS.md` and `CLAUDE.md` are written for the maintainer's own agents, and parts of
them describe machines you do not have. Ignore the build lease, `~/BuildDrive`,
`~/.claude/scripts/*` (including `verify-app.sh`) and the push-to-`master` landing
steps: `./test/run.sh test` already does the right thing without them. The product rules in
those files still apply, as do `SPEC.md`, `SLICES.md`, `DECISIONS.md` and `docs/`.
Point your agent at this file first.
