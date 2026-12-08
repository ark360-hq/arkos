#!/usr/bin/env bash
# Prints the human run checklist. Does not decide pass or fail.
# Usage: print-run-readiness.sh [--help]
set -euo pipefail

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  echo "Usage: print-run-readiness.sh [--help]"
  echo "Prints the run-readiness reminder from .arkos/gates/run.yml."
  exit 0
fi

echo "Run gate criteria are documented in .arkos/gates/run.yml"
echo "Complete the run-readiness checklist in .arkos/proof-sheet.md before promoting to production."
echo "CI cannot automate all run gate criteria. Human sign-off is required."
exit 0
