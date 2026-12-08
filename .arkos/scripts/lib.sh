#!/usr/bin/env bash
# Shared helpers for ARK OS gate scripts. Sourced, never executed.
# Written for bash 3.2 (macOS) and for the GitHub-hosted runner.
#
# File lists come from git diffs of explicit paths. This file does not walk
# the untracked nested clone at ./arkos or ./copilot-worktrees.

# True when PATH must not be used as a scan root.
# GitHub Actions checks this repository out at /home/runner/work/arkos/arkos.
# That directory is the repository, so a git toplevel is allowed even when the
# path ends in arkos/arkos. A nested ./arkos clone (its parent is another git
# toplevel) and ./copilot-worktrees are refused. A path that is not a git
# toplevel and only looks like those trees is refused too.
gate_refuse_root() {
  local path="$1"
  local parent self_top parent_top rel
  [[ -n "$path" && -d "$path" ]] || return 1
  # pwd -P matches git rev-parse, which resolves /tmp to /private/tmp on macOS.
  path="$(CDPATH= cd -- "$path" && pwd -P)"
  parent="$(dirname "$path")"
  self_top="$(git -C "$path" rev-parse --show-toplevel 2>/dev/null || true)"
  parent_top="$(git -C "$parent" rev-parse --show-toplevel 2>/dev/null || true)"
  if [[ -n "$self_top" && -d "$self_top" ]]; then
    self_top="$(CDPATH= cd -- "$self_top" && pwd -P)"
  fi
  if [[ -n "$parent_top" && -d "$parent_top" ]]; then
    parent_top="$(CDPATH= cd -- "$parent_top" && pwd -P)"
  fi

  if [[ -n "$parent_top" ]]; then
    rel="${path#"$parent_top"/}"
    case "$rel" in
      arkos|arkos/*|copilot-worktrees|copilot-worktrees/*)
        return 0
        ;;
    esac
  fi

  if [[ "$self_top" != "$path" ]]; then
    case "$path" in
      */copilot-worktrees|*/copilot-worktrees/*|*/arkos/arkos|*/arkos/arkos/*)
        return 0
        ;;
    esac
  fi
  return 1
}

# True for a repo-relative path that must not be read.
gate_is_excluded() {
  case "$1" in
    arkos|arkos/*|./arkos|./arkos/*|copilot-worktrees|copilot-worktrees/*|./copilot-worktrees|./copilot-worktrees/*)
      return 0
      ;;
  esac
  return 1
}

# Prints repo-relative paths changed in this run, one per line.
# CI pull request: origin/$GITHUB_BASE_REF...HEAD
# CI push: HEAD~1..HEAD, or every tracked file on the first commit
# Local: index, work tree, and commits origin/main does not have
gate_changed_files() {
  local root="$1"
  local list=""
  if [[ -n "${CI:-}" ]]; then
    if [[ -n "${GITHUB_BASE_REF:-}" ]]; then
      git -C "$root" fetch origin "${GITHUB_BASE_REF}" --quiet 2>/dev/null || true
      list="$(git -C "$root" diff --name-only --diff-filter=ACMR "origin/${GITHUB_BASE_REF}...HEAD" 2>/dev/null || true)"
    elif git -C "$root" rev-parse --verify -q 'HEAD~1^{commit}' >/dev/null 2>&1; then
      list="$(git -C "$root" diff --name-only --diff-filter=ACMR HEAD~1 HEAD 2>/dev/null || true)"
    else
      list="$(git -C "$root" ls-tree -r HEAD --name-only 2>/dev/null || true)"
    fi
  else
    list="$(
      git -C "$root" diff --cached --name-only --diff-filter=ACMR 2>/dev/null || true
      git -C "$root" diff --name-only --diff-filter=ACMR 2>/dev/null || true
      if git -C "$root" rev-parse --verify -q 'origin/main^{commit}' >/dev/null 2>&1; then
        git -C "$root" diff --name-only --diff-filter=ACMR origin/main...HEAD 2>/dev/null || true
      fi
    )"
  fi
  printf '%s\n' "$list" | awk 'NF && !seen[$0]++ && $0 !~ /^(arkos|copilot-worktrees)(\/|$)/ { print }'
}

# Prints added lines for one repo-relative file, without the leading '+'.
# Deleted files and /dev/null produce nothing.
gate_added_lines() {
  local root="$1"
  local file="$2"
  local blob=""
  if gate_is_excluded "$file"; then
    return 0
  fi
  if [[ -n "${CI:-}" ]]; then
    if [[ -n "${GITHUB_BASE_REF:-}" ]]; then
      blob="$(git -C "$root" diff -U0 --no-color --diff-filter=ACMR "origin/${GITHUB_BASE_REF}...HEAD" -- "$file" 2>/dev/null || true)"
    elif git -C "$root" rev-parse --verify -q 'HEAD~1^{commit}' >/dev/null 2>&1; then
      blob="$(git -C "$root" diff -U0 --no-color --diff-filter=ACMR HEAD~1 HEAD -- "$file" 2>/dev/null || true)"
    fi
  else
    blob="$(
      git -C "$root" diff -U0 --no-color --cached -- "$file" 2>/dev/null || true
      git -C "$root" diff -U0 --no-color -- "$file" 2>/dev/null || true
      if git -C "$root" rev-parse --verify -q 'origin/main^{commit}' >/dev/null 2>&1; then
        git -C "$root" diff -U0 --no-color origin/main...HEAD -- "$file" 2>/dev/null || true
      fi
    )"
  fi
  printf '%s\n' "$blob" | awk '
    /^\+\+\+ / {
      if ($0 ~ /\/dev\/null$/) { skip = 1; next }
      skip = 0
      next
    }
    skip { next }
    /^\+/ { sub(/^\+/, ""); print }
  '
}
