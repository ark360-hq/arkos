#!/usr/bin/env bash
# Checks changed files for banned patterns.
#
# Behaviour:
#   In CI (pull request): files changed against the base branch.
#   In CI (push): files changed against the previous commit.
#   Locally: the index, the work tree, and commits origin/main lacks.
#
# The bare task-comment check runs on application source files only.
# Files matching TODO_EXCLUDED_REGEX are skipped: documentation (.md), shell
# scripts (.sh), and CI config (.yml/.yaml).
# The console.log and ': any' checks run only on SOURCE_EXTENSIONS_REGEX.
#
# Does not read ./arkos (untracked nested clone) or ./copilot-worktrees.
# Exit 0 pass, 1 a banned pattern was found, 2 the gate could not run.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: check-banned-patterns.sh [--help]

Checks changed files for bare task comments, console.log, and ': any'.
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

# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"

ROOT="$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)"

# Extensions excluded from the bare task-comment check.
TODO_EXCLUDED_REGEX='\.(md|sh|yml|yaml)$'

# Source file extensions for the stack-specific checks.
SOURCE_EXTENSIONS_REGEX='\.(js|jsx|ts|tsx|mjs|cjs)$'

FAILED=false
CHANGED_FILES="$(gate_changed_files "$ROOT")"

if [[ -z "$CHANGED_FILES" ]]; then
  echo "OK: No files to check."
  exit 0
fi

while IFS= read -r file; do
  [[ -n "$file" ]] || continue
  gate_is_excluded "$file" && continue
  [[ -f "$ROOT/$file" ]] || continue

  kind="$(file -b -- "$ROOT/$file" 2>/dev/null || true)"
  case "$kind" in
    *text*|*JSON*|*XML*|*script*|*empty*) ;;
    *) continue ;;
  esac

  # Universal check: a task comment without an issue reference.
  # Allowed format: TODO(#123): description
  if [[ ! "$file" =~ $TODO_EXCLUDED_REGEX ]]; then
    bare="$(grep -nE 'TODO' "$ROOT/$file" | sed -E 's/TODO\(#[0-9]+\)//g' | grep -E 'TODO' || true)"
    if [[ -n "$bare" ]]; then
      printf '%s\n' "$bare"
      echo "ERROR: Bare TODO in $file. Use TODO(#<issue-number>) format."
      FAILED=true
    fi
  fi

  if [[ "$file" =~ $SOURCE_EXTENSIONS_REGEX ]]; then
    logs="$(grep -n 'console\.log' "$ROOT/$file" || true)"
    if [[ -n "$logs" ]]; then
      printf '%s\n' "$logs"
      echo "ERROR: console.log in $file. Use the project logger."
      FAILED=true
    fi

    anys="$(grep -nE '(^|[^a-zA-Z_]): any($|[^a-zA-Z_])' "$ROOT/$file" || true)"
    if [[ -n "$anys" ]]; then
      printf '%s\n' "$anys"
      echo "ERROR: ': any' type annotation in $file. Use a typed alternative."
      FAILED=true
    fi
  fi
done <<< "$CHANGED_FILES"

if [[ "$FAILED" == "true" ]]; then
  echo ""
  echo "Fix the banned patterns above before committing."
  exit 1
fi

echo "OK: No banned patterns found."
exit 0
