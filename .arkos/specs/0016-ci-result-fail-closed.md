---
id: SPEC-0016
slug: ci-result-fail-closed
title: ci-result fails closed on unexpected skips
status: Approved
owner: "@ark360-hq"
created: 2026-12-09
touches-personal-data: false
trust-boundaries-crossed: false
linked-adrs: [ADR-0010]
linked-threat-model: null
---

# SPEC-0016: ci-result fails closed on unexpected skips

GitHub issue: [#33](https://github.com/ark360-hq/arkos/issues/33).

James approved opening this pull request on 9 Dec 2026. Merging it, and any ruleset change, was not.

## Problem

`ci-result` treats every `skipped` job as acceptable. A needed job that should have run, such as `plan-gate`, can be skipped and the aggregation check still passes when another job succeeded. A required check that stays green after an unexpected skip does not fail closed.

## Out of scope

1. Merging this pull request, enabling auto-merge, or changing the `main` ruleset.
2. Changing when `ship-gate`, `run-readiness`, `native-build`, or `preview` are scheduled.
3. Adopting the allow-list in any other repository.
4. Calling an AI model from CI.

## Requirements

### Ubiquitous (always true, no trigger)

> REQ-001: The system shall accept a needed job result of `success`.

> REQ-002: The system shall accept a needed job result of `skipped` only when that job name is present in the `--allow` list passed by the workflow.

> REQ-003: The system shall fail `ci-result` when a needed job result is `failure`, `cancelled`, any other value, or `skipped` for a job that is not on the allow-list.

> REQ-004: The system shall keep `native-build` and `preview` out of `ci-result`'s `needs`.

### Event-driven (when a condition becomes true)

> REQ-005: WHEN the workflow event is `pull_request`, the system shall pass `--allow ship-gate,run-readiness` to `check-ci-results.sh`.

> REQ-006: WHEN the workflow event is a push to `main`, the system shall pass no allow-list names to `check-ci-results.sh`.

## Acceptance criteria

| Requirement | Test | Kind |
|---|---|---|
| REQ-001 | `.arkos/scripts/tests/ci-standard/run.sh` section `ci-result all success` exits 0 | shell |
| REQ-002, REQ-005 | section `ci-result allows a pull request skip` exits 0 with `--allow ship-gate,run-readiness` | shell |
| REQ-003 | sections for unexpected skip, cancelled, failure, and build-gate skip after plan-gate failure exit 1 | shell |
| REQ-004 | `.github/workflows/arkos.yml` `ci-result` `needs` lists `plan-gate`, `build-gate`, `conformance`, `ship-gate`, and `run-readiness` | manual |
| REQ-006 | the same job passes no `--allow` when `EVENT_NAME` is not `pull_request` | manual |
