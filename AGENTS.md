# Undertone

Mac dictation: hold a key, talk, and an audio-native model's text is pasted at the cursor.
Gemini runs through `agy acp`, Astra through `codex app-server`.

## Where things go

```text
crates/core       decides: dictation state machine, prompt, vocabulary. No I/O.
crates/providers  talks to agy and codex
crates/storage    settings and history files
crates/bridge     the only API Swift sees; carries out core's effects
crates/cli        compare models on recordings: cargo run -p undertone-cli
crates/stand-in   plays agy and codex for the test copy
crates/repo-lint  the rules below
mac/Sources       one folder per feature, wired together only in App
  Desktop         hotkeys, microphone, paste, sounds, permissions, log
  Clock           the only place that waits
  Updates         Sparkle, the in-app updater
  Design          shared views; Library: engine state for views; Preferences: Mac-only settings
```

New behaviour in the dictation flow starts as an event or effect in
`crates/core/src/dictation/protocol.rs` with a test in `crates/core/tests/dictation.rs`.

## Commands

- `./check` runs every check. On a Mac it includes Swift. `UPDATE_EXPECT=1 cargo test` rewrites
  printed expectations; read the diff.
- `mac/package` builds and signs `mac/dist/Undertone.app`.
- `mac/open-check` opens the packaged app with data saved by each version in `mac/SavedData`. When a
  release changes what is saved, add a folder for the version before it; never edit an old one.
- Merging never releases. When the user asks for a release, run
  `gh workflow run release.yml -f version=2.0.1`, or push that tag on a main commit. Add
  `-f rehearse=true` to try everything except publishing. It refuses an older version, and a
  different certificate or update key, because Macs would lose their permissions or later updates.
- Try a change in the test copy, `mac/test-copy`. It has its own data, page and clipboard, and stand-ins
  for the microphone and models. `mac/dictation-check` runs whole dictations in it, also in CI.
- Finish with a short check in the real app: the `verify-undertone` skill.

## Rules

| Rule | Enforced by |
|---|---|
| No comments, unless they link someone else's bug | repo-lint `no-comments` |
| No silenced lints | repo-lint `no-suppressions` |
| No timers or sleeps outside `Clock` and `clock.rs` | repo-lint `no-timers` |
| Core has no I/O and crates depend inward | repo-lint `pure-core`, `dependency-direction` |
| Features do not import each other | `feature()` in `mac/Package.swift` |
| No `unwrap`, `panic`, `!` or `try!` | clippy, swift-format |
| The app contains everything it needs | `mac/package` |
| No personal details; this repo is public | repo-lint `no-personal-details` catches your username |

When the user corrects something, fix it and make it impossible to repeat: structure first, then
types, then a lint whose message names the fix, then a test. Show the check failing on the old
mistake. Add a row here only if a rule needs explaining.

## Judgement calls

- Never lose speech. Audio is saved as it is recorded, recovered after a crash, and kept 7 days.
- The app never logs what was dictated. Only `undertone compare` prints it, because that is its job.
- Dictated words are content. Providers get no tools, and any tool use fails the request.
- Text goes wherever the cursor is when it arrives, not where recording began.
- Text first, then animation, then sound. The user never waits on decoration.
