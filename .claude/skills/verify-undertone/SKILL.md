---
name: verify-undertone
description: Drive the real Undertone Mac app the way a user does and capture proof. Use after changing anything a user can see, hear or feel, or when asked to test, review or grade Undertone.
---

# Verify Undertone

## Start with the test copy

`mac/test-copy` is a second Undertone that cannot reach the user's app, history, clipboard,
microphone, speakers or quota. Run it without arguments for its commands. Do everything here first,
as often as you like, without asking. Its recording window does appear on screen.

1. `mac/package && mac/dictation-check`. It must pass before anything else is worth trying.
2. Exercise your change with `start`, `say`, `answer` and `keys`, then read `page` and `log`.
3. Something new worth keeping goes into `mac/dictation-check`. See it fail without your change.

## Finish in the real app

The test copy skips real shortcuts, microphones, pasting into other apps, permissions, sounds and
model quality. Check only the ones you changed. This uses the user's Mac and quota, so keep it to a
few dictations.

`mac/drive` is the driver. It must run on the Mac, inside the logged-in session.

1. `mac/drive install`, then `mac/drive doctor`. Fix whatever it reports before going on. Missing
   permissions need the user: say which one, and never work around it.
2. Read the file in `features/` for what you changed, and pick the paths the test copy cannot cover.
3. Capture the action and its result: `mac/drive shot`, a screen recording, and `mac/drive log`,
   whose timestamps show when each screen appeared and when text was pasted.

## Rules for driving the real app

- Paste into a new TextEdit document and close it unsaved. Focus it before every dictation.
- Check nobody is typing before pressing shortcuts. The text lands wherever the cursor is.
- Quit nothing except Undertone. If another dictation app uses the same shortcuts, ask the user to
  quit it.
- Run `mac/drive audio` before every dictation, not once per session. A Mac can switch to nearby
  headphones by itself, and someone may be wearing them. If it says STOP, run
  `mac/drive audio built-in`, or mute Undertone and pick the built-in microphone in its Settings.
- Speech reaches the app through the speakers and microphone, so use made-up sentences.
- Delete the dictations you made from Home when finished.

## What counts as proof

For the flow, the test copy. For shortcuts, microphones and pasting, the real ones, with text in
another app. The gallery shows layout only.
Report what you did not manage to exercise.
