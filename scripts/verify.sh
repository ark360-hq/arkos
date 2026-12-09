#!/usr/bin/env bash
# Single verification entry point for this repository and for CI.
#
# Usage:
#   verify.sh [--gates] [--lint] [--build] [--test] [--audit] [--sbom] [--native] [--help]
#
# With no flag, runs gates, lint, build, test, and audit. SBOM and native are opt-in.
# Exit 0 pass, non-zero fail. The last line is `verify: pass` or `verify: fail (...)`.
#
# Does not read ./arkos (untracked nested clone) or ./copilot-worktrees.
# VERIFY_SOLUTION selects the .NET solution. The default is the Intelligence module.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: verify.sh [--gates] [--lint] [--build] [--test] [--audit] [--sbom] [--native] [--help]

No flags: gates, lint, build, test, and audit.
--gates   script gates only (no toolchain)
--lint    shell syntax, and dotnet format when a solution is present
--build   dotnet build
--test    module check, dotnet test, and script tests
--audit   dependency vulnerability scan
--sbom    CycloneDX SBOM (not part of the default run)
--native  local native compile hook (no-op in this repository)
EOF
}

ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
# shellcheck source=../.arkos/scripts/lib.sh
. "$ROOT/.arkos/scripts/lib.sh"
if gate_refuse_root "$ROOT"; then
  echo "verify: fail (excluded tree)" >&2
  exit 2
fi
cd "$ROOT"

DO_GATES=0
DO_LINT=0
DO_BUILD=0
DO_TEST=0
DO_AUDIT=0
DO_SBOM=0
DO_NATIVE=0
ANY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --gates) DO_GATES=1; ANY=1; shift ;;
    --lint) DO_LINT=1; ANY=1; shift ;;
    --build) DO_BUILD=1; ANY=1; shift ;;
    --test) DO_TEST=1; ANY=1; shift ;;
    --audit) DO_AUDIT=1; ANY=1; shift ;;
    --sbom) DO_SBOM=1; ANY=1; shift ;;
    --native) DO_NATIVE=1; ANY=1; shift ;;
    *)
      echo "unknown argument: $1" >&2
      usage >&2
      echo "verify: fail (arguments)"
      exit 2
      ;;
  esac
done

if [[ "$ANY" -eq 0 ]]; then
  DO_GATES=1
  DO_LINT=1
  DO_BUILD=1
  DO_TEST=1
  DO_AUDIT=1
fi

SOLUTION="${VERIFY_SOLUTION:-}"
if [[ -z "$SOLUTION" && -f modules/intelligence/Arkos.Intelligence.sln ]]; then
  SOLUTION="modules/intelligence/Arkos.Intelligence.sln"
fi

run_step() {
  local name="$1"
  shift
  echo "== $name =="
  if ! "$@"; then
    echo "verify: fail ($name)"
    exit 1
  fi
}

if [[ "$DO_GATES" -eq 1 ]]; then
  run_step banned-patterns /bin/bash .arkos/scripts/check-banned-patterns.sh
  run_step banned-terms /bin/bash .arkos/scripts/check-banned-terms.sh
  run_step secrets /bin/bash .arkos/scripts/check-secrets.sh
  run_step changelog /bin/bash .arkos/scripts/check-changelog.sh
  if [[ -f .arkos/scripts/check-product-ai.sh ]]; then
    run_step product-ai /bin/bash .arkos/scripts/check-product-ai.sh
  fi
fi

if [[ "$DO_LINT" -eq 1 ]]; then
  echo "== shell-syntax =="
  syntax_failed=0
  while IFS= read -r script; do
    [[ -n "$script" ]] || continue
    if ! /bin/bash -n "$script"; then
      echo "ERROR: bash -n failed for $script"
      syntax_failed=1
    fi
  done < <(find .arkos/scripts scripts modules/intelligence/tests -name '*.sh' -type f ! -path '*/fixtures/*')
  if [[ "$syntax_failed" -ne 0 ]]; then
    echo "verify: fail (shell-syntax)"
    exit 1
  fi
  if [[ -n "$SOLUTION" ]]; then
    if [[ ! -f "$SOLUTION" ]]; then
      echo "verify: fail (lint)"
      echo "ERROR: solution not found: $SOLUTION"
      exit 1
    fi
    run_step dotnet-format dotnet format "$SOLUTION" --verify-no-changes
  else
    echo "lint: no solution configured; shell syntax only"
  fi
fi

if [[ "$DO_BUILD" -eq 1 ]]; then
  if [[ -n "$SOLUTION" ]]; then
    run_step build dotnet build "$SOLUTION" --nologo
  else
    echo "== build =="
    echo "build: no solution configured"
  fi
fi

if [[ "$DO_TEST" -eq 1 ]]; then
  if [[ -f modules/intelligence/tests/check-module.sh ]]; then
    run_step intelligence-module /bin/bash modules/intelligence/tests/check-module.sh
  fi
  if [[ -n "$SOLUTION" ]]; then
    # The Intelligence tests target net8.0. Roll forward so a machine whose
    # newest runtime is newer than 8 can still run them. CI installs 8.0.
    run_step dotnet-test env DOTNET_ROLL_FORWARD=Major dotnet test "$SOLUTION" --nologo
  fi
  if [[ -f .arkos/scripts/tests/check-product-ai/run.sh ]]; then
    run_step product-ai-tests /bin/bash .arkos/scripts/tests/check-product-ai/run.sh
  fi
  if [[ -f .arkos/scripts/tests/ci-standard/run.sh ]]; then
    run_step ci-standard-tests /bin/bash .arkos/scripts/tests/ci-standard/run.sh
  fi
fi

if [[ "$DO_AUDIT" -eq 1 ]]; then
  echo "== dependency-scan =="
  if [[ -z "$SOLUTION" ]]; then
    echo "audit: no solution configured; dependency scan has nothing to check"
  else
    audit_out="$(dotnet list "$SOLUTION" package --vulnerable --include-transitive 2>&1)" || {
      printf '%s\n' "$audit_out"
      echo "verify: fail (dependency-scan)"
      exit 1
    }
    printf '%s\n' "$audit_out"
    if grep -F "has the following vulnerable packages" <<<"$audit_out" >/dev/null; then
      echo "ERROR: vulnerable packages were reported. Record a waiver in .arkos/vulnerable-packages.allow only after a spec says so."
      echo "verify: fail (dependency-scan)"
      exit 1
    fi
  fi
fi

if [[ "$DO_SBOM" -eq 1 ]]; then
  run_step sbom /bin/bash scripts/generate-sbom.sh
fi

if [[ "$DO_NATIVE" -eq 1 ]]; then
  echo "== native =="
  echo "native: this repository has no iOS or Android project. Native compile stays on a developer machine."
fi

echo "verify: pass"
exit 0
