# ADR-0010: ci-result accepts only an explicit skip allow-list

**Status:** Accepted

**Date:** 2026-12-09

**Supersedes:** the skip rule implemented for ADR-0009, where every `skipped` result was acceptable

**Superseded by:** (none)

---

## Context

ADR-0009 made `ci-result` the aggregation check and treated a skipped job as acceptable so that `ship-gate` and `run-readiness` could stay off a pull request. The script applied that rule to every job. An unexpected skip of `plan-gate`, `build-gate`, or `conformance` could still pass.

## Decision

This project will accept `skipped` only for job names the workflow passes in `--allow`. A pull request allows `ship-gate` and `run-readiness`. A push to `main` allows none of the needed jobs. `failure`, `cancelled`, and any other result fail the check. `native-build` and `preview` stay out of `needs`.

## Consequences

Plus: An unexpected skip fails `ci-result` the same way a failure does.

Minus: A new job that is skipped by design must be added to the workflow allow-list or it will fail the aggregation check.
