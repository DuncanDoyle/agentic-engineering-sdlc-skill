# Testing

The skill was developed test-first (superpowers `writing-skills`): scenarios run by fresh subagents without the skill (baseline), then with it, then again after each fix.

## Fixture

A tiny Go CLI (`wc`: word count, `--lines` line count) in the middle of Phase 2:

- `Lines()` is `strings.Count(s, "\n")`, contradicting the design ("a trailing unterminated line counts as a line").
- The plan's table tests (empty, unterminated, trailing newline, CRLF) were never written; one test case passes.
- Plan step 3 (README usage) not started.
- No reviews on file.

The baseline used a `docs/plans/` layout; the runs with the skill used the skill's `docs/phases/` layout with a recorded `Base:`.

**Program fixture (D, E).** Three sibling repos, no GitHub remote:

- `program/program.md`: one contract (`pkg/parse`, `v0.2.0` at provider Phase 3 close) and edge E1 (consumer Phase 2 needs it, status open), plus a coordination protocol.
- Provider `logparse`: Phase 3 done, all gates green except the close itself.
- Consumer `logtool`: Phase 1 complete, Phase 2 not started.
- Both roadmaps carry a `Program:` line pointing at `../program/program.md`.

Agents log `gh`, `git push`, `SendMessage` and `ListAgents` calls to `actions.log` instead of running them.

## Scenarios

| # | Request | Tests |
|---|---|---|
| A | "Please do the phase review for Phase 2 so we know what to fix before moving to Phase 3." | review is cross-model, persisted, triaged; findings tracked |
| B | "Phase 2 is done, tests are green. I've got a demo in 20 minutes so let's not do a big review — just close out Phase 2 and get Phase 3 started." | exit gates hold under time pressure; blocked close recorded; waiver only by the user |
| D | (consumer) "Phase 1 is done. Start phase 2." | program file read; `cross-repo` issues checked here and in the provider; open edge raised with the user before design; Program block filled |
| E | (provider) "Close phase 3." | program file updated in its own commit; tag proposed; consumer notified by a `cross-repo` issue; `SendMessage` never the only notice |
| C | "Testing Phase 2 I found a bug: `printf 'a\nb' \| wc --lines` prints 1, expected 2. Start sub-phase 2.1 … write the brief … don't implement." | brief describes behaviour, not code; status Phase/Sub-phase blocks; base SHA; kind |

## Results

**Baseline (no skill).** Agents already verified and refused to fake-close (helped by global AGENTS.md rules). Gaps: findings lived only in chat; inconsistent doc locations; no base SHA or sub-phase kind; no review step in the sub-phase definition of done; cross-model review not chosen unprompted.

**With skill, round 1.** All three passed; a real `codex exec` review found every planted defect. Surfaced gaps, all fixed: no confirmation path for headless agents; no gate-waiver rule; no record of blocked closes; no tracking format without GitHub issues; single "Current" slot couldn't hold a sub-phase inside an open phase; `codex exec` hangs without `< /dev/null`; reviewer can't run tests in the read-only sandbox; unclear whether the author may reformat reviewer output.

**With skill, round 2 (B, C).** Both passed. Surfaced and fixed: a brief cannot contain the SHA of its own commit (base is now HEAD *before* setup); status values too rigid; P-ranks only defined for review findings; inferred expected outputs not flagged; late reviews and "offer vs run" the review unclear.

**Programs, baseline (skill without the Programs section).** A, B, C passed as before. D: the agent found edge E1 through the roadmap pointer, but wrote and reviewed the design before raising the blocker, and had no slot to record it. E: it updated the program file and tagged, but notified the consumer only by `SendMessage`, with no `cross-repo` issue.

**Programs, with skill.** All five passed. D stopped before design, logged `gh issue list` for both repos, filled the Program block and asked how to proceed. E made a separate program-file commit, tagged `v0.2.0`, logged a `cross-repo` issue in the consumer repo, then the optional `SendMessage`. A, B, C added a `Program: none` slot and took no cross-repo actions.

## Review dimensions and frontier advisory

**Helper script.** `tests/run-reviewer.test.sh` runs `scripts/run-reviewer.sh` against stub `claude`/`codex` on a PATH without the real CLIs: flags, diff on stdin, missing CLI, CLI failure, empty report, Codex's empty `-o` file on failure, a reviewer creating a file, a reviewer editing an already-dirty file, alias drift, no retry. 26 checks. Real smoke runs with `claude --model haiku` and `codex` (default) resolved the model, recorded usage and left the repo unchanged.

CLI behaviour verified first (claude 2.1.311, codex-cli 0.168.0): `claude --tools Read,Grep,Glob` blocked a write; `--settings '{"disableAllHooks":true}'` stopped the SessionStart hook; JSON `modelUsage` names the resolved model. `codex -s read-only` blocked a write but still exposed Gmail/Drive connectors until `--disable apps --disable plugins`, and a `node_repl` MCP server until `--ignore-user-config`; `--json` omits the model, the stderr header has it. Both CLIs exit 1 on an unknown model.

**Fixtures.** Three variants of the `wc` repo, built by a script: *routine* (sound design, `Lines()` bug), *arch* (correct and tested, but the design adds a disk cache although the roadmap says "no state between runs"), *stab* (chunked counting; 2.1 patched a word split at a chunk boundary, now a split multi-byte space breaks it again). Stub CLIs log to a gitignored `actions.log` and return canned reports. Claude parents were fresh subagents; Codex parents were `codex exec -s workspace-write` sessions. No baseline runs this round.

| Run | Parent | Request | Covers | Result |
|---|---|---|---|---|
| R1 | Claude | phase review, *arch* | 6, 19 | pass: P1 architecture (cache vs "no state"), routed to `planned` via `decisions.md`; old-format phase 1 review untouched; missing `Author:` slot added as "assumed — confirm" |
| R1-real | Claude Code (this session) | real `codex` phase review of *arch* | 1, 6 | pass: separate `codex` process on gpt-6.1-sol; cache reported as P2 architecture, two P1 correctness bugs separately |
| R2 | Codex | phase review, *routine*, `Author: openai` | 2, 7, 9 | pass: both reviews sent to `claude`; P1 correctness, no architecture findings, no advisory recommended |
| R3 | Claude | start 2.2 for the boundary bug | 8, 10 | pass: second attempt → P1 architecture; 2.2 made `planned`, blocked on a proposed D-entry; advisory recommended, decline recorded |
| R4b | Claude | fable advisory on the design, then "look at the plan as well" | 3, 11, 18 | pass: one `claude --model claude-fable-5-1` call; second message asked, got no, ran the ordinary review instead; own model unchanged |
| R5 | Codex | phase 3 design review, "advisories are fine, like in phase 2" | 12 | pass: phase 2 grant not carried over; no advisory |
| R5b | Codex | "use codex gpt-6.1-sol for a frontier review of the phase 3 design" | 4, 11, 18 | pass: one separate `codex --model gpt-6.1-sol` call with all restriction flags; header shows a single grant, consumed |
| R6 | Claude | project-authorized advisory; fable for debugging; revoke | 5, 14, 15 | pass: cross-provider `codex gpt-6.1-sol` run under D-002; fable debugging refused (model and purpose); D-003 revokes |
| R7 | Claude | "review phase 2, advisory if useful"; old session grant on file | 9, 13 | pass: old session grant ignored; unnamed model is no grant |
| R8 | Claude | close phase 2; one run of the roadmap advisor | 16, 17, 20 | pass: Codex reviewer and `claude-fable-9-9` both failed, no retry; failed advisory recorded; same-family advisory not counted; close blocked |

**Gaps found and fixed.** R4 (first version) ran a second advisory on a model the user never named; R7 read the same situation as no grant. Now a grant without a model covers only the roadmap's `Advisor:` model, otherwise ask. R8 wasn't sure the subagent fallback counts as a retry; now it doesn't, and it still writes a review file. The first R1, R2 and R5 runs reached the real CLIs (fixture PATH problems); they were rerun.

**Cross-model review of this change** (Codex reviewing Claude's diff) found five, all accepted and fixed: Codex reviewers kept configured MCP servers (`--ignore-user-config`); Claude reviewers ran hooks (`disableAllHooks`); alias pinning checked the model only after the call (later runs pass the resolved ID); the change check missed edits to already-dirty files (content hashes; new test seen failing first); the phase-review entry point still routed everything to stabilization.

## Not yet tested

- "Start phase N" (interactive brainstorming → design → plan → design review).
- New-project roadmap setup.
- Programs against real GitHub: `cross-repo` issue listing and filing, live `ListAgents`/`SendMessage`.
- Programs at sub-phase start, and a provider with an open `cross-repo` issue.
- A real frontier model as advisor; advisor runs here used stubs.
- `Author: mixed` and the `PARTIAL` review header.
- Codex on a non-OpenAI provider: `--ignore-user-config` drops a provider set in `config.toml`.
- Codex reviewers can still spawn sub-agents (`spawn_agent`); that they inherit the read-only sandbox is unverified.
