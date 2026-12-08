#!/usr/bin/env bash
# Shared helpers for ARK OS gate scripts. Sourced, never executed.
# Written for bash 3.2 (macOS) and for the GitHub-hosted runner.
#
# File lists come from git diffs of explicit paths. This file does not walk
# the untracked nested clone at ./arkos or ./copilot-worktrees.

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
