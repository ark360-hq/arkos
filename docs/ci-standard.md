# CI/CD standard

One stage list, one set of job names, and one required check. CI never calls an AI model. Developers and CI run the same scripts. A workflow step calls a script. Deploys do not run from this workflow. Merge and any apply stay behind the owner's explicit yes.

The machine-readable copy is `.arkos/ci-standard.yml`. The conformance check reads that file.

## Stages

| # | Job id and name | Runs on | What it does |
|---|---|---|---|
| 1 | `plan-gate` | Pull request, push to main | A spec id is in the pull request title, or in the pushed commit subject, and that spec file is Approved |
| 2 | `build-gate` | Pull request, push to main (needs `plan-gate`) | `scripts/verify.sh`: lint, build, tests, banned patterns and terms, secret scan, changelog |
| 3 | `native-build` | Only when `vars.NATIVE_CI_ENABLED` is `true` | Optional. Not in `ci-result`. Plugins keep native compile on a developer machine until redistribution terms allow the SDK in GitHub |
| 4 | `preview` | Pull request, optional | Non-blocking. Nothing is applied. Not in `ci-result` |
| 5 | `ship-gate` | Push to main (needs `build-gate`) | CycloneDX SBOM, static checks, dependency vulnerability scan |
| 6 | `run-readiness` | Push to main | Prints the human checklist in `.arkos/gates/run.yml` |
| 7 | `conformance` | Pull request, push to main | `.arkos/scripts/check-conformance.sh` |
| 8 | `ci-result` | Always | The one aggregation check. Fails unless every needed job succeeded or was skipped by design |

Job id and `name:` are the same short string. `ci-result` is a plain job in each repository's own `.github/workflows/arkos.yml`. A job inside a called workflow is reported as `caller / called`, which makes a required-check name fragile.

Extra stack jobs are allowed. List them in `ci-result`'s `needs`. Optional jobs (`native-build`, `preview`) stay out of that list.

Every job that runs steps sets `timeout-minutes`. A caller job that uses a reusable workflow leaves the timeout on the called job, because GitHub rejects `timeout-minutes` next to `uses`. The workflow sets `concurrency` and cancels in-progress runs for pull requests only. Actions are pinned to a commit SHA, with the version in a comment. Scripts run as `/bin/bash`. Permissions default to `contents: read`.

## Scripts

| Target | Location | Used by |
|---|---|---|
| `check-spec-link.sh` | `.arkos/scripts/` | `plan-gate` |
| `check-banned-patterns.sh` | `.arkos/scripts/` | `build-gate` |
| `check-banned-terms.sh` | `.arkos/scripts/` | `build-gate`, `ship-gate` |
| `check-secrets.sh` | `.arkos/scripts/` | `build-gate`, `ship-gate` |
| `check-changelog.sh` | `.arkos/scripts/` | `build-gate` |
| `check-ci-results.sh` | `.arkos/scripts/` | `ci-result` |
| `verify.sh` | `scripts/` | `build-gate`, `ship-gate` |

`scripts/verify.sh` accepts `--gates`, `--lint`, `--build`, `--test`, `--audit`, `--sbom`, and `--native`. With no argument it runs everything except `--sbom` and `--native`. Exit 0 is pass. The last line is `verify: pass` or `verify: fail (...)`.

`make gates`, `make verify`, and `make conformance` call those scripts.

`check-spec-link.sh` reads the pull request title, or on a push the commit subject. It does not pipe `git log` into `grep -q`. A main push whose squashed subject already passed `plan-gate` passes again, because the subject is the pull request title and the spec is Approved.

Banned terms and secrets scan added lines. They do not read `./arkos` or `./copilot-worktrees`.

## Reusable workflows

This repository is public. Another repository in the organisation calls a workflow with `uses: ark360-hq/arkos/.github/workflows/<file>@<commit-sha>`. Callers pin a commit. They do not use `@main`.

| File | Stage |
|---|---|
| `reusable-plan-gate.yml` | `plan-gate` |
| `reusable-build-dotnet.yml` | `build-gate` for .NET, via `scripts/verify.sh` |
| `reusable-build-node.yml` | `build-gate` for Node, via `npm run verify` |
| `reusable-ship.yml` | `ship-gate` (SBOM, static checks, dependency scan) |

`run-readiness` stays a plain job so its check name is exactly `run-readiness`. Caller templates live in `.arkos/templates/ci/`. Each caller keeps its own copy of the scripts. A script change is a reviewed diff, not a download at run time.

## This repository

`build-gate` runs `scripts/verify.sh` on `modules/intelligence/Arkos.Intelligence.sln`. `ship-gate` runs `scripts/verify.sh --audit --sbom` and uploads `sbom.cdx.json`. There is no `REPLACE:` step. `preview` prints that nothing is applied. `native-build` does not run unless the repository variable is set.

`ci-result` needs `plan-gate`, `build-gate`, `conformance`, `ship-gate`, and `run-readiness`. `native-build` and `preview` stay out of that list. A job result of `success` passes. A job result of `skipped` passes only when the workflow names that job in `--allow`. On a pull request the allow-list is `ship-gate` and `run-readiness`. On a push to `main` the allow-list is empty, so none of the five needed jobs may be skipped. `failure`, `cancelled`, any other result, and a skip outside the allow-list fail the check. Caller templates in `.arkos/templates/ci/` use the same rule. After this change merges, pin callers to that merge commit. Do not pin `@main`.

## Protection

The intended ruleset on `main` requires `ci-result`, strict, with squash merges and no bypass. Applying that ruleset is a repository setting. It is not done by this file, and it waits until `ci-result` has run on `main` at least once. Until that setting changes, the checks that already protect `main` stay as they are.

## Follow-up

Other repositories adopt the caller in their own pull requests, after this one is merged and tagged. Those pulls are not part of this change.
