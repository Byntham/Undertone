# Undertone

Hold a key, talk, and your words appear at the cursor. Undertone sends your recording to a
language model that hears audio directly, so it understands what you meant rather than guessing
word by word.

## Set up

Requires macOS 26 on Apple silicon, Rust, Xcode, and at least one of:

- [Antigravity CLI](https://antigravity.google/docs/getting-started), signed in with `agy login`
- [Codex CLI](https://developers.openai.com/codex/cli), signed in with `codex login`

```sh
mac/package
ditto mac/dist/Undertone.app /Applications/Undertone.app
open /Applications/Undertone.app
```

The first build creates a local signing certificate, so macOS keeps your permissions between
builds.

## Use

| Action | Default |
|---|---|
| Talk | Hold Right ⌘, or tap it to keep going |
| Start and stop | ⌥ Space |
| Cancel | esc |

Drag the recording window anywhere. Change shortcuts, model and reasoning in Settings.

## Privacy

Audio goes to your main model through that provider's own CLI and account. If the main model fails or
is slow, it also goes to your backup model, unless you set that to None in Settings. Recordings
and text stay on your Mac for 7 days. Undertone deletes the sessions it creates in Antigravity,
and its Codex sessions are never saved.
