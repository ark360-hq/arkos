#!/usr/bin/env bash
# ArkOS conformance check.
# Assistant-neutral: bash + grep, and python3 only to compare MCP server names.
# No network, no AI, no secrets. Values in MCP files are never printed.
#
# Usage: bash .arkos/scripts/check-conformance.sh [--root DIR] [--md] [--help]
#   exit 0 = no FAIL, exit 1 = at least one FAIL, exit 2 = could not run.
#   WARN never fails the run.
#
# Does not walk ./arkos (untracked nested clone) or ./copilot-worktrees.
# Those paths are refused when passed as --root.
set -uo pipefail

usage() {
  cat <<'EOF'
Usage: check-conformance.sh [--root DIR] [--md] [--help]

Prints one row per check. FAIL exits 1. WARN does not.
EOF
}

ROOT="."
MD=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --root)
      [[ $# -ge 2 ]] || { echo "ERROR: --root needs a value" >&2; exit 2; }
      ROOT="$2"
      shift 2
      ;;
    --md) MD=1; shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [[ ! -d "$ROOT" ]]; then
  echo "ERROR: not a directory: $ROOT" >&2
  exit 2
fi
ROOT="$(CDPATH= cd -- "$ROOT" && pwd)"
case "$ROOT" in
  */copilot-worktrees|*/copilot-worktrees/*|*/arkos/arkos|*/arkos/arkos/*)
    echo "ERROR: refusing to scan this path" >&2
    exit 2
    ;;
esac
cd "$ROOT" || exit 2

fails=0
warns=0
rows=()
report() {
  local level="$1" id="$2" msg="$3"
  if [[ "$level" == "FAIL" ]]; then
    fails=$((fails + 1))
  fi
  if [[ "$level" == "WARN" ]]; then
    warns=$((warns + 1))
  fi
  rows+=("$level|$id|$msg")
}
has_file() { [[ -e "$1" || -L "$1" ]]; }
lines_of() { wc -l < "$1" | tr -d ' '; }

if has_file AGENTS.md && [[ -s AGENTS.md ]]; then
  report PASS C1 "AGENTS.md present"
else
  report FAIL C1 "AGENTS.md missing or empty (canonical instructions)"
fi

if [[ -L CLAUDE.md ]]; then
  case "$(readlink CLAUDE.md)" in
    AGENTS.md|./AGENTS.md) report PASS C2 "CLAUDE.md is a symlink to AGENTS.md" ;;
    *) report FAIL C2 "CLAUDE.md symlink does not point at AGENTS.md" ;;
  esac
elif has_file CLAUDE.md; then
  if ! grep -qE '@AGENTS\.md|AGENTS\.md' CLAUDE.md; then
    report FAIL C2 "CLAUDE.md does not reference AGENTS.md"
  elif [[ "$(lines_of CLAUDE.md)" -gt 40 ]]; then
    report WARN C2 "CLAUDE.md is $(lines_of CLAUDE.md) lines; keep it a pointer (40 or fewer)"
  else
    report PASS C2 "CLAUDE.md is a thin pointer"
  fi
else
  report FAIL C2 "CLAUDE.md missing (pointer for Claude Code)"
fi

cursor_ok=0
cursor_seen=0
for f in .cursor/rules/*.mdc; do
  [[ -e "$f" ]] || continue
  cursor_seen=1
  if grep -q 'alwaysApply: *true' "$f" && grep -q 'AGENTS\.md' "$f"; then
    if [[ "$(lines_of "$f")" -gt 60 ]]; then
      report WARN C3 "$f is $(lines_of "$f") lines; move rules into AGENTS.md or docs/"
    fi
    cursor_ok=1
  fi
done
if [[ "$cursor_ok" -eq 1 ]]; then
  report PASS C3 "Cursor rule is always-on and points at AGENTS.md"
elif [[ "$cursor_seen" -eq 1 ]]; then
  report FAIL C3 ".cursor/rules/*.mdc exists but none is alwaysApply true and pointing at AGENTS.md"
else
  report FAIL C3 "no .cursor/rules/*.mdc pointer"
fi

unresolved=""
for f in CLAUDE.md .cursor/rules/*.mdc; do
  [[ -e "$f" ]] || continue
  refs="$(grep -oE '`[A-Za-z0-9_./-]+\.(md|mdc|sh|yml|json)`' "$f" | tr -d '`' | sort -u || true)"
  for p in $refs; do
    case "$p" in
      http*|*/node_modules/*|arkos/*|copilot-worktrees/*) continue ;;
    esac
    has_file "$p" || unresolved="$unresolved $f->$p"
  done
done
if [[ -z "$unresolved" ]]; then
  report PASS C4 "pointer references resolve"
else
  report FAIL C4 "unresolved references:$unresolved"
fi

target_exists() {
  local t="$1"
  if [[ -f Makefile ]] && grep -qE "^${t}:" Makefile; then
    return 0
  fi
  if [[ -f justfile ]] && grep -qE "^${t}( |:)" justfile; then
    return 0
  fi
  if [[ -f package.json ]] && grep -qE "\"${t}\" *:" package.json; then
    return 0
  fi
  if [[ "$t" == "verify" && -f scripts/verify.sh ]]; then
    return 0
  fi
  if [[ "$t" == "conformance" && -f .arkos/scripts/check-conformance.sh ]]; then
    return 0
  fi
  return 1
}
if target_exists verify; then
  report PASS C5a "verify target present"
else
  report FAIL C5a "no verify target (Makefile, justfile, package.json script, or scripts/verify.sh)"
fi
if target_exists gates; then
  report PASS C5b "gates target present"
else
  report WARN C5b "no gates target (script gates only, fast)"
fi
if target_exists conformance; then
  report PASS C5c "conformance target present"
else
  report FAIL C5c "conformance check not installed (.arkos/scripts/check-conformance.sh)"
fi

wf=""
for f in .github/workflows/*.yml .github/workflows/*.yaml; do
  [[ -f "$f" ]] || continue
  case "$f" in
    arkos/*|copilot-worktrees/*) continue ;;
  esac
  wf="$wf $f"
done

if [[ -z "$wf" ]]; then
  report FAIL C6 "no GitHub Actions workflows"
  report FAIL C7 "no GitHub Actions workflows to inspect"
else
  missing=""
  na=""
  for stage in plan-gate build-gate ship-gate run-readiness; do
    if grep -qE "^  ${stage}:" $wf; then
      continue
    fi
    m=""
    if [[ -f .arkos/ci-stages.map ]]; then
      m="$(grep -E "^${stage}=" .arkos/ci-stages.map || true)"
      m="${m%%$'\n'*}"
      m="${m#*=}"
    fi
    if [[ -z "$m" ]]; then
      missing="$missing $stage"
    elif [[ "$m" == "n/a" ]]; then
      na="$na $stage"
    elif grep -qE "^  ${m}:" $wf; then
      continue
    else
      missing="$missing $stage(mapped to missing job $m)"
    fi
  done
  if ! grep -qE '^  conformance:' $wf; then
    missing="$missing conformance"
  fi
  if [[ -n "$na" ]]; then
    report WARN C6n "stages recorded as n/a in .arkos/ci-stages.map:$na"
  fi
  if [[ -z "$missing" ]]; then
    report PASS C6 "all standard CI jobs present or mapped"
  else
    report FAIL C6 "missing CI jobs:$missing"
  fi

  ai=""
  for f in $wf; do
    hits="$(grep -nEi 'anthropic|claude-code-action|claude_code|ANTHROPIC_API_KEY|CLAUDE_CODE_OAUTH_TOKEN|OPENAI_API_KEY|XAI_API_KEY|CURSOR_API_KEY|cursor-agent|grok' "$f" || true)"
    while IFS= read -r hit; do
      [[ -n "$hit" ]] || continue
      content="${hit#*:}"
      trimmed="$(printf '%s' "$content" | sed 's/^[[:space:]]*//')"
      case "$trimmed" in
        \#*) continue ;;
      esac
      ai="$f:$hit"
      break
    done <<< "$hits"
    [[ -z "$ai" ]] || break
  done
  if [[ -z "$ai" ]]; then
    report PASS C7 "no workflow calls an AI assistant"
  elif grep -q 'continue-on-error: *true' $wf; then
    short="$(printf '%s' "$ai" | cut -c1-120)"
    report WARN C7 "AI reference found; confirm it is continue-on-error and not a required check: $short"
  else
    short="$(printf '%s' "$ai" | cut -c1-120)"
    report FAIL C7 "AI reference in a blocking workflow: $short"
  fi
fi

sections=("Implemented" "CI/CD" "Blocked or failing" "Recommended next steps" "Next")
miss=""
if has_file docs/reporting.md; then
  for s in "${sections[@]}"; do
    if ! grep -qiE "^#{1,4} *${s}\b" docs/reporting.md; then
      miss="$miss '$s'"
    fi
  done
  if [[ -z "$miss" ]]; then
    report PASS C8 "docs/reporting.md has all five sections"
  else
    report FAIL C8 "docs/reporting.md missing sections:$miss"
  fi
else
  report FAIL C8 "docs/reporting.md missing"
fi
if has_file .github/pull_request_template.md; then
  if grep -qi 'reporting.md' .github/pull_request_template.md || grep -qi 'Recommended next steps' .github/pull_request_template.md; then
    report PASS C8b "PR template follows the reporting format"
  else
    report WARN C8b "PR template does not link docs/reporting.md or use its sections"
  fi
else
  report WARN C8b "no .github/pull_request_template.md"
fi

mcp_names() {
  python3 - "$1" <<'PY'
import json, sys
try:
    with open(sys.argv[1], "r", encoding="utf-8") as handle:
        data = json.load(handle)
    servers = data.get("mcpServers", {})
    print(" ".join(sorted(servers.keys())))
except Exception:
    sys.exit(1)
PY
}
cl=""
cu=""
for f in .mcp.json .mcp.json.example; do
  if has_file "$f"; then
    cl="$f"
    break
  fi
done
for f in .cursor/mcp.json .cursor/mcp.json.example; do
  if has_file "$f"; then
    cu="$f"
    break
  fi
done
if [[ -z "$cl" && -z "$cu" ]]; then
  report WARN C9 "no MCP config for either assistant (acceptable if the repo uses none)"
elif [[ -z "$cl" || -z "$cu" ]]; then
  report FAIL C9 "MCP config on one side only (claude: ${cl:-none}, cursor: ${cu:-none})"
else
  a="$(mcp_names "$cl" 2>/dev/null || true)"
  b="$(mcp_names "$cu" 2>/dev/null || true)"
  if [[ -n "$a" && "$a" == "$b" ]]; then
    report PASS C9 "MCP servers match ($cl and $cu)"
  else
    report FAIL C9 "MCP server names differ or could not be read ($cl and $cu)"
  fi
fi

if [[ -f .claude/settings.json ]] && grep -qE '"deny"|"hooks": *\{ *"' .claude/settings.json; then
  if has_file scripts/agent-guard.sh || has_file .arkos/scripts/check-agent-rules.sh; then
    report PASS C10 "assistant deny rules have a neutral script equivalent"
  else
    report WARN C10 ".claude/settings.json holds deny rules or hooks with no neutral script"
  fi
else
  report PASS C10 "no assistant-only enforcement found"
fi

# C11 reads .arkos/ci-standard.yml when it is present. WARN when it is absent,
# so a repo that has not adopted the file yet does not fail on this check alone.
if [[ ! -f .arkos/ci-standard.yml ]]; then
  report WARN C11 "no .arkos/ci-standard.yml"
else
  required_check="$(grep -E '^required-check:' .arkos/ci-standard.yml | head -1 | awk '{print $2}' || true)"
  if [[ -z "$required_check" ]]; then
    report FAIL C11 "ci-standard.yml has no required-check"
  elif [[ -z "$wf" ]] || ! grep -qE "^  ${required_check}:" $wf; then
    report FAIL C11 "required check ${required_check} is not a job in .github/workflows"
  else
    report PASS C11a "required check ${required_check} is a workflow job"
  fi

  section=""
  current=""
  current_required=""
  stage_missing=""
  stage_optional=""
  script_missing=""
  flush_stage() {
    [[ -n "$current" ]] || return 0
    if [[ -n "$wf" ]] && grep -qE "^  ${current}:" $wf; then
      current=""
      return 0
    fi
    if [[ "$current_required" == "true" ]]; then
      stage_missing="$stage_missing $current"
    else
      stage_optional="$stage_optional $current"
    fi
    current=""
  }
  while IFS= read -r line || [[ -n "$line" ]]; do
    case "$line" in
      stages:) section="stages"; continue ;;
      scripts:) flush_stage; current=""; section="scripts"; continue ;;
    esac
    if [[ "$section" == "stages" ]]; then
      case "$line" in
        "  - id: "*)
          flush_stage
          current="${line#"  - id: "}"
          current_required="false"
          ;;
        "    required: true") current_required="true" ;;
        "    required: false") current_required="false" ;;
      esac
    elif [[ "$section" == "scripts" ]]; then
      case "$line" in
        "  - "*.sh)
          path="${line#"  - "}"
          case "$path" in
            arkos/*|copilot-worktrees/*) continue ;;
          esac
          if [[ ! -f "$path" ]]; then
            script_missing="$script_missing $path"
          elif [[ ! -x "$path" ]]; then
            script_missing="$script_missing $path(not executable)"
          elif ! "$path" --help >/dev/null 2>&1; then
            script_missing="$script_missing $path(--help failed)"
          fi
          ;;
      esac
    fi
  done < .arkos/ci-standard.yml
  flush_stage
  if [[ -n "$stage_missing" || -n "$script_missing" ]]; then
    report FAIL C11 "ci-standard.yml gaps: jobs:${stage_missing:- none}; scripts:${script_missing:- none}"
  else
    report PASS C11 "ci-standard.yml jobs and scripts are present"
  fi
  if [[ -n "$stage_optional" ]]; then
    report WARN C11b "optional stages not present in workflows:$stage_optional"
  fi
fi

if [[ "$MD" -eq 1 ]]; then
  echo "| Level | Check | Result |"
  echo "|---|---|---|"
  for r in "${rows[@]}"; do
    IFS='|' read -r l i m <<< "$r"
    echo "| $l | $i | $m |"
  done
else
  for r in "${rows[@]}"; do
    IFS='|' read -r l i m <<< "$r"
    printf '%-5s %-4s %s\n' "$l" "$i" "$m"
  done
fi
echo "conformance: $fails fail, $warns warn"
[[ "$fails" -eq 0 ]]
