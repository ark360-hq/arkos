#!/usr/bin/env bash
# Prints the next SPEC id. With a slug, copies the spec template to that file.
# Usage: scaffold-spec.sh [slug] [--help]
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: scaffold-spec.sh [slug] [--help]

With no slug, prints the next SPEC id.
With a slug, copies .arkos/specs/_template.md to .arkos/specs/NNNN-slug.md.
EOF
}

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  usage
  exit 0
fi

ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
# shellcheck source=../.arkos/scripts/lib.sh
. "$ROOT/.arkos/scripts/lib.sh"
if gate_refuse_root "$ROOT"; then
  echo "ERROR: refusing to run in this tree" >&2
  exit 2
fi
cd "$ROOT"

next=1
for f in .arkos/specs/[0-9][0-9][0-9][0-9]-*.md; do
  [[ -f "$f" ]] || continue
  base="$(basename "$f")"
  num="${base%%-*}"
  n=$((10#$num))
  if [[ "$n" -ge "$next" ]]; then
    next=$((n + 1))
  fi
done
printf -v id '%04d' "$next"
echo "Next spec id: SPEC-$id"

if [[ $# -eq 0 ]]; then
  echo "Pass a slug to copy the template: bash scripts/scaffold-spec.sh my-slug"
  exit 0
fi

slug="$1"
case "$slug" in
  *[!a-z0-9-]*)
    echo "ERROR: slug must be lowercase letters, digits, and hyphens" >&2
    exit 2
    ;;
esac
dest=".arkos/specs/${id}-${slug}.md"
if [[ -e "$dest" ]]; then
  echo "ERROR: $dest already exists" >&2
  exit 1
fi
cp .arkos/specs/_template.md "$dest"
echo "Wrote $dest"
echo "Fill the template, then set status to Approved only after the owner confirms."
