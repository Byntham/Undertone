# Undertone

Hold a key, talk, and your words appear at the cursor. Undertone sends your recording to a
language model that hears audio directly, so it understands what you meant rather than guessing
word by word.

## Set up

Requires macOS 26 on Apple silicon and at least one of:

- [Antigravity CLI](https://antigravity.google/docs/getting-started), signed in with `agy login`
- [Codex CLI](https://developers.openai.com/codex/cli), signed in with `codex login`

Download the newest `Undertone-<version>.zip` from
[Releases](https://github.com/Byntham/Undertone/releases), unzip it and move Undertone to
Applications. It is not registered with Apple, so the first time macOS blocks it: open **System
Settings → Privacy & Security** and click **Open Anyway**. After that Undertone updates itself, and it
accepts only updates signed with its own key.

To be sure a first download is genuine, compare its certificate with
[`mac/Resources/certificate`](mac/Resources/certificate) before opening it:

```sh
codesign -dr- /Applications/Undertone.app
```

## Build from source

Requires Rust and Xcode. `mac/drive install` builds, signs, installs and opens the app. The first
build creates a signing certificate on your Mac, so switching between your build and a downloaded one
means granting the permissions again.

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
and its Codex sessions are never saved. Undertone checks GitHub for updates and
sends nothing else.
