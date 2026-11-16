# Frontier advisory

Read this before you recommend or run a frontier advisory. The parent (the agent running the skill, in Claude Code or Codex) keeps lifecycle ownership throughout. The advisor reads, reports and stops.

## What it is

- A bounded architecture review by an explicitly selected model, in a separate `claude` or `codex` process started by `scripts/run-reviewer.sh`.
- Never the required cross-model review. If the user wants a frontier model from the other family as the *required* reviewer, run the normal review with `--model`, record it as a review and not an advisory.
- The advisor never changes lifecycle state, edits files, approves transitions, waives gates or widens its assignment.
- The parent never switches its own model for this. The subprocess gets repository files and a focused prompt, never the parent's conversation.

## Configuration

`roadmap.md` may carry `Advisor: <cli> <model-id>`, e.g. `Advisor: claude claude-fable-5-1` or `Advisor: codex gpt-6.1-sol`. It names a model and grants nothing. The user can also name a model when authorizing. Either host may use either CLI. Don't assume a model exists, is more capable or costs more than its configuration says. An unknown model fails in the script (exit 4) and the user decides what's next.

## Authorization

**No invocation without authorization covering this model, this purpose (architectural review) and this scope.** To get it, tell the user:

1. why more review is justified (the trigger from `SKILL.md`)
2. what will be reviewed (scope, files, diff range)
3. which CLI and model will run
4. that it uses extra tokens, quota or money. Say which where known (e.g. "your Codex enterprise quota"), and don't invent estimates.

Declined → continue the standard workflow; nothing is blocked.

| Scope | User says, e.g. | Recorded in | Valid until |
|---|---|---|---|
| single | "use the frontier model to review this design" | the advisory's `Authorization:` line | that one invocation |
| phase | "…for architecture reviews during phase 4 without asking" | `Advisory:` line in the Phase block of `phase-status.md` | phase close (the reset clears it) |
| session | "for this session, whenever useful" | the advisory's `Authorization:` line only | this parent session ends |
| project | "for this project, without asking each time" | a `decisions.md` entry (format below) | a later entry revokes it |

Rules:

- Ambiguous scope → single.
- A grant that names no model covers the roadmap's `Advisor:` model. With no `Advisor:` line, ask which model; don't reuse one from an earlier grant.
- Narrower never implies broader. One model doesn't cover another, one phase doesn't cover the next, one project doesn't cover another, and architecture review doesn't cover implementation or debugging.
- A record of a past grant is history, not permission. A `session` line in any file never authorizes a new session.
- Revocation ("stop using the frontier model") applies immediately. For project scope, append a revoking `decisions.md` entry. For phase scope, set `Advisory: none — revoked <date>`.
- If the user authorized an alias (`fable`), record the resolved ID from the first run. Later runs pass that ID as `--model` and `--expect-model`, never the alias, so a new model never runs on an old grant.

Before **every** invocation, name the grant you rely on (scope, model, words, date) and check it still applies. No grant → ask.

Project-scope entry in `decisions.md`:

```
## D-007 — Frontier advisory authorized (2026-11-16, phase 4)
**Context:** <why the user granted it>
**Decision:** `codex gpt-6.1-sol` may run architectural advisories in this project without asking. User: "<words>"
**Alternatives:** ask per invocation
**Consequences:** architectural review only; any other model or purpose still needs asking. Revoked by a later entry.
```

## Running it

Ordinary reviews come first: run an advisory only when they aren't enough, never twice on the same unchanged scope. Keep the prompt and file list tight. If it fails, don't retry without the user's say-so: a failed call has already used quota.

```bash
<skill-dir>/scripts/run-reviewer.sh --cli claude|codex --model <id> [--expect-model <id>] \
  --prompt-file <prompt.md> [--base <base>] --out docs/phases/phase-N/reviews/<scope>-advisory-<model>.md
```

Prompt:

```
You are an architecture advisor. You did not write this work and you do not own the project.
Assignment: <the specific question, e.g. "is the file-backed cache in design.md justified by
the requirements?">. Read docs/roadmap.md, docs/phases/phase-N/design.md,
implementation-plan.md <and named files>. The diff, if any, is appended.
Challenge the design's assumptions against the stated requirements. Report, in this order:
## Assumptions examined
## Findings — each: confirmed problem | plausible risk | open question; P1–P4; dimension;
   evidence (file:line or doc section); consequence
## Trade-offs
## Alternatives considered
## Recommendations
## Uncertainties
No style preferences or hypothetical requirements. Stay within the assignment. Do not edit files.
```

## Report and triage

Fill the header from `templates/advisory.md` with the script's output. On failure, still write the file with `Status: failed — <diagnostics>` and no findings, so the attempt and its cost are on record. It counts for nothing.

Triage actionable findings like review findings: accept / reject / defer, tracked P1–P4 with a dimension. Accepted design changes follow the normal route (`decisions.md` + user approval → `planned` sub-phase). Phase close gates don't change: an advisory adds findings to triage, never a gate of its own.
