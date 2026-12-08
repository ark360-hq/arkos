# ADR-0008: Enforcement lives in the repository

**Status:** Accepted

**Date:** 2026-12-09

**Supersedes:** (none)

**Superseded by:** (none)

---

## Context

ADR-0001 makes `AGENTS.md` the portable instruction file. ADR-0004 adds an optional Claude Code layer that must not become a second copy of the rules. Cursor and Grok Build also read `AGENTS.md`, plus `.cursor/rules/`. A rule that exists only as an assistant setting is invisible to the other assistant and invisible to CI.

## Decision

This project will keep canonical rules, the spec workflow, pull request conventions, and test gates in `AGENTS.md` and plain files under `docs/`. `CLAUDE.md` and `.cursor/rules/arkos.mdc` stay thin pointers. Slash commands may stay, and they call repository scripts. A rule that an assistant enforces must also exist as a script, a git hook, a test, or a ruleset. CI does not call an AI model.

## Consequences

Plus: Claude Code and Cursor or Grok Build read the same rules, and CI can check the pointers.

Plus: `.claude/` stays. Nothing that Claude Code needs is removed.

Minus: Pointer files must be kept short, or the conformance check warns.

Minus: A script and a prose rule can still drift if a later change updates only one of them. The conformance check covers the pointers and the standard scripts, not every sentence.
