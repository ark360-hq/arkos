#!/usr/bin/env bash
# Fails when added lines contain an em dash (U+2014) or an en dash (U+2013).
#
# Usage: check-banned-terms.sh [--root DIR] [--help]
#
# Added lines only. Historical prose that this change does not touch is left
# alone. docs/framework.md is the one file SPEC-0001 allows to keep em dashes;
# it is still checked when a line is added, so a new dash fails.
#
# Does not read ./arkos (untracked nested clone) or ./copilot-worktrees.
# Exit 0 pass, 1 a dash was found, 2 the gate could not run.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: check-banned-terms.sh [--root DIR] [--help]

Checks added lines for U+2014 and U+2013. Prints the file and the line.
EOF
}

ROOT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --root)
      [[ $# -ge 2 ]] || { echo "ERROR: --root needs a value" >&2; exit 2; }
      ROOT="$2"
      shift 2
      ;;
    *) echo "ERROR: unknown argument: $1" >&2; exit 2 ;;
  esac
done

# shellcheck source=lib.sh
. "$(dirname "$0")/lib.sh"
if [[ -z "$ROOT" ]]; then
  ROOT="$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)"
fi
if [[ ! -d "$ROOT" ]]; then
  echo "ERROR: not a directory: $ROOT" >&2
  exit 2
fi
ROOT="$(CDPATH= cd -- "$ROOT" && pwd)"

EM_DASH="$(printf '\342\200\224')"
EN_DASH="$(printf '\342\200\223')"
FAILED=false
SCANNED=0

while IFS= read -r file; do
  [[ -n "$file" ]] || continue
  gate_is_excluded "$file" && continue
  added="$(gate_added_lines "$ROOT" "$file")"
  [[ -n "$added" ]] || continue
  SCANNED=$((SCANNED + 1))
  hits="$(printf '%s\n' "$added" | grep -nF -e "$EM_DASH" -e "$EN_DASH" || true)"
  if [[ -n "$hits" ]]; then
    echo "ERROR: em dash or en dash in added lines of $file"
    printf '%s\n' "$hits" | cut -c1-160 | sed 's/^/  /'
    FAILED=true
  fi
done < <(gate_changed_files "$ROOT")

if [[ "$FAILED" == "true" ]]; then
  echo "Use a hyphen, a comma, or a full stop."
  exit 1
fi

echo "OK: no em dash or en dash in added lines ($SCANNED files)."
exit 0
