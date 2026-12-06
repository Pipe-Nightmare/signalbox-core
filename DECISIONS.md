# Signalbox Core — Decisions

Actual direction is recorded below as a paraphrase, not an invented quotation. IDs are
permanent and local. No unanswered product ruling is required to begin the first slice.
The source design's requirements remain in [ARCHITECTURE.md](docs/ARCHITECTURE.md).

## D-01 · Which repository owns the shared contracts? — RESOLVED

**RESOLVED 2026-12-05 by Greg's onboarding direction:** create Signalbox Core,
Signalbox Control and Signalbox Worker as separate private internal-tool repositories.
Core owns shared protocol, identities, manifests, trust and pure state/presentation models.

**Superseded alternative:** the original Buildroom design proposed one Tools repository
containing both apps, services and package. The later explicit three-repository direction
replaces that proposal; retain the native product contract without duplicating that build.
See [INTEGRATION.md](docs/INTEGRATION.md) for ownership of the umbrella S-68..S-83 scope.

## D-02 · Does this cut build or install the product? — RESOLVED

**RESOLVED 2026-12-05 by Greg's task scope:** onboard each repository and write its roadmap
and complete slice briefs. All construction and acceptance stay pending.

**Excluded alternative:** implementing Swift/package targets, installing services or calling
fixture results real-machine acceptance would exceed this planning task. No new product
rule, shipping date, external identity, release or user approval is inferred here.

## D-03 · Where is the public project hosted? — RESOLVED

**RESOLVED 2026-12-06 by Greg:** move Signalbox from GitLab to public GitHub
repositories owned by Pipe Nightmare (`Pipe-Nightmare`). Preserve the three repository
owners and their existing histories. GitHub becomes authoritative; the private GitLab
repositories remain recovery copies. Local Git operations use the authorised SSH account.
This supersedes the earlier private-hosting direction without changing construction,
verification, installation or product-acceptance requirements.
