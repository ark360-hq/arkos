#!/usr/bin/env bash
# Fails when added lines contain credential-shaped text, or a key-store name is added.
#
# Usage: check-secrets.sh [--root DIR] [--help]
#
# Rules: .arkos/scripts/rules/secrets.rules
# The gate prints the file and the rule name. It never prints the matching text.
# Does not read ./arkos (untracked nested clone) or ./copilot-worktrees.
# Exit 0 pass, 1 a possible secret was found, 2 the gate could not run.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: check-secrets.sh [--root DIR] [--help]

Scans added lines for credential-shaped text. Does not print the match.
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
ROOT="$(CDPATH= cd -- "$ROOT" && pwd)"

RULES_FILE="$(dirname "$0")/rules/secrets.rules"
if [[ ! -f "$RULES_FILE" ]]; then
  echo "ERROR: rules file missing: $RULES_FILE" >&2
  exit 2
fi

RULE_NAMES=()
RULE_PATTERNS=()
while IFS= read -r line || [[ -n "$line" ]]; do
  case "$line" in
    ''|'#'*) continue ;;
  esac
  case "$line" in
    *' ::: '*) ;;
    *) echo "ERROR: malformed rule: $line" >&2; exit 2 ;;
  esac
  name="${line%% ::: *}"
  pattern="${line#* ::: }"
  # An invalid pattern makes grep exit 2. A valid pattern that does not match exits 1.
  greprc=0
  grep -E -e "$pattern" </dev/null >/dev/null 2>&1 || greprc=$?
  if [[ "$greprc" -eq 2 ]]; then
    echo "ERROR: rule '$name' is not a valid regular expression" >&2
    exit 2
  fi
  RULE_NAMES[${#RULE_NAMES[@]}]="$name"
  RULE_PATTERNS[${#RULE_PATTERNS[@]}]="$pattern"
done < "$RULES_FILE"

if [[ "${#RULE_NAMES[@]}" -eq 0 ]]; then
  echo "ERROR: no rules in $RULES_FILE" >&2
  exit 2
fi

is_key_file_name() {
  local found=1
  shopt -s nocasematch
  case "${1##*/}" in
    *.pfx|*.pfx.*|*.p12|*.p12.*|*.jks|*.keystore|*.ppk|*.key|*.snk|*.der|*.p8|id_rsa|id_dsa|id_ecdsa|id_ed25519)
      found=0
      ;;
  esac
  shopt -u nocasematch
  return "$found"
}

FAILED=false
SCANNED=0

while IFS= read -r file; do
  [[ -n "$file" ]] || continue
  gate_is_excluded "$file" && continue
  case "$file" in
    .arkos/scripts/rules/*) continue ;;
  esac
  if is_key_file_name "$file"; then
    echo "ERROR: key file in the change: $file (rule: key-file-name)"
    FAILED=true
    continue
  fi
  added="$(gate_added_lines "$ROOT" "$file")"
  [[ -n "$added" ]] || continue
  SCANNED=$((SCANNED + 1))
  i=0
  while [[ "$i" -lt "${#RULE_NAMES[@]}" ]]; do
    if printf '%s\n' "$added" | grep -E -e "${RULE_PATTERNS[$i]}" >/dev/null; then
      echo "ERROR: possible secret in $file (rule: ${RULE_NAMES[$i]})"
      FAILED=true
    fi
    i=$((i + 1))
  done
done < <(gate_changed_files "$ROOT")

if [[ "$FAILED" == "true" ]]; then
  echo "Remove the value and keep secrets in the configured secret store. The match was not printed."
  exit 1
fi

echo "OK: no credential-shaped text in added lines ($SCANNED files, ${#RULE_NAMES[@]} rules)."
exit 0
