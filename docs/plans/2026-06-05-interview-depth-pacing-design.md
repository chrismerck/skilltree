---
title: Interview Depth & Pacing
subtitle: Turning the one-shot skimmer into an extensive, time-paced interviewer
date: June 5, 2026
abstract: |
  The Skill Tree Interviewer currently runs a shallow, quick-skim conversation: the
  system prompt caps turns at 2–3 sentences, walks a greet → sweep → drill → wrap-up
  flow, and is told "do not try to cover everything." This design replaces that with an
  extensive, probing interview driven by two cooperating mechanisms: (1) a static
  coverage checklist baked into the system prompt, and (2) a dynamic pacing loop in the
  app that periodically injects a "[TIME UPDATE]" reminder into the live realtime session
  reporting elapsed/remaining time and real coverage progress derived from the artifact.
  Interview length is configurable (default 10 minutes). No rigid phase state machine —
  the checklist plus reminders give the model the same "todo list + reminders" scaffolding
  an agent runs on.
---

## Problem

The interview is too shallow. `SystemPrompt.build` instructs: *"Keep each turn to 2–3
sentences,"* *"do not try to cover everything,"* and a four-step flow that ends at
*"Briefly summarize … and thank them."* The model greets, asks "what's your background?",
takes one answer, and moves on — it never digs. There is also no sense of time, so it has
no reason to keep going rather than wrap up early.

## Goals

- An interviewer that **stays on a topic across many turns**, asks layered follow-ups, and
  demands concrete specifics before recording an assessment.
- A **configurable interview length** (default 10 min) with the model **aware of elapsed and
  remaining time** so it paces depth and only wraps up near the end.
- Reminders that reflect **actual progress** (which tools have fired), not just a clock.
- Keep it simple: a checklist + reminders, **not** a hard-gated phase machine.

## Non-goals

- No change to the artifact schema, tools, or skill tree.
- No rigid per-phase state machine or app-enforced gating of the model's behavior.
- Barge-in behavior is unchanged (still server-VAD; the existing known limitation stands).

## Design

### 1. Configurable duration

`SettingsView` gains a duration picker — **5 / 10 / 20 / 30 minutes**, default **10**.
`InterviewModel` exposes `durationMinutes: Int`, persisted in `UserDefaults` (the voice
selection, currently in-memory only, is persisted the same way while we're here). The
chosen duration is read at `start()` and frozen for that session.

### 2. Coverage checklist (static, in the system prompt)

`SystemPrompt.build` is rewritten so the model carries an explicit objectives list it works
through over the whole interview, e.g.:

- Capture name + background in depth (role, years, the arc of their work).
- Education / degrees → mark degree-implied areas `presumed`.
- For every area they touch, get **concrete evidence** (a specific project, decision, or
  tradeoff they personally made) *before* recording a competency.
- Drill to **leaf-level** skills in their strongest areas, not just subdomains.
- Surface and confirm a **tier-1** growth interest; then a **tier-2**.
- End with a spoken recap of what was captured.

Tone/turn guidance is rewritten for depth: stay on a topic, ask "tell me about a specific
time…", never accept a one-line answer as sufficient, follow their energy. The prompt also
tells the model it will periodically receive `[TIME UPDATE]` messages and must use them to
decide how hard to keep digging vs. when to wrap up.

### 3. Pacing loop (dynamic)

When the session goes `.live`, `InterviewModel` starts a pacing task (a `Task` with
`Task.sleep`, cadence **90 s**, cancelled on `stop()`/disconnect). Each tick:

1. Computes `elapsed` and `remaining` against the frozen duration.
2. Builds a reminder string via a **pure, unit-tested** function
   `PacingReminder.build(elapsed:total:artifact:)` containing:
   - `⏱ 4:30 elapsed / 10:00 — 5:30 left`
   - coverage derived from the artifact: background ✓/✗, # competencies recorded,
     whether any **leaf-level** slug (≥ 2 dots) has been assessed, tier-1 ✓/✗, tier-2 ✓/✗
   - a directive: normally *"keep digging — you still need X"*; when `remaining ≤ 90 s`
     (or elapsed ≥ total), *"WRAP UP NOW: give your recap and thank them."*
3. Injects the reminder into the live session as a conversation item **without** sending
   `response.create`, so it shapes the model's next turn but never interrupts the user.

After the wrap-up reminder fires (elapsed ≥ total), the pacing task ends.

### 4. Injection mechanism

A new builder `OutgoingEvent.contextMessage(_:)` emits a `conversation.item.create` with a
message item carrying the reminder text. The exact `role` (`system` vs a tagged
developer/`user` message) and the no-interrupt behavior (no `response.create`) will be
**confirmed against the live API** during implementation — we have a working
unified-log test loop from the debugging session, so this is a quick empirical check, not a
guess.

## Components & boundaries

| Unit | Responsibility | Tested by |
| --- | --- | --- |
| `PacingReminder.build(elapsed:total:artifact:)` | Pure: time formatting + artifact-derived coverage + directive selection | **XCTest unit tests** |
| `SystemPrompt.build` | Static prompt incl. checklist + `[TIME UPDATE]` contract | existing section test, extended |
| `OutgoingEvent.contextMessage(_:)` | Build the injection JSON | XCTest (shape assertion) |
| `InterviewModel` pacing task | Start/stop timer, call builder, inject | live verification |
| `SettingsView` / `InterviewModel.durationMinutes` | Configurable, persisted duration | live verification |

## Testing

- **Unit (XCTest):** `PacingReminder.build` across cases — early vs late, empty vs partial
  vs full artifact, the wrap-up threshold boundary, leaf-depth detection (slug dot-count).
  `OutgoingEvent.contextMessage` shape. Extend `SystemPromptTests` to assert the checklist
  and `[TIME UPDATE]` wording are present.
- **Live (manual):** start a short (5 min) interview, confirm reminders arrive on cadence,
  the model digs deeper and does not wrap up early, and it gives a recap near the end.

## Risks

- **Injection role/format** may need a tweak against the live API (mitigated by the test loop).
- **Reminder cadence** (90 s) may feel too frequent/sparse — it's a single constant, trivially
  tunable after a live run.
- Over-injecting could make the model robotic; the prompt frames reminders as private pacing
  notes, not user messages.
