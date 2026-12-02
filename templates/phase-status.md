# Phase status

## Phase
Phase: <N> — <name>
Base: <HEAD before any phase work>
Author: <model family that writes this phase's code, e.g. "anthropic (claude-opus-5-5)" | "openai (gpt-6.1-sol)" | mixed>
Advisory: <none | phase-scoped frontier advisory grant: "<cli> <model-id>, architectural review — <user's words> (<YYYY-MM-DD>)">
Docs: docs/phases/phase-<N>/
Status: <one line, e.g. "implementing; 2.1 open for a user-found bug">

### Queue
<Plan steps and tracked items, in order. See the skill's Tracking section for the line format.>
- [ ] Q1 <item> ← CURRENT

### Exit gates
- [ ] tests/vet pass (observed)
- [ ] all queue items done or deferred
- [ ] design+plan cross-model review + triage: <path>
- [ ] phase cross-model review + triage: <path>
- [ ] decisions.md / design / plan in sync with code
- [ ] phase-<N>-complete.md written, roadmap updated, tracked items closed

## Sub-phase
<"none" when no sub-phase is active.>
Sub-phase: <N>.<M> — <name>
Kind: planned | stabilization
Base: <SHA>
Author: <model family, if different from the Phase block>
Brief: docs/phases/phase-<N>/phase-<N>.<M>-brief.md

### Allowed work
<planned: features within the approved design | stabilization: bug fixes, missing designed behaviour, tests, docs>

### Not allowed
<planned: design changes without decisions.md + user approval | stabilization: new features, architecture changes, new dependencies>

### Queue
- [ ] <item> ← CURRENT

## Program
<"none" when roadmap.md has no program. Edge IDs come from the program file.>
Waiting on: <edge ID, status, provider version — e.g. "E1 open — provider v0.2.0 not tagged">
Consumers: <edge IDs this phase delivers; at close: program file updated, tag through the release gate, cross-repo issue per consumer after the tag's checks pass>

## Carry-over (deferred to later phases)
- <item> — <reason>

## Notes
<Anything the next session needs that isn't in the brief or plan. Blocked close attempts: "YYYY-MM-DD Close blocked: <gates>".>
