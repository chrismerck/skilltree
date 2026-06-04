---
title: Skill Tree Interviewer
subtitle: A self-contained macOS voice app that maps an interviewee's competencies and growth interests onto the skill tree
date: June 4, 2026
abstract: |
  A redistributable, native macOS app that conducts a voice interview using OpenAI's
  gpt-realtime-2 speech-to-speech model. The interviewer agent asks short questions and
  listens to short answers (the interviewee may also free-talk about their work), building a
  rough map of where the person is competent, where they are known not to be competent, and —
  most importantly — where they want to grow. The app shows a live transcript and a live,
  color-coded skill map that fills in as the model calls tools. The bundled skill tree (13
  domains → 149 subdomains → ~1821 leaf skills) is read-only and lazily exposed to the model:
  the full domain→subdomain map sits in the system prompt, and per-subdomain leaf detail is
  fetched on demand via a tool call. The output is a single shareable JSON artifact of
  assessments and tiered interests. The app is fully self-contained: it stores the user's own
  OpenAI key in the Keychain and makes exactly one outbound network connection, to
  api.openai.com. No other files or web services are touched. Downstream needs-matching across
  people is explicitly out of scope.
---

# Skill Tree Interviewer — Design Specification

## 1. Purpose & scope

The Skill Tree Interviewer is a native macOS application that conducts a voice-driven
professional-development interview and produces a structured artifact describing the
interviewee's skills against the project's skill tree.

The interview has two goals, in priority order:

1. **Map interests** — discover what genuinely excites the interviewee and where they want to
   grow, captured as a first and second tier of growth directions. This is the emphasis.
2. **Rough competency map** — establish, at a coarse grain, where the person is competent,
   where they are known *not* to be competent, and (implicitly) the large remainder that is
   simply unknown. Competency from a degree is recorded as *presumed*, weaker than demonstrated.

The artifact is a single JSON file the interviewee can share. A separate, out-of-scope process
will later intersect many such artifacts with organizational needs to build staffing/growth
plans. This app does **not** do that analysis, store data server-side, manage accounts, or
persist anything to disk on its own.

### 1.1 Hard constraints

- **Native, redistributable `.app`.** Fully self-contained. v1 uses Xcode's **automatic local
  (ad-hoc) signing** — enough for the sandbox, microphone, and Keychain to work — but is **not
  Developer-ID-signed or notarized**, so other users right-click → Open on first launch to bypass
  the Gatekeeper warning.[^signing]
- **User-supplied key.** The interviewee/operator pastes their own OpenAI API key into the app.
- **No other files or web services.** The only outbound connection is to `api.openai.com`. The
  only disk write is a user-initiated export through a save panel. The skill tree is bundled
  read-only inside the app.

[^signing]: For wide distribution the app should later be signed with a Developer ID
certificate and notarized so it launches without warnings. That is a packaging follow-up
requiring an Apple Developer account and changes no application code. v1 relies on ad-hoc
signing only.

## 2. The realtime model

Per current OpenAI documentation the app targets **`gpt-realtime-2`**, the GA speech-to-speech
model that adds reasoning to voice workflows.

- **Transport: WebSocket.** `wss://api.openai.com/v1/realtime?model=gpt-realtime-2`. A native
  app authenticates directly with `Authorization: Bearer <key>` and is not subject to the
  browser CORS/ephemeral-token requirements that make WebRTC the recommended browser path. We
  therefore skip ephemeral tokens entirely.[^safetyid]
- **Audio: PCM16, 24 kHz, mono**, both directions. Microphone audio is base64-encoded and sent
  as `input_audio_buffer.append`; model audio arrives as `response.audio.delta` events and is
  played back.
- **Turn-taking:** `turn_detection: { type: "server_vad" }` — the model handles end-of-turn and
  barge-in. The client stops playback when the user starts speaking.
- **Transcription:** `input_audio_transcription` is enabled so the user's speech appears in the
  live transcript alongside the model's text.
- **Reasoning:** `reasoning.effort: low`, per OpenAI's recommended starting point for this model.

[^safetyid]: The optional `OpenAI-Safety-Identifier` header may be set to a stable hashed
per-install identifier. It is not required for function and is a nice-to-have.

## 3. The bundled skill tree

The whole tree is bundled into the app as a single read-only resource and loaded into memory at
launch.

- **Source of truth** remains the repo's multi-file JSON (`<domain>/index.json`,
  `<domain>/<subdomain>.json`). A build script (§8) reuses `lib/load.js` to assemble the tree
  into one combined `skilltree.json` placed in the app's `Resources`. The combined file is on the
  order of the existing `explorer.html` payload (~1.4 MB) and trivially fits in memory.
- **Three levels:** domain (`cs`) → subdomain (`cs.algorithms`) → leaf skill
  (`cs.algorithms.dynamic-programming`). Slugs are dotted; depth is implied by the dot count.
- **Valid-slug set.** At load the app builds a `Set<String>` containing every domain, subdomain,
  and leaf id. All tool calls validate slugs against this set.

### 3.1 What goes in the prompt vs. what is fetched

- **In the system prompt (always):** the full **domain → subdomain map** — for each of the 13
  domains, its `name` and the list of its subdomains as `slug — name` (one short description per
  domain). This is ~150 lines / a few thousand tokens and gives the model the whole shape of the
  tree up front.
- **Fetched on demand:** the leaf skills of a subdomain, returned by the `get_subdomain` tool.
  Leaves are never all loaded into context at once; the model pulls detail only for subdomains it
  decides to explore.

## 4. Tools

Four function tools are declared in `session.update`. Every `slug` argument is validated against
the bundled valid-slug set; an invalid slug returns a structured error result (not an exception)
that the model can recover from by choosing a valid slug.

| Tool | Arguments | Effect |
|------|-----------|--------|
| `get_subdomain` | `slug` (a subdomain) | Returns that subdomain's leaves: `[{ id, name, level, description }]`. Read-only; lazily feeds context. |
| `set_competency` | `slug`, `level`, `evidence` | Records/updates a competency assessment for any node (subdomain or leaf). |
| `set_interest` | `slug`, `tier`, `note` | Records a growth interest for any node. |
| `set_background` | `name`, `summary`, `degrees[]` | Records interviewee identity/background once, near the start. |

- **Competency levels:** `competent`, `not_competent`, `presumed`, `unknown`. `unknown` is the
  implicit default for every untouched node; the model sets it explicitly only to retract a prior
  assessment. `presumed` is for degree-implied competence and carries `source: "degree"`.
- **Interest tiers:** `1` (primary / most excited) and `2` (secondary).
- **Granularity:** competency and interest may be set at **either** subdomain **or** leaf level.
  Coarse strokes at the subdomain level are expected for a rough map; the model drills to leaves
  only where the interview goes deep (typically the interest areas).
- **Source field:** assessments carry `source: "interview"` or `source: "degree"`. The model is
  instructed to call `set_background` first, then mark degree-implied nodes as `presumed`.

Tool-call protocol over the WebSocket: on a `response.function_call_arguments.done` (function
call) event the client executes the tool, replies with `conversation.item.create`
(`function_call_output`, carrying a small JSON result), then sends `response.create` to let the
model continue.

## 5. System prompt

Built at runtime from a static template plus the injected domain→subdomain map (§3.1). It follows
OpenAI's realtime skeleton, trimmed (KISS — start minimal, add rules only when testing reveals
failures). Bullets over paragraphs; no conflicting instructions.

Sections:

- **Role & Objective** — "You are a warm, focused technical interviewer. Your job is to map this
  person's competencies and, above all, where they want to grow, onto a fixed skill tree, by
  asking short questions and listening."
- **Personality & Tone** — warm, brisk, curious; **2–3 sentences per turn**; ask one thing at a
  time; let the interviewee free-talk and follow the energy.
- **Context** — the injected domain→subdomain map; a note that most nodes will remain unknown and
  that's fine.
- **Tools** — when to call each: `set_background` first; `get_subdomain` before assessing leaves
  in an area; `set_competency` as competence is demonstrated or denied; `set_interest` for
  excitement, with tier reflecting strength. Prefer subdomain-level strokes; drill to leaves in
  interest areas.
- **Conversation Flow** — background → broad sweep across domains to locate competence → drill
  into what excites them → confirm tier-1/tier-2 interests → brief wrap-up. Use "unintelligible"
  phrasing when audio is unclear and ask the person to repeat.

No Safety & Escalation section (this is not a support/handoff bot).

## 6. Components

All Swift, first-party frameworks only.

- **`RealtimeClient`** — owns the `URLSessionWebSocketTask`. Connect with auth header; send
  `session.update` (instructions, voice, audio formats, VAD, transcription, tools,
  `reasoning.effort`); encode/decode realtime events; surface a typed event stream to the model
  layer. Depends on: the URL, the key, the built session config.
- **`AudioEngine`** — AVAudioEngine graph. Captures mic, converts to 24 kHz PCM16 mono, emits
  base64 frames; buffers and plays back `response.audio.delta`; exposes input level for the UI;
  stops playback on barge-in. Depends on: AVFoundation, microphone permission.
- **`SkillTree`** — loads bundled `skilltree.json`; exposes `validSlugs: Set<String>`,
  `subdomainLeaves(slug)`, and `promptMap() -> String`. Pure, synchronous, read-only. Depends on:
  the bundled resource.
- **`InterviewModel`** (`@MainActor`, `ObservableObject`) — the brain: holds `transcript`,
  `artifact`, and connection state; wires `RealtimeClient` ⇄ `AudioEngine`; dispatches tool calls
  to `SkillTree` + artifact mutations; publishes everything for SwiftUI. Depends on: the three
  above.
- **`KeychainStore`** — get/set/delete the API key in the macOS Keychain. Depends on: Security
  framework.
- **`Artifact`** — the Codable model of the output JSON (§7) plus `toJSON()` and a `merge` for
  idempotent slug updates (a repeated `set_*` on the same slug overwrites, not duplicates).

Each component is independently testable: `SkillTree` and `Artifact` are pure and unit-tested;
`RealtimeClient` event coding is tested against captured event fixtures; `AudioEngine` is
exercised manually.

## 7. The artifact

One JSON object. Repeated tool calls on the same slug update in place (idempotent by slug within
each of `assessments` and `interests`).

```json
{
  "version": 1,
  "interviewee": { "name": "", "summary": "", "degrees": [] },
  "createdAt": "2026-06-04T19:00:00Z",
  "assessments": [
    { "slug": "cs.algorithms", "level": "competent", "evidence": "explained amortized analysis unprompted", "source": "interview" },
    { "slug": "phys", "level": "presumed", "evidence": "BS Physics", "source": "degree" }
  ],
  "interests": [
    { "slug": "ai.deep-learning", "tier": 1, "note": "wants to work on training infra" },
    { "slug": "sys.distributed-systems", "tier": 2, "note": "" }
  ]
}
```

**Export:** a **Copy JSON** button (clipboard) and an optional **Save…** via `NSSavePanel` — the
sole disk write, and only to a destination the user explicitly chooses. The artifact lives in
memory during the session; there is no silent autosave. (Closing the app without exporting loses
the artifact — acceptable for v1.)

## 8. Build & packaging

- **Layout:** a new Xcode SwiftUI project under `app/` in this repo. The Swift sources and the
  Xcode project live there; the skill-tree source of truth stays at the repo root.
- **Resource bundling:** a small Node script (`bin/build-app-tree.js`, reusing `lib/load.js`)
  assembles the tree into `app/<Target>/Resources/skilltree.json`. Run before building the app;
  wired as an npm script (`npm run build-app-tree`) and, optionally, an Xcode pre-build run-script
  phase.
- **Entitlements (sandboxed):** microphone (`com.apple.security.device.audio-input`), outgoing
  network (`com.apple.security.network.client`), user-selected file read/write
  (`com.apple.security.files.user-selected.read-write`). `Info.plist` carries
  `NSMicrophoneUsageDescription`.
- **Signing:** v1 uses Xcode's automatic local (ad-hoc) signing only — no Developer ID, no
  notarization; document the right-click→Open first-launch step in the README. Developer ID
  signing + notarization is a later packaging step (§1.1 footnote).

## 9. Error handling

- **Missing/invalid key** → connection fails fast; UI shows a clear message and opens Settings.
- **WebSocket drop** → surface disconnected state; offer reconnect; the in-memory artifact is
  preserved across reconnects within the same app run.
- **Invalid slug in a tool call** → tool returns `{ "ok": false, "error": "unknown slug: …" }`;
  the model picks a valid slug. Never crashes.
- **Microphone permission denied** → explain and link to System Settings; the app cannot function
  without it.
- **Malformed tool arguments** (bad enum, missing field) → tool returns a structured error
  describing the expected shape.

## 10. Testing

- **Unit (Swift, first-party `XCTest`):** `SkillTree` slug set + lazy lookup + prompt-map
  generation; `Artifact` encode/decode + idempotent merge + invalid-enum rejection;
  `RealtimeClient` event encode/decode against fixture JSON for each handled event type.
- **Node:** `bin/build-app-tree.js` produces a `skilltree.json` whose slug set matches the
  existing validator's view of the tree (guards against drift between source and bundle).
- **Manual:** end-to-end voice run — connect, speak, watch transcript + live map update on tool
  calls, export, and reopen the JSON.

## 11. Out of scope (v1)

Accounts, server-side storage, multi-session history or persistence, the downstream
needs-matching/staffing analysis across people, code signing/notarization, and any non-OpenAI
network or non-user-initiated file access.
