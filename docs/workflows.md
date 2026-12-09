# Workflows

These steps are the repository procedures. Slash commands in `.claude/commands/` call the same scripts. An assistant does not own the check.

## Governance review

1. Run `bash .arkos/scripts/check-conformance.sh`.
2. Run `bash scripts/verify.sh --gates`.
3. Read `AGENTS.md`, especially the STOP block and the pre-flight table.
4. Report pass or fail for each row that applies to the change:
   - Feature branch (not `main`)
   - Approved spec in `.arkos/specs/`
   - PRD status if the repository is a new product (`.arkos/prd/product.md`)
   - Privacy notes if personal data is touched
   - Threat model if a trust boundary is crossed
   - Contract if there is a new external interface
   - ADR if there is a new dependency or architectural decision
   - `CHANGELOG.md` if the change needs an entry
5. If a check fails, stop and say what to do next, citing `AGENTS.md`.
6. CI enforces the spec reference, the changelog, and `ci-result`. Hooks under `.claude/` are an optional backstop.

## Scaffold a spec

1. Run `bash scripts/scaffold-spec.sh` to print the next id, or `bash scripts/scaffold-spec.sh <slug>` to copy `.arkos/specs/_template.md`.
2. Fill problem, out of scope (at least three items), EARS requirements, and the acceptance table.
3. Ask whether the change touches personal data or crosses a trust boundary. Write the privacy notes or the threat model before code when the answer is yes.
4. File an ADR and a contract before implementation when the spec needs them.
5. Leave `status: Draft` until the owner explicitly approves. Then open a GitHub issue and the branch `feat/SPEC-NNNN-slug`, in that order.

Do not skip the spec or the branch. Do not copy `AGENTS.md` into the spec beyond the template.
