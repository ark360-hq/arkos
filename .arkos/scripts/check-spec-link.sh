#!/usr/bin/env bash
# Plan gate. Fails unless the change names a spec that exists and is Approved.
#
# Usage:
#   check-spec-link.sh --title "TEXT" [--root DIR]
#   check-spec-link.sh --commit REV [--root DIR]
#   check-spec-link.sh --range A..B [--root DIR]
#   check-spec-link.sh [--root DIR]
#   check-spec-link.sh --help
#
# A pull request is checked from its title (--title, or PR_TITLE when no flag
# is given). A push is checked from the pushed commit subject (--commit, or
# HEAD when CI is set and PR_TITLE is empty). Subjects only: a spec id in a
# pull request body or a commit body is ignored, so a passing mention of
# another spec does not fail the gate.
#
# Locally, with no flags, the subjects of commits that origin/main lacks are
# checked. That matches a squash merge onto main: the pushed subject is the
# pull request title, which already passed this gate.
#
# The id is read with a here-string. This script does not pipe git log into
# grep -q, which can false-fail under pipefail when grep exits early.
#
# Exit 0 pass, 1 the gate found a fault, 2 the gate could not run.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: check-spec-link.sh --title TEXT [--root DIR]
       check-spec-link.sh --commit REV [--root DIR]
       check-spec-link.sh --range A..B [--root DIR]
       check-spec-link.sh [--root DIR]
       check-spec-link.sh --help

The named spec file must exist under .arkos/specs/ and its status must be Approved.
EOF
}

ROOT="."
MODE=""
TITLE=""
COMMIT=""
RANGE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --root)
      [[ $# -ge 2 ]] || { echo "ERROR: --root needs a value" >&2; exit 2; }
      ROOT="$2"
      shift 2
      ;;
    --title)
      [[ $# -ge 2 ]] || { echo "ERROR: --title needs a value" >&2; exit 2; }
      MODE="title"
      TITLE="$2"
      shift 2
      ;;
    --commit)
      [[ $# -ge 2 ]] || { echo "ERROR: --commit needs a value" >&2; exit 2; }
      MODE="commit"
      COMMIT="$2"
      shift 2
      ;;
    --range)
      [[ $# -ge 2 ]] || { echo "ERROR: --range needs a value" >&2; exit 2; }
      MODE="range"
      RANGE="$2"
      shift 2
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ ! -d "$ROOT" ]]; then
  echo "ERROR: not a directory: $ROOT" >&2
  exit 2
fi
ROOT="$(CDPATH= cd -- "$ROOT" && pwd)"
case "$ROOT" in
  */copilot-worktrees|*/copilot-worktrees/*|*/arkos/arkos|*/arkos/arkos/*)
    echo "ERROR: refusing to read this path" >&2
    exit 2
    ;;
esac

if [[ -z "$MODE" ]]; then
  if [[ -n "${PR_TITLE:-}" ]]; then
    MODE="title"
    TITLE="$PR_TITLE"
  elif [[ -n "${CI:-}" ]]; then
    MODE="commit"
    COMMIT="HEAD"
  else
    MODE="local"
  fi
fi

SOURCE=""
TEXT=""
case "$MODE" in
  title)
    TEXT="$TITLE"
    SOURCE="the pull request title"
    ;;
  commit)
    if ! git -C "$ROOT" rev-parse --verify -q "${COMMIT}^{commit}" >/dev/null 2>&1; then
      echo "ERROR: '$COMMIT' is not a commit in $ROOT" >&2
      exit 2
    fi
    TEXT="$(git -C "$ROOT" log -1 --format=%s "$COMMIT")"
    SOURCE="the subject of commit $COMMIT"
    ;;
  range)
    if ! TEXT="$(git -C "$ROOT" log --format=%s "$RANGE" 2>/dev/null)"; then
      echo "ERROR: cannot read commits in $RANGE" >&2
      exit 2
    fi
    SOURCE="the commit subjects in $RANGE"
    if [[ -z "$TEXT" ]]; then
      echo "ERROR: there are no commits in $RANGE" >&2
      exit 2
    fi
    ;;
  local)
    if ! git -C "$ROOT" rev-parse --verify -q 'origin/main^{commit}' >/dev/null 2>&1; then
      echo "ERROR: origin/main is not known here. Pass --title, --commit, or --range." >&2
      exit 2
    fi
    TEXT="$(git -C "$ROOT" log --format=%s origin/main..HEAD)"
    SOURCE="the commit subjects that origin/main lacks"
    if [[ -z "$TEXT" ]]; then
      echo "ERROR: this branch has no commits that origin/main lacks." >&2
      exit 1
    fi
    ;;
esac

# Here-string, then sort. grep reads the whole subject list; it does not exit early.
IDS="$(grep -oE 'SPEC-[0-9]+' <<<"$TEXT" || true)"
if [[ -n "$IDS" ]]; then
  IDS="$(printf '%s\n' "$IDS" | sort -u)"
fi

if [[ -z "$IDS" ]]; then
  echo "ERROR: no spec reference (SPEC-NNNN) in $SOURCE."
  echo "Example: feat: add the readiness board (SPEC-0015)"
  exit 1
fi

front_matter_value() {
  # front_matter_value KEY FILE
  # Value from the first --- block. A trailing comment is removed.
  awk -v key="$1" '
    NR == 1 { sub(/^\357\273\277/, "") }
    { sub(/\r$/, "") }
    NR == 1 { if ($0 != "---") exit; next }
    $0 == "---" { exit }
    {
      colon = index($0, ":")
      if (colon == 0) next
      if (substr($0, 1, colon - 1) != key) next
      value = substr($0, colon + 1)
      sub(/#.*/, "", value)
      gsub(/^[ \t]+|[ \t]+$/, "", value)
      gsub(/^["\047]|["\047]$/, "", value)
      print value
      exit
    }
  ' "$2"
}

FAILED=false
APPROVED=""
for id in $IDS; do
  number="${id#SPEC-}"
  matches=0
  spec_file=""
  for candidate in "$ROOT/.arkos/specs/${number}-"*.md; do
    [[ -f "$candidate" ]] || continue
    matches=$((matches + 1))
    spec_file="$candidate"
  done
  if [[ "$matches" -eq 0 ]]; then
    echo "ERROR: $id is named in $SOURCE, but no file .arkos/specs/${number}-*.md exists."
    FAILED=true
    continue
  fi
  if [[ "$matches" -gt 1 ]]; then
    echo "ERROR: $id matches $matches files in .arkos/specs/. A spec id maps to exactly one file."
    FAILED=true
    continue
  fi
  rel="${spec_file#"$ROOT"/}"
  file_id="$(front_matter_value id "$spec_file")"
  status="$(front_matter_value status "$spec_file")"
  if [[ "$file_id" != "$id" ]]; then
    echo "ERROR: $rel declares id '${file_id}', not $id."
    FAILED=true
    continue
  fi
  if [[ "$status" != "Approved" ]]; then
    echo "ERROR: $id has status '${status}' in $rel. The owner approves a spec before work on it merges."
    FAILED=true
    continue
  fi
  APPROVED="$APPROVED $id"
done

if [[ "$FAILED" == "true" ]]; then
  exit 1
fi

echo "OK: approved spec named in $SOURCE:$APPROVED."
exit 0
