<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/brand/signalbox-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="docs/brand/signalbox-light.png">
  <img src="docs/brand/signalbox-light.png" alt="Signalbox routed S logo" width="112" height="112">
</picture>

# Signalbox Core

**A shared language for distributed verification.**

Swift contracts, state models and deterministic fixtures for a fleet of Macs.

<p>
    <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&amp;labelColor=24292f" alt="Swift 6.0">
    <img src="https://img.shields.io/badge/macOS-14%2B-59636e?style=flat-square&amp;labelColor=24292f" alt="macOS 14 and later">
    <img src="https://img.shields.io/badge/status-in%20development-8064b8?style=flat-square&amp;labelColor=24292f" alt="Status: in development">
</p>

[Documentation](docs/README.md) · [Design](docs/ARCHITECTURE.md) · [Roadmap](ROADMAP.md)

</div>

---

Signalbox is being built to share test execution across Macs while one controller keeps the final result. Core gives every component the same view of jobs, machines and evidence.

- **Identity** — connect each job, machine and attempt.
- **Trust** — describe pairing, compatible artifacts and authorised work.
- **Evidence** — keep complete results, failures and missing observations distinct.

### Development preview

The shared package and fixture runner are implemented. Native integration and real two-Mac verification remain in development.
Setup, implementation notes and current limitations live in the [documentation](docs/README.md).

---

<p align="center">
  <sub>PART OF SIGNALBOX</sub><br>
  <a href="https://github.com/Pipe-Nightmare/signalbox-core"><strong>Core</strong></a> · <a href="https://github.com/Pipe-Nightmare/signalbox-control">Control</a> · <a href="https://github.com/Pipe-Nightmare/signalbox-worker">Worker</a>
</p>
