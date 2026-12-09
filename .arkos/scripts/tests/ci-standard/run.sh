#!/usr/bin/env bash
# Tests for SPEC-0015. Does not walk ./arkos or ./copilot-worktrees.
set -euo pipefail

ROOT="$(CDPATH= cd -- "$(dirname "$0")/../../../.." && pwd)"
cd "$ROOT"

fail() {
  echo "ERROR: $1" >&2
  exit 1
}

echo "== conformance on this repository =="
/bin/bash .arkos/scripts/check-conformance.sh

echo "== conformance fails on an empty tree =="
tmp="$(mktemp -d)"
set +e
/bin/bash .arkos/scripts/check-conformance.sh --root "$tmp" >/dev/null
code=$?
set -e
rm -rf "$tmp"
[[ "$code" -eq 1 ]] || fail "empty tree exited $code, expected 1"

echo "== conformance refuses the nested clone path =="
tmp="$(mktemp -d)"
mkdir -p "$tmp/arkos/arkos"
set +e
/bin/bash .arkos/scripts/check-conformance.sh --root "$tmp/arkos/arkos" >/dev/null
code=$?
set -e
rm -rf "$tmp"
[[ "$code" -eq 2 ]] || fail "nested path exited $code, expected 2"

echo "== conformance refuses a clone nested inside a repository =="
tmp="$(mktemp -d)"
mkdir -p "$tmp/repo/arkos"
git -C "$tmp/repo" init -q
git -C "$tmp/repo/arkos" init -q
set +e
/bin/bash .arkos/scripts/check-conformance.sh --root "$tmp/repo/arkos" >/dev/null
code=$?
set -e
rm -rf "$tmp"
[[ "$code" -eq 2 ]] || fail "nested clone exited $code, expected 2"

echo "== conformance allows the GitHub Actions checkout path =="
tmp="$(mktemp -d)"
mkdir -p "$tmp/work/arkos/arkos"
git -C "$tmp/work/arkos/arkos" init -q
set +e
/bin/bash .arkos/scripts/check-conformance.sh --root "$tmp/work/arkos/arkos" >/dev/null
code=$?
set -e
rm -rf "$tmp"
[[ "$code" -ne 2 ]] || fail "GitHub-style checkout path was refused"

echo "== spec link accepts an approved spec =="
/bin/bash .arkos/scripts/check-spec-link.sh --title "feat: example (SPEC-0015)"

echo "== spec link rejects an unknown spec =="
set +e
/bin/bash .arkos/scripts/check-spec-link.sh --title "feat: example (SPEC-0099)" >/dev/null
code=$?
set -e
[[ "$code" -eq 1 ]] || fail "unknown spec exited $code, expected 1"

echo "== spec link rejects a draft =="
tmp="$(mktemp -d)"
mkdir -p "$tmp/.arkos/specs"
cat > "$tmp/.arkos/specs/0098-draft.md" <<'EOF'
---
id: SPEC-0098
status: Draft
---
EOF
set +e
/bin/bash .arkos/scripts/check-spec-link.sh --root "$tmp" --title "feat: example (SPEC-0098)" >/dev/null
code=$?
set -e
rm -rf "$tmp"
[[ "$code" -eq 1 ]] || fail "draft spec exited $code, expected 1"

echo "== spec link reads a commit subject without a git log pipe =="
# A pull request checkout's HEAD is a merge commit. Its subject has no spec id.
rev="HEAD"
subject="$(git log -1 --format=%s HEAD)"
case "$subject" in
  *SPEC-[0-9][0-9][0-9][0-9]*) ;;
  *) rev="$(git rev-list --max-count=1 --no-merges HEAD)" ;;
esac
/bin/bash .arkos/scripts/check-spec-link.sh --commit "$rev"

FIVE='{"plan-gate":{"result":"success"},"build-gate":{"result":"success"},"conformance":{"result":"success"},"ship-gate":{"result":"success"},"run-readiness":{"result":"success"}}'
PR_ALLOW="ship-gate,run-readiness"

echo "== ci-result all success =="
NEEDS_JSON="$FIVE" /bin/bash .arkos/scripts/check-ci-results.sh --expect 5

echo "== ci-result allows a pull request skip =="
NEEDS_JSON='{"plan-gate":{"result":"success"},"build-gate":{"result":"success"},"conformance":{"result":"success"},"ship-gate":{"result":"skipped"},"run-readiness":{"result":"skipped"}}' \
  /bin/bash .arkos/scripts/check-ci-results.sh --expect 5 --allow "$PR_ALLOW"

echo "== ci-result rejects an unexpected skip =="
set +e
out="$(NEEDS_JSON='{"plan-gate":{"result":"skipped"},"build-gate":{"result":"success"},"conformance":{"result":"success"},"ship-gate":{"result":"skipped"},"run-readiness":{"result":"skipped"}}' \
  /bin/bash .arkos/scripts/check-ci-results.sh --expect 5 --allow "$PR_ALLOW" 2>&1)"
code=$?
set -e
[[ "$code" -eq 1 ]] || fail "unexpected skip exited $code, expected 1"
case "$out" in
  *"plan-gate was skipped"*) ;;
  *) fail "unexpected skip did not name plan-gate" ;;
esac

echo "== ci-result rejects cancelled =="
set +e
NEEDS_JSON='{"plan-gate":{"result":"cancelled"},"build-gate":{"result":"success"},"conformance":{"result":"success"},"ship-gate":{"result":"skipped"},"run-readiness":{"result":"skipped"}}' \
  /bin/bash .arkos/scripts/check-ci-results.sh --expect 5 --allow "$PR_ALLOW" >/dev/null
code=$?
set -e
[[ "$code" -eq 1 ]] || fail "cancelled result exited $code, expected 1"

echo "== ci-result rejects failure =="
set +e
NEEDS_JSON='{"plan-gate":{"result":"failure"},"build-gate":{"result":"success"},"conformance":{"result":"success"},"ship-gate":{"result":"skipped"},"run-readiness":{"result":"skipped"}}' \
  /bin/bash .arkos/scripts/check-ci-results.sh --expect 5 --allow "$PR_ALLOW" >/dev/null
code=$?
set -e
[[ "$code" -eq 1 ]] || fail "failure result exited $code, expected 1"

echo "== ci-result rejects a build-gate skip after plan-gate failure =="
set +e
out="$(NEEDS_JSON='{"plan-gate":{"result":"failure"},"build-gate":{"result":"skipped"},"conformance":{"result":"success"},"ship-gate":{"result":"skipped"},"run-readiness":{"result":"skipped"}}' \
  /bin/bash .arkos/scripts/check-ci-results.sh --expect 5 --allow "$PR_ALLOW" 2>&1)"
code=$?
set -e
[[ "$code" -eq 1 ]] || fail "build-gate skip after failure exited $code, expected 1"
case "$out" in
  *"plan-gate result is failure"*) ;;
  *) fail "build-gate skip case did not report the plan-gate failure" ;;
esac
case "$out" in
  *"build-gate was skipped"*) ;;
  *) fail "build-gate skip case did not report the unexpected skip" ;;
esac

echo "== ci-result rejects the wrong count =="
set +e
NEEDS_JSON='{"plan-gate":{"result":"success"}}' \
  /bin/bash .arkos/scripts/check-ci-results.sh --expect 2 >/dev/null
code=$?
set -e
[[ "$code" -eq 1 ]] || fail "wrong count exited $code, expected 1"

echo "== no git log piped into grep -q =="
for f in .arkos/scripts/*.sh scripts/*.sh modules/intelligence/tests/check-module.sh; do
  [[ -f "$f" ]] || continue
  while IFS= read -r line; do
    case "$line" in
      *'git log'*'|'*'grep -q'*)
        fail "$f pipes git log into grep -q: $line"
        ;;
    esac
  done < "$f"
done

echo "== help =="
for s in \
  .arkos/scripts/check-spec-link.sh \
  .arkos/scripts/check-banned-patterns.sh \
  .arkos/scripts/check-banned-terms.sh \
  .arkos/scripts/check-secrets.sh \
  .arkos/scripts/check-changelog.sh \
  .arkos/scripts/check-ci-results.sh \
  .arkos/scripts/check-conformance.sh \
  scripts/verify.sh \
  scripts/generate-sbom.sh \
  scripts/scaffold-spec.sh \
  scripts/preview.sh
do
  /bin/bash "$s" --help >/dev/null || fail "$s --help failed"
done

echo "== sbom is CycloneDX =="
sbom_out="$(mktemp)"
/bin/bash scripts/generate-sbom.sh --output "$sbom_out" >/dev/null
python3 - "$sbom_out" <<'PY'
import json, sys
bom = json.load(open(sys.argv[1], encoding="utf-8"))
assert bom["bomFormat"] == "CycloneDX", bom.get("bomFormat")
assert bom["specVersion"] == "1.6"
assert len(bom["components"]) >= 8, len(bom["components"])
print("sbom components:", len(bom["components"]))
PY
rm -f "$sbom_out"

echo "== ship workflow has no REPLACE placeholder and no model call =="
if grep -n 'REPLACE:' .github/workflows/arkos.yml .github/workflows/reusable-ship.yml; then
  fail "REPLACE placeholder remains in a workflow"
fi
if grep -nEi 'anthropic|claude-code-action|OPENAI_API_KEY|XAI_API_KEY|CURSOR_API_KEY' .github/workflows/*.yml; then
  fail "workflow names an AI model or key"
fi

echo "== standard files exist =="
for path in \
  docs/ci-standard.md \
  docs/reporting.md \
  docs/workflows.md \
  .arkos/ci-standard.yml \
  .github/workflows/reusable-plan-gate.yml \
  .github/workflows/reusable-build-dotnet.yml \
  .github/workflows/reusable-build-node.yml \
  .github/workflows/reusable-ship.yml \
  .arkos/templates/ci/arkos.dotnet.yml \
  .arkos/templates/ci/arkos.node.yml \
  .cursor/mcp.json \
  Makefile
do
  [[ -f "$path" ]] || fail "missing $path"
done

echo "ci-standard tests: pass"
exit 0
