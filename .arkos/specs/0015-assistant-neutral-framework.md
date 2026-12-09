---
id: SPEC-0015
slug: assistant-neutral-framework
title: Assistant-neutral framework and CI/CD standard
status: Approved
owner: "@ark360-hq"
created: 2026-12-09
touches-personal-data: false
trust-boundaries-crossed: false
linked-adrs: [ADR-0008, ADR-0009]
linked-threat-model: null
---

# SPEC-0015: Assistant-neutral framework and CI/CD standard

GitHub issue: [#30](https://github.com/ark360-hq/arkos/issues/30).

## Problem

ARK OS rules, spec workflow, and CI gates are spread across assistant-specific files and a workflow whose ship gate still prints `REPLACE:` placeholders. A check that is true only inside one assistant can drift, and a required check that calls a model would make merge depend on that model. The repository needs one canonical instruction file, thin pointers for Claude Code and for Cursor or Grok Build, scripts that CI and a developer both run, and one aggregation check that does not call a model.

Opening this pull request was approved. Merging it, and any ruleset change, was not.

## Out of scope

1. Merging this pull request, enabling auto-merge, or changing rulesets or branch protection.
2. Adopting the standard in any other repository.
3. Enabling `native-build`, hosting SDK binaries, or applying infrastructure.
4. Rewriting historical em dashes in `docs/framework.md` (SPEC-0001).
5. Deleting or gutting `.claude/` files or the Claude session notes in `CLAUDE.md`.
6. Calling an AI model from CI, including an optional model job. There is none.

## Requirements

### Ubiquitous (always true, no trigger)

> REQ-001: The system shall keep canonical instructions in `AGENTS.md`, and `CLAUDE.md` and `.cursor/rules/arkos.mdc` shall reference `AGENTS.md` without exceeding 40 and 60 lines.

> REQ-002: The system shall provide `scripts/verify.sh` with `--gates`, `--lint`, `--build`, `--test`, `--audit`, `--sbom`, and `--native`, and `make verify`, `make gates`, and `make conformance`.

> REQ-003: The workflow `.github/workflows/arkos.yml` shall contain the jobs `plan-gate`, `build-gate`, `ship-gate`, `run-readiness`, `conformance`, and `ci-result`, and `ci-result` shall be a plain job in that file.

> REQ-004: `docs/reporting.md` and `.github/pull_request_template.md` shall include the sections Implemented, CI/CD, Blocked or failing, Recommended next steps, and Next.

> REQ-005: `.cursor/mcp.json` and `.mcp.json.example` shall list the same MCP server names. Servers shall be disabled. The files shall not contain a live secret.

### Event-driven (triggered by an event)

> REQ-006: WHEN `scripts/verify.sh` runs with no arguments the system shall run gates, lint, build, test, and audit, and shall not run the SBOM or the native hook.

> REQ-007: WHEN `check-spec-link.sh` is given a pull request title or a commit the system shall require each `SPEC-NNNN` in that text to exist as one Approved spec file, and shall not pipe `git log` into `grep -q`.

> REQ-008: WHEN `scripts/verify.sh --sbom` runs the system shall write a CycloneDX 1.6 document from direct `PackageReference` items without a network call.

### Optional feature (conditional on feature being present)

> REQ-009: WHERE `.arkos/ci-standard.yml` is present the conformance check shall fail if a required stage or a listed script is missing.

### Unwanted behaviour (what must not happen)

> REQ-010: IF a job is in `ci-result`'s needs THEN the system shall NOT call an AI model from the workflow that provides that job.

> REQ-011: IF `check-conformance.sh` reports any FAIL THEN the system shall exit 1. A WARN shall NOT fail the run.

> REQ-012: IF `ship-gate` runs THEN the system shall NOT execute a `REPLACE:` placeholder. It shall run `scripts/verify.sh --audit --sbom`.

## Acceptance criteria

| Req | Test | Type |
|---|---|---|
| REQ-001 | `.arkos/scripts/tests/ci-standard/run.sh` conformance C1 to C4 | integration |
| REQ-002 | `make gates`, `make verify`, `make conformance`, and `scripts/verify.sh --help` | integration |
| REQ-003 | conformance C6 and C11 against `.github/workflows/arkos.yml` | integration |
| REQ-004 | conformance C8 and C8b | integration |
| REQ-005 | conformance C9, names only | integration |
| REQ-006 | `scripts/verify.sh --help` lists the default; default run is the CI `build-gate` command | integration |
| REQ-007 | ci-standard run.sh spec-link cases, including a draft and a missing id | integration |
| REQ-008 | ci-standard run.sh writes a temp CycloneDX 1.6 file with at least 8 components | integration |
| REQ-009 | conformance C11, and the empty-tree case exits 1 | integration |
| REQ-010 | ci-standard run.sh finds no model key in `.github/workflows/*.yml` | integration |
| REQ-011 | empty tree exits 1; this repository exits 0 | integration |
| REQ-012 | ci-standard run.sh finds no `REPLACE:` in `arkos.yml` or `reusable-ship.yml` | integration |

## Privacy notes

This change does not collect, store, or disclose personal information. APP 1, APP 5, and APP 11 are not triggered.

## Accessibility notes

| Criterion | WCAG reference | How addressed |
|---|---|---|
| No user interface | N/A | Documentation, scripts, and CI only. |
