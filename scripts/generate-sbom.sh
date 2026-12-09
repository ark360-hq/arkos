#!/usr/bin/env bash
# Writes a CycloneDX 1.6 SBOM of direct PackageReference items.
# No network. Does not read ./arkos or ./copilot-worktrees.
#
# Usage: generate-sbom.sh [--output FILE] [--help]
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: generate-sbom.sh [--output FILE] [--help]

Writes a CycloneDX 1.6 document from PackageReference items under modules/intelligence.
EOF
}

ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
# shellcheck source=../.arkos/scripts/lib.sh
. "$ROOT/.arkos/scripts/lib.sh"
if gate_refuse_root "$ROOT"; then
  echo "ERROR: refusing to run in this tree" >&2
  exit 2
fi

OUTPUT="$ROOT/sbom.cdx.json"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --output)
      [[ $# -ge 2 ]] || { echo "ERROR: --output needs a value" >&2; exit 2; }
      OUTPUT="$2"
      shift 2
      ;;
    *) echo "ERROR: unknown argument: $1" >&2; exit 2 ;;
  esac
done

python3 - "$ROOT" "$OUTPUT" <<'PY'
import json
import pathlib
import re
import sys
import uuid

root = pathlib.Path(sys.argv[1])
output = pathlib.Path(sys.argv[2])
module = root / "modules" / "intelligence"
components = []
seen = set()
pattern = re.compile(r'<PackageReference\s+Include="([^"]+)"\s+Version="([^"]+)"')
if module.is_dir():
    for csproj in sorted(module.rglob("*.csproj")):
        if any(part in {"bin", "obj"} for part in csproj.parts):
            continue
        text = csproj.read_text(encoding="utf-8")
        for name, version in pattern.findall(text):
            key = (name, version)
            if key in seen:
                continue
            seen.add(key)
            components.append(
                {
                    "type": "library",
                    "name": name,
                    "version": version,
                    "purl": "pkg:nuget/%s@%s" % (name, version),
                }
            )

bom = {
    "bomFormat": "CycloneDX",
    "specVersion": "1.6",
    "serialNumber": "urn:uuid:%s" % uuid.uuid4(),
    "version": 1,
    "metadata": {
        "component": {
            "type": "application",
            "name": "arkos",
            "version": "0.2.2",
        }
    },
    "components": components,
}
output.write_text(json.dumps(bom, indent=2) + "\n", encoding="utf-8")
print("sbom: wrote %s (%d components)" % (output, len(components)))
PY
