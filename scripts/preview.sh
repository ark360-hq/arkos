#!/usr/bin/env bash
# Optional preview. This repository has no infrastructure to apply and no package to publish.
# Usage: preview.sh [--help]
set -euo pipefail

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  echo "Usage: preview.sh [--help]"
  echo "Prints that nothing is applied. Exit 0."
  exit 0
fi

echo "preview: this repository has no infrastructure preview. Nothing is applied."
exit 0
