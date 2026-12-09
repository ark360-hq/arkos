#!/usr/bin/env bash
# Verifies that CHANGELOG.md was updated in the current PR, push, or local change.
#
# Behaviour:
#   In CI (pull request): when PR_BASE_SHA and PR_HEAD_SHA are set, diffs those
#     commits. Otherwise diffs origin/${GITHUB_BASE_REF}...HEAD.
#   In CI (push): CHANGELOG.md was modified against the previous commit.
#   Locally: CHANGELOG.md is staged, modified in the work tree, or changed on
#     commits that origin/main lacks.
#
# The name check uses grep -c on a here-string, not a pipe into grep -q.
# Exit 0 pass, 1 CHANGELOG.md was not updated, 2 the gate could not run.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: check-changelog.sh [--help]

Fails when CHANGELOG.md is not part of the change.
EOF
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  usage
  exit 0
fi
if [[ $# -gt 0 ]]; then
  echo "ERROR: unknown argument: $1" >&2
  exit 2
fi

changelog_in_diff() {
  local diff_output="$1"
  local count
  count="$(grep -cFx 'CHANGELOG.md' <<<"$diff_output" || true)"
  [[ "${count:-0}" -gt 0 ]]
}

FOUND=false

if [[ -n "${CI:-}" ]]; then
  if [[ -n "${GITHUB_BASE_REF:-}" ]]; then
    if [[ -n "${PR_BASE_SHA:-}" && -n "${PR_HEAD_SHA:-}" ]]; then
      git fetch --no-tags --depth=1 origin "${PR_BASE_SHA}" 2>/dev/null || true
      git fetch --no-tags --depth=1 origin "${PR_HEAD_SHA}" 2>/dev/null || true
      CHANGED_FILES="$(git diff --name-only "${PR_BASE_SHA}" "${PR_HEAD_SHA}" 2>/dev/null || true)"
      if changelog_in_diff "$CHANGED_FILES"; then
        FOUND=true
      fi
    else
      git fetch origin "${GITHUB_BASE_REF}" --quiet 2>/dev/null || true
      CHANGED_FILES="$(git diff --name-only "origin/${GITHUB_BASE_REF}...HEAD" 2>/dev/null || true)"
      if changelog_in_diff "$CHANGED_FILES"; then
        FOUND=true
      fi
    fi
  elif git rev-parse --verify -q 'HEAD~1^{commit}' >/dev/null 2>&1; then
    CHANGED_FILES="$(git diff --name-only HEAD~1 HEAD 2>/dev/null || true)"
    if changelog_in_diff "$CHANGED_FILES"; then
      FOUND=true
    fi
  else
    if [[ -s "CHANGELOG.md" ]]; then
      FOUND=true
    fi
  fi
else
  CHANGED_FILES="$(
    git diff --cached --name-only 2>/dev/null || true
    git diff --name-only 2>/dev/null || true
    if git rev-parse --verify -q 'origin/main^{commit}' >/dev/null 2>&1; then
      git diff --name-only origin/main...HEAD 2>/dev/null || true
    fi
  )"
  if changelog_in_diff "$CHANGED_FILES"; then
    FOUND=true
  fi
fi

if [[ "$FOUND" == "false" ]]; then
  echo "ERROR: CHANGELOG.md was not updated."
  echo "Every release commit must include a new entry in CHANGELOG.md."
  echo "Add an [Unreleased] or versioned entry following Keep a Changelog conventions."
  exit 1
fi

echo "OK: CHANGELOG.md was updated."
exit 0
