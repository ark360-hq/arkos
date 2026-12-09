# ADR-0009: One CI standard and one aggregation check

**Status:** Accepted

**Date:** 2026-12-09

**Supersedes:** (none)

**Superseded by:** (none)

---

## Context

SPEC-0007 showed that a required status check matches the job `name:`. Long names never become green. Repositories also differ in job ids, and several ship gates still print `REPLACE:` placeholders. A required check that lives inside a called workflow is reported as `caller / called`, which breaks the moment the caller job is renamed.

## Decision

This project will use one stage list (`plan-gate`, `build-gate`, optional `native-build`, optional `preview`, `ship-gate`, `run-readiness`, `conformance`, `ci-result`). `ci-result` is a plain job in `.github/workflows/arkos.yml` and is the aggregation check. Reusable workflows live in this repository and are pinned by commit SHA when another repository calls them. Workflow steps call scripts. `ship-gate` generates a CycloneDX SBOM, runs static checks, and runs `dotnet list package --vulnerable`. It does not deploy.

Applying the `main` ruleset is a repository setting. This decision does not change that setting.

## Consequences

Plus: Developers and CI run `scripts/verify.sh`. A failing gate fails the same way on a laptop and in GitHub.

Plus: Callers can pin a known commit of the reusable workflows.

Minus: `ci-result` must list every blocking job. A new blocking job that is left out of `needs` will not fail the aggregation check.

Minus: The ruleset still requires the checks it required before this change, until the owner updates it after `ci-result` has run on `main`.
