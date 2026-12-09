#!/usr/bin/env bash
# The aggregation check. Every needed job must be success, or skipped and named
# in --allow. A failure, a cancellation, any other result, or a skip that is
# not on the allow-list fails the check.
#
# Usage: check-ci-results.sh --expect N [--allow job,job] [--help]
#   NEEDS_JSON is the GitHub Actions needs context as JSON.
#   --allow is the explicit skip allow-list from the workflow. Omit it, or pass
#   an empty value, to allow no skips.
#
# Exit 0 pass, 1 a job was not success or an allow-listed skip, 2 the gate could not run.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: check-ci-results.sh --expect N [--allow job,job]

Reads NEEDS_JSON. success is acceptable. skipped is acceptable only for a job named in --allow.
EOF
}

EXPECT=""
ALLOW_RAW=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --expect)
      [[ $# -ge 2 ]] || { echo "ERROR: --expect needs a value" >&2; exit 2; }
      EXPECT="$2"
      shift 2
      ;;
    --allow)
      [[ $# -ge 2 ]] || { echo "ERROR: --allow needs a value" >&2; exit 2; }
      ALLOW_RAW="$2"
      shift 2
      ;;
    *) echo "ERROR: unknown argument: $1" >&2; exit 2 ;;
  esac
done

case "$EXPECT" in
  ''|*[!0-9]*) echo "ERROR: --expect needs a whole number of jobs" >&2; exit 2 ;;
esac
EXPECT=$((10#$EXPECT))
if [[ "$EXPECT" -eq 0 ]]; then
  echo "ERROR: --expect 0 would check nothing" >&2
  exit 2
fi
if [[ -z "${NEEDS_JSON:-}" ]]; then
  echo "ERROR: NEEDS_JSON is empty, so there are no job results to read" >&2
  exit 2
fi

ALLOW_NORM="${ALLOW_RAW// /}"

allow_contains() {
  local name="$1"
  local item
  local list="$ALLOW_NORM"
  [[ -n "$list" ]] || return 1
  local IFS=','
  for item in $list; do
    [[ "$item" == "$name" ]] && return 0
  done
  return 1
}

rows="$(
  python3 - <<'PY'
import json
import os
import sys

raw = os.environ.get("NEEDS_JSON", "")
try:
    data = json.loads(raw)
except json.JSONDecodeError as exc:
    sys.stderr.write("ERROR: NEEDS_JSON is not JSON: %s\n" % exc)
    sys.exit(2)
if not isinstance(data, dict):
    sys.stderr.write("ERROR: NEEDS_JSON must be an object of jobs\n")
    sys.exit(2)
for name, info in data.items():
    if not isinstance(info, dict) or "result" not in info:
        sys.stderr.write("ERROR: job has no result\n")
        sys.exit(2)
    result = info["result"]
    if not isinstance(name, str) or not isinstance(result, str):
        sys.stderr.write("ERROR: job result is not text\n")
        sys.exit(2)
    if "\t" in name or "\n" in name or "\t" in result or "\n" in result:
        sys.stderr.write("ERROR: job result is not a single line\n")
        sys.exit(2)
    sys.stdout.write("%s\t%s\n" % (name, result))
PY
)" || exit $?

total=0
bad=0
succeeded=0
allowed_skips=0
while IFS=$'\t' read -r name result; do
  [[ -n "$name" ]] || continue
  total=$((total + 1))
  case "$result" in
    success)
      succeeded=$((succeeded + 1))
      ;;
    skipped)
      if allow_contains "$name"; then
        allowed_skips=$((allowed_skips + 1))
      else
        echo "ERROR: $name was skipped and is not on the allow-list."
        bad=1
      fi
      ;;
    *)
      echo "ERROR: $name result is $result."
      bad=1
      ;;
  esac
done <<< "$rows"

if [[ "$total" -ne "$EXPECT" ]]; then
  echo "ERROR: expected $EXPECT job results and found $total."
  bad=1
fi

if [[ "$bad" -ne 0 ]]; then
  exit 1
fi

echo "OK: $succeeded succeeded, $allowed_skips allow-listed skips, $total jobs in total."
exit 0
