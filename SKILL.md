---
name: agentic-engineering-sdlc
description: Use when a software project is built with AI agents across many sessions and follows a roadmap of phases — creating the roadmap, starting a phase, writing a phase design or implementation plan, reviewing a phase, starting or continuing a sub-phase (fix round, patch cycle, stabilization), closing a phase, or tagging a release (patch and UI rounds too). Also when a repo has docs/phase-status.md or docs/roadmap.md.
---

# Agentic Engineering SDLC

## Overview

A controlled lifecycle for delivering software with agents: roadmap → phases → independent review → sub-phases → close. **The repo is the single source of truth**: where the project stands lives in `docs/phase-status.md`, every step leaves a file behind, and nothing closes without a review by a *different* model family than the one that wrote the code. Reviews ask two questions: did we build it right (correctness), and are we building the right thing the right way (architecture).

The agent running this skill is the **parent**, whether it runs in Claude Code or Codex. It owns lifecycle state, triage, user approvals and gates. Reviewers and advisors are separate read-only processes that return a report and nothing else. Never switch the parent's own model to get a review.

**IDs carry a gloss when the user reads them.** In approval requests, gate reports, triage summaries and status updates, follow every decision, finding, queue item, edge or issue ID with a few words in brackets: "D-12 (cache keys by path)", "Q3 (trailing line not counted)". Every time, not only the first. The user does not keep the numbers in their head.

This skill owns *structure and gates*. Per-step technique comes from superpowers (brainstorming, writing-plans, subagent-driven-development / executing-plans, test-driven-development, receiving-code-review, finishing-a-development-branch). Where those skills name a save path, use the path below instead.

## Layout

```
docs/
  roadmap.md                  # all phases: goal, scope, status
  phase-status.md             # ONLY "where are we now" — active phase/sub-phase, base SHA, queue, gates
  decisions.md                # append-only decision log
  phases/phase-<N>/
    design.md
    implementation-plan.md
    phase-<N>.<M>-brief.md    # one per sub-phase
    phase-<N>.<M>-complete.md # one per sub-phase, written at close
    phase-<N>-complete.md     # written at phase close
    reviews/<scope>-<reviewer>.md   # e.g. design-codex.md, phase-codex.md, 4.2-claude.md
    reviews/<scope>-advisory-<model>.md   # optional frontier advisory
```

Templates for every file are in `templates/`. Copy the template; every heading in it is a required slot — write `n/a` rather than delete one. When you edit an existing file that predates a template, add its missing slots.

**Base SHAs make review diffs exact.** `Base:` = HEAD before any work on that phase or sub-phase, recorded in the same commit as the setup docs. The review diff `git diff <base>..HEAD` then holds the design or brief plus the work — which the reviewer needs anyway.

Never mirror project state into agent memory files — memory goes stale; `phase-status.md` doesn't.

## Entry points

**Before any entry point:** read `docs/phase-status.md`, then tell the user which phase/sub-phase you'll act on and wait for confirmation. A request that already names the phase/sub-phase counts as confirmation. If `roadmap.md` names a program, also follow Programs (cross-repo) below.

| User says | Do |
|---|---|
| "set up the roadmap" / new project | Brainstorm with the user → `roadmap.md`, `phase-status.md` (Phase 1, not started), `decisions.md`. |
| "start phase N" | 1. Record `Base: <git rev-parse HEAD>` in `phase-status.md`. 2. Design (brainstorming) → `design.md`. 3. Plan (writing-plans) → `implementation-plan.md`. If the plan is too big for one reviewable change, split it into **planned** sub-phases N.1, N.2… in the plan. A plan may prepare a release early, but schedules public tags only after the phase review and its triage. 4. **Cross-model review of design + plan** → triage → user approves before any code. |
| implement | superpowers execution skills; update the queue in `phase-status.md` as items finish. |
| "review phase N" | Cross-model review of `git diff <base>..HEAD` against design + plan, both dimensions → `reviews/phase-<reviewer>.md` → triage. Accepted findings become tracked items (see Tracking) and are **proposed** as stabilization sub-phases, or as a `planned` sub-phase when an architecture finding needs a design change (see Review dimensions); starting one is its own entry point. Typo-level doc fixes: just do them. |
| "start sub-phase N.M" | Fill the Sub-phase block of `phase-status.md` (the Phase block stays — the phase is still open); write `phase-<N>.<M>-brief.md` from the template; commit both. Works whether the work came from a review, user testing, or the plan. The brief may be executed by a separate session. |
| "continue sub-phase" | Read `phase-status.md` + the brief; work the queue in order, marking `← CURRENT`. |
| "release vX" / "tag" / any tag, patch or UI round included | The release gate (see Releases below). Never tag outside it. |
| "close sub-phase" / "close phase" | Run the exit gates below. If any fails, append a dated `Close blocked: <failing gates>` line to Notes in `phase-status.md` and give the user options. Otherwise write the `-complete.md` record (sub-phase: from status; phase: summary table of all sub-phases + deferred items), update `roadmap.md`, clear the Sub-phase block (sub-phase) or reset `phase-status.md` to the next phase (phase). Ask before starting the next phase. |

## Tracking

Rank every tracked item P1–P4 on the review scale, whatever its source (review, user testing, plan). Findings also carry their dimension (`correctness`, `architecture` or `both`); items without one predate it and read as correctness. If the repo uses GitHub issues: one issue per accepted finding (priority and dimension in the body), closed with a comment naming root cause + commit. Otherwise the queue in `phase-status.md` is the tracker, one line per item:

```
- [ ] Q3 (P1 correctness) Lines() ignores unterminated last line — src: reviews/phase-codex.md#1
- [x] Q3 (P1 correctness) Lines() ignores unterminated last line — a1b2c3d: counted only "\n"; now +1 for trailing content
```

## Review dimensions

| | Correctness — did we build it right? | Architecture — are we building the right thing, the right way? |
|---|---|---|
| Asks | Requirements and acceptance criteria met, design/plan followed, edge cases and failures handled, invariants kept, no regressions, tests prove it, scope complete | Design fits requirements and constraints; sensible boundaries; no needless complexity or coupling; sound trade-offs; system invariants and failure modes covered; fits later roadmap phases; still right given what implementation revealed |
| P1 | Bug: wrong observable behaviour | Design makes a stated requirement or invariant unreachable |
| P2 | Design/plan mismatch or incomplete step | Design does not fit the requirements, with a concrete consequence |
| P3 | Test gap, incl. tests asserting mechanism | Complexity no requirement needs |
| P4 | Fragile for later phases (see `roadmap.md`) | same |

Architecture challenges the design itself, not just conformance to it: a correct, fully tested implementation of an unsuitable design is an architecture finding. Architecture findings cite a requirement or a concrete consequence; style preferences and hypothetical requirements are not findings.

| Scope | Emphasis |
|---|---|
| design + plan | architecture, plus requirement completeness, feasibility, risks, simplifications, missing acceptance criteria |
| phase | both |
| stabilization sub-phase | correctness, regressions, the original findings resolved. Architecture only when: the fix exposes a design flaw, it is the second attempt at the same behaviour, the fix changes a design assumption, or a local fix has system-level side effects |

**An accepted architecture finding that needs a design change** gets a `decisions.md` entry and user approval, then a `planned` sub-phase with the amended design, never a stabilization sub-phase. Deferring an accepted architecture P1 past the phase close needs a user waiver.

## Programs (cross-repo)

Only when the `Program:` line in `roadmap.md` names a program file. Otherwise skip this section.

A program file lives in a coordination repo shared by several repos. It holds exported contracts and dependency edges (IDs like `E1`). It is the record; follow its own protocol where it says more.

| When | Do |
|---|---|
| Phase start, sub-phase start | Before design or the brief: read the program file. List open `cross-repo` issues here and in every provider you wait on (`gh issue list -R <repo> --label cross-repo`). Fill the Program block of `phase-status.md`. If an edge this work needs is not delivered, tell the user and ask how to proceed before any design. |
| You need something from another repo | A `cross-repo` issue in the provider repo, title `[from <repo>] …`, naming the edge ID. |
| Phase close, after the gates | 1. Update the edge status and contract table in the program file: its own commit in the coordination repo, approved like any commit. 2. Exported contract changed → a release through the release gate. 3. Once the tag is out and its checks passed, notify each consumer with a `cross-repo` issue in its repo naming the edge and version. |

A `SendMessage` ping to a live session (find it with `ListAgents`) is optional, after the issue exists. It is never the only notice: sessions end and messages are lost.

## Sub-phase kinds

| Kind | From | Allowed | Not allowed |
|---|---|---|---|
| `planned` | split in the implementation plan, or an accepted architecture finding | features within the approved design; a design amendment approved via `decisions.md` | design changes without a `decisions.md` entry and user approval |
| `stabilization` | review findings, bugs | bug fixes, missing designed behaviour, tests, docs | new features, architecture changes, new dependencies |

## Briefs describe outcomes, not code

A brief states the observable behaviour (input → expected output table), the boundary where it's tested, files in/out of scope, and the definition of done. It may cite the root cause; it never prescribes the implementation or asserts internal state as the acceptance test. Expected outputs the design doesn't state are marked `(inferred)` and confirmed with the user — or recorded in `decisions.md` — before implementation. A brief that dictates the fix lets a wrong fix pass its own test — and you get N.M+1, N.M+2 for the same behaviour.

## Cross-model review

The reviewer must be a different model family from the **author**: Anthropic wrote it → review with `codex`; OpenAI wrote it → review with `claude`. The author is whoever wrote the code under review, recorded as `Author:` in `phase-status.md`. It is not necessarily the parent. The family comes from the model that ran, not the host: Codex can run non-OpenAI providers. If you can't tell, ask. When authorship is mixed, record `Author: mixed`; the review header then names the commits the reviewer's own family wrote, and only the user decides whether those need a second review or a waiver.

Reviewers are read-only and write nothing but their report. Run them through `scripts/run-reviewer.sh` in this skill's directory. It starts a separate process with an explicit model and restricts it to reading files. It also fails if the repo changed, if the CLI failed or if the report is empty, and it never retries:

```bash
# Run the tests yourself first: the reviewer can't build. Put their output in the prompt.
<skill-dir>/scripts/run-reviewer.sh --cli codex|claude --model <id|default> \
  --prompt-file <prompt.md> --base <base> --out docs/phases/phase-N/reviews/<scope>-<reviewer>.md
```

Copy the `cli`, `resolved_model` and `status` lines it prints into the review header. Prompt (`--base` appends the diff; omit it for a design review):

```
You are reviewing work you did not write. Read docs/roadmap.md, docs/phases/phase-N/design.md
and implementation-plan.md (and the brief, for a sub-phase). The diff is appended below.
Tag every finding with its dimension:
- correctness: requirements and acceptance criteria met, design/plan followed, edge cases,
  failures, invariants, regressions, tests, completeness.
- architecture: challenge the design itself: fit to requirements and constraints, boundaries,
  needless complexity, coupling, trade-offs, failure modes, fit with later roadmap phases,
  and what implementation revealed. Cite a requirement or concrete consequence; no style
  preferences or hypothetical requirements.
Emphasis for this scope: <row from the scope table in Review dimensions>.
Rank P1 bug, or design that makes a stated requirement unreachable; P2 design/plan mismatch
or incomplete step, or design unfit for the requirements with a concrete consequence; P3 test
gap (incl. tests asserting mechanism), or complexity no requirement needs; P4 fragile for later
phases. Each finding: P-rank, dimension, file:line, evidence, why.
Test results from the author (you cannot run them): <output>.
Do not edit files.
```

| Scope | When | Required? |
|---|---|---|
| design + plan | before implementation | yes |
| phase diff | before closing the phase | yes |
| sub-phase diff | before closing a sub-phase | yes for stabilization; planned: at the phase review |
| release diff (previous tag..candidate) | before tagging | yes, unless existing reviews already cover that whole range |

**Triage** (author, using superpowers:receiving-code-review): leave the reviewer's text verbatim; add only the header lines from `templates/review.md` at the top and a `## Triage` table at the bottom. Every finding gets a dimension and `accept` / `reject: <reason>` / `defer: <item>`; findings the author spotted go in the same table marked `author`. Disagreements go to the user. Review files without a Dimension column predate it; leave them as they are. **Fallback:** if the other CLI is unavailable or the script fails, review in a fresh subagent and write `Cross-model: NO — <reason>` at the top of the review file. The fallback is not a retry: run it without asking, and still write its review file.

## Frontier advisory (optional)

An extra architecture review by a higher-capability model, in a separate process. It is never required, never replaces a required review (even from the other family) and never blocks a gate when declined. Architecture stays part of every ordinary review.

Recommend one only for: significant architecture changes; complex cross-repo or cross-subsystem interaction; critical correctness, reliability or security invariants; a second failed stabilization attempt at the same problem; reviewer and author disagreeing on a significant architecture finding; decisions with expensive long-term consequences. Not for routine work.

**Hard rule: no invocation without authorization that covers this model, this purpose and this scope.** Approving a phase, a plan or a required review does not authorize an advisory. Before recommending or running one, read `frontier-advisory.md` in this skill's directory: it covers authorization scopes, the prompt and the report.

## Exit gates (close only when all hold)

- [ ] Tests and vet/lint pass; observed, not assumed.
- [ ] Every plan step / brief item done or explicitly deferred to an issue.
- [ ] Required cross-model review exists, with triage; no untriaged P1/P2.
- [ ] Accepted P1s fixed; other accepted findings fixed or tracked.
- [ ] `decisions.md` has any design deviations; design/plan docs match the code.
- [ ] `-complete.md` written; `roadmap.md` and `phase-status.md` updated; issues closed with a comment naming root cause + commit.

A required step skipped earlier (e.g. no design review) stays an open gate of the enclosing phase; running it late satisfies the gate — mark the review file `retroactive`. A cross-model review is one read-only command taking minutes, not a "big review": offer it before treating the user as having declined it (no way to ask → run it).

Only the user can waive a gate, explicitly. Record it in the `-complete.md` under Waivers with the user's words. Never mark complete to unblock a deadline.

## Releases

Every tag goes through this gate: a phase-close release, a patch, a UI round. The owner approves each tag.

1. **Name the release.** Tag, candidate SHA, and the previous tag of that release stream (for a first release, the phase `Base:`).
2. **Review the whole release diff** (previous tag..candidate) cross-model. Reuse reviews that already cover the whole range on these commits; review any part they miss. Triage; fix release blockers.
3. **Pre-release check on the candidate.** Ask what would make us release again within a day, then:
   - run one consumer path from the published docs (install, `go get`, the README example);
   - check changed API and schema names, defaults and settings against the docs and the consumers' plans;
   - UI changes: walk the changed flows at the widths that matter;
   - settle every open owner question about the shipped behaviour;
   - batch small non-urgent fixes (UI polish) into one release instead of one tag each.
4. **Freeze.** Any change to the candidate reopens steps 2–3 for that change. A commit that only adds the release record (changelog date, version line) may reuse them after you check its diff.
5. **Ask for approval** with the reviewed SHA, the pre-release result, and every CI workflow passed on the exact SHA to tag. Compare against the repo's list of workflows, so a missing run blocks too.
6. **After tagging**, wait for tag-triggered checks before announcing the release or notifying consumers.

Record the release in `phase-status.md` Notes: tag, SHA, review file, approval.

## Common mistakes

| Mistake | Fix |
|---|---|
| Review findings only in chat | Review file + triage section, always |
| Same model reviews its own work | Cross-model, or record `Cross-model: NO` |
| Brief prescribes code; test asserts internals | Behaviour table + boundary test |
| `-complete.md` written for some sub-phases only | Every sub-phase close writes one |
| Docs scattered (`docs/plans/`, `docs/`, `docs/superpowers/`) | Layout above, nothing else |
| No base SHA → review diff guessed | Record `Base:` at every phase/sub-phase start |
| Project state copied into agent memory | Repo only |
| Correct-but-unsuitable design passes because it matches its own design | Architecture dimension challenges the design |
| Architecture change slipped into a stabilization sub-phase | `decisions.md` + approval → `planned` sub-phase |
| Advisory counted as the required review | Required review runs separately, always |
| Parent switches its own model to review | Separate process via `run-reviewer.sh` |
| Tag scheduled before the phase review, or a patch tagged on an unreviewed commit | Release gate: review previous tag..candidate first |
| Fix lands after the review, tag goes on the new commit | Freeze: the change reopens review and pre-release check |
| One patch release per small UI fix | Batch them into one release |
