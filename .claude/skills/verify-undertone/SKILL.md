---
name: verify-undertone
description: Drive the real Undertone Mac app the way a user does and capture proof. Use after changing anything a user can see, hear or feel, or when asked to test, review or grade Undertone.
---

# Verify Undertone

`mac/drive` is the driver; run it without arguments for its commands. It must run on the Mac,
inside the logged-in session.

1. `mac/drive install`, then `mac/drive doctor`. Fix whatever it reports before going on. Missing
   permissions need the user: say which one, and never work around it.
2. Read the file in `features/` for what you changed, and exercise every path it lists.
3. Capture the action and its result: `mac/drive shot`, a screen recording, and `mac/drive log`,
   whose timestamps show when each screen appeared and when text was pasted.

## Rules for driving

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

The real shortcut, the real microphone, and text in another app. The gallery shows layout only.
Report what you did not manage to exercise.
