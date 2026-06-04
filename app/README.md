# Skill Tree Interviewer (macOS)

A self-contained macOS voice app that interviews someone with OpenAI's `gpt-realtime-2`
model and produces a JSON artifact mapping their competencies and growth interests onto
the skill tree. Design: `../docs/plans/2026-06-04-interviewer-app-design.md`.

The app makes exactly one network connection — to `api.openai.com` — and writes to disk
only when you choose a file via Save…. Your API key is stored in the macOS Keychain.

## Build

Prerequisites: Xcode + command-line tools, `brew install xcodegen`, Node ≥20.

```bash
npm run build-app-tree          # from repo root: regenerate the bundled skilltree.json
cd app && xcodegen generate     # generate Interviewer.xcodeproj from project.yml
xcodebuild build -project Interviewer.xcodeproj -scheme Interviewer \
  -configuration Debug -destination 'platform=macOS' -derivedDataPath build
open build/Build/Products/Debug/Interviewer.app
```

## Test

```bash
cd app && xcodebuild test -project Interviewer.xcodeproj -scheme Interviewer \
  -destination 'platform=macOS'
```

## Use

1. Open Settings (gear icon), paste your OpenAI API key, pick a voice, Save.
2. Click Start and grant microphone access.
3. Talk. Watch the transcript and skill map fill in.
4. Copy JSON or Save… to export the artifact.

## Distribution

This build is ad-hoc signed only (not Developer-ID signed or notarized). On another Mac,
the first launch needs right-click → Open to bypass Gatekeeper. Developer-ID signing +
notarization is a later packaging step.

## Known limitations & follow-ups

- **Barge-in is server-VAD only.** Turn-taking is driven by the server's voice-activity
  detection (`turn_detection: server_vad` in `OutgoingEvent.sessionUpdate`). The app does not
  proactively drain the local playback queue when you start speaking, so the interviewer may
  finish the audio it has already buffered before going quiet. For hard barge-in (immediate
  cut-off), wire `AudioEngine.interruptPlayback()` into `InterviewModel`: add a
  `.userSpeechStarted` case to `ServerEvent.parse` for the realtime
  `input_audio_buffer.speech_started` event and call `audio.interruptPlayback()` from
  `InterviewModel.handle(_:)`.
- **The realtime `session.update` payload may need live confirmation.** The exact field
  nesting in `OutgoingEvent.sessionUpdate` (flat `input_audio_format`/`output_audio_format`
  vs nested `session.audio.*`) and the transcription model name (`gpt-4o-mini-transcribe`)
  can drift with the OpenAI realtime API. If the server returns an `error` event right after
  connecting, it appears in the status bar — adjust `OutgoingEvent.sessionUpdate` (and
  uncomment the `OpenAI-Beta` header in `RealtimeClient` if required) per the current docs.
