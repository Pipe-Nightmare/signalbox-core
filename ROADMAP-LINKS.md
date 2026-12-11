# Signalbox Core — Roadmap links

Stable features map to the complete local construction set. Every acceptance state is
pending; source publication and fixture suites cannot manufacture native or live proof.
S-01..S-08 contract construction is complete. The versioned corpus preserves earlier
fixture semantics; every native, real-machine and product acceptance requirement below
remains pending. No feature or milestone is complete from construction alone.

```json
{
  "version": 1,
  "features": [
    {
      "id": "F-01",
      "milestone": "v1.0.0 \u2014 Shared verification contracts",
      "title": "Observable shared contracts",
      "slices": [
        "S-01",
        "S-02",
        "S-07"
      ],
      "remaining": [],
      "acceptance": {
        "state": "pending",
        "evidence": "Both native consumers render the same pinned fixture and a real correlated source without replacing stale values with idle."
      }
    },
    {
      "id": "F-02",
      "milestone": "v1.0.0 \u2014 Shared verification contracts",
      "title": "Trusted versioned operations",
      "slices": [
        "S-03",
        "S-08"
      ],
      "remaining": [],
      "acceptance": {
        "state": "pending",
        "evidence": "Signed Control and Worker reject unpaired/revoked peers and an unsupported protocol major over the real connection."
      }
    },
    {
      "id": "F-03",
      "milestone": "v1.0.0 \u2014 Shared verification contracts",
      "title": "Exact artifact eligibility",
      "slices": [
        "S-04",
        "S-08"
      ],
      "remaining": [],
      "acceptance": {
        "state": "pending",
        "evidence": "Both hosts record the same actual product digest and exact Xcode/runtime compatibility; no worker compile or resolution occurs."
      }
    },
    {
      "id": "F-04",
      "milestone": "v1.0.0 \u2014 Shared verification contracts",
      "title": "Fenced attempt authority",
      "slices": [
        "S-05",
        "S-08"
      ],
      "remaining": [],
      "acceptance": {
        "state": "pending",
        "evidence": "Real disconnect/restart/reassignment rejects old-attempt success and retains uncertain cleanup as unavailable."
      }
    },
    {
      "id": "F-05",
      "milestone": "v1.0.0 \u2014 Shared verification contracts",
      "title": "Complete whole-gate evidence",
      "slices": [
        "S-06",
        "S-08"
      ],
      "remaining": [],
      "acceptance": {
        "state": "pending",
        "evidence": "A real mixed local/remote complete gate and deliberate failing/zero-test cases preserve existing verifier verdict and landing authority."
      }
    },
    {
      "id": "F-06",
      "milestone": "v1.0.0 \u2014 Shared verification contracts",
      "title": "Compatible native consumers",
      "slices": [
        "S-08"
      ],
      "remaining": [],
      "acceptance": {
        "state": "accepted",
        "evidence": "2026-12-11 agent sign-off (per Greg's ruling waiving human visual sign-off): Control and Worker build and pass their canonical gates against pinned core revision d56f1ca8e8930656581c3bac222c9e1b3608d4fd; live two-host checks remain tracked on F-01 to F-05."
      }
    }
  ],
  "slice_only": {}
}
```

Reconcile with app-standards `hooks/roadmap-links.rb` from the owned worktree after each
construction change. Never mark a feature complete from a package pass or from a queued
consumer; preserve real-machine, native lifecycle and visual evidence separately in the
owning repositories. [INTEGRATION.md](docs/INTEGRATION.md) records cross-repo scope.
