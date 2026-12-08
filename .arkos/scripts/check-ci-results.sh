#!/usr/bin/env bash
# The aggregation check. Fails unless every needed job succeeded or was skipped.
# A failure, a cancellation, or any other result fails the check.
# At least one success is required, so an all-skipped graph cannot pass.
#
# Usage: check-ci-results.sh --expect N [--help]
#   NEEDS_JSON is the GitHub Actions needs context as JSON.
#   N is the number of job results the caller waits for.
#
# Exit 0 pass, 1 a job did not succeed or was not skipped, 2 the gate could not run.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: check-ci-results.sh --expect N

Reads NEEDS_JSON. success and skipped are acceptable. At least one success is required.
EOF
}

EXPECT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --expect)
      [[ $# -ge 2 ]] || { echo "ERROR: --expect needs a value" >&2; exit 2; }
      EXPECT="$2"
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

count() {
  # count REGEX. grep reads the whole JSON; a miss is zero, not a crash.
  local hits
  hits="$(grep -oE -e "$1" <<<"$NEEDS_JSON" || true)"
  if [[ -z "$hits" ]]; then
    echo 0
    return 0
  fi
  printf '%s\n' "$hits" | wc -l | tr -d ' '
}

TOTAL="$(count '"result"[[:space:]]*:[[:space:]]*"[a-z_]*"')"
GOOD="$(count '"result"[[:space:]]*:[[:space:]]*"(success|skipped)"')"
SUCCEEDED="$(count '"result"[[:space:]]*:[[:space:]]*"success"')"

if [[ "$TOTAL" -ne "$EXPECT" ]]; then
  echo "ERROR: expected $EXPECT job results and found $TOTAL."
  exit 1
fi

if [[ "$GOOD" -ne "$TOTAL" ]]; then
  echo "ERROR: $((TOTAL - GOOD)) of $TOTAL jobs were not success or skipped."
  bad="$(grep -oE -e '"result"[[:space:]]*:[[:space:]]*"[a-z_]*"' <<<"$NEEDS_JSON" || true)"
  printf '%s\n' "$bad" | grep -v -e '"success"' | grep -v -e '"skipped"' | sort | uniq -c | sed 's/^/  /' || true
  exit 1
fi

if [[ "$SUCCEEDED" -eq 0 ]]; then
  echo "ERROR: every needed job was skipped, so there is no successful result."
  exit 1
fi

echo "OK: $SUCCEEDED succeeded, $((TOTAL - SUCCEEDED)) skipped, $TOTAL jobs in total."
exit 0
