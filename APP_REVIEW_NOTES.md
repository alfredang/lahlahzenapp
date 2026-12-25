# App Review Notes (App Store Connect)

Reusable text for **App Store Connect → App version → App Review Information → Notes**,
and for replying to App Review messages. Paste this into the Notes field on every
submission so reviewers can find the background-audio feature.

## Why this matters

iOS 1.1 was **rejected under Guideline 2.5.4 (Performance – Software Requirements)** on
2026-06-24. The reviewer (testing on an iPad Air) declared the `audio` background mode but
"could not locate any feature that requires persistent audio." It was a false negative:
the guided-meditation voiceover genuinely keeps playing when the device is locked /
backgrounded (`UIBackgroundModes: audio`). The reviewer simply never started a session and
locked the device, and the old Notes field didn't mention the feature.

**Do NOT remove `UIBackgroundModes: audio`** — it is required for the core feature.

## App Review Information → Notes (paste verbatim)

```
LahLah Zen (formerly Zen Mindfulness Practice) is an iPhone-only guided mindfulness meditation
app. No login or account required; all content
plays locally and no data is collected.

Re: Guideline 2.5.4 (background audio). The app's core feature is a GUIDED MEDITATION
VOICEOVER that the app itself provides as audible content. Persistent background audio
(UIBackgroundModes: audio) is required because users meditate with their eyes closed and
the device locked or in a pocket, so the guided narration and breathing cues must keep
playing while the app is backgrounded or the screen is off.

Steps to reproduce the background audio:
1. Open the app (Practice tab).
2. Tap Start to begin the guided meditation.
3. Lock the device or return to the Home Screen.
4. The guided meditation voiceover continues to play in the background, and appears in the
   Lock Screen / Control Center Now Playing controls.

The Meditation practices (10 to 60 minutes, no narration) use the same feature: background
music plays during the sit and a closing bell sounds at the end while the device is locked.

Users may optionally layer their own song from the Music library, which likewise continues
in the background. A screen recording on a physical device demonstrating background
playback is available on request.
```

## Reply text (when attaching the screen recording to App Review)

```
Thank you for the review. The app's core feature is a guided meditation voiceover that the
app provides as audible content. Background audio (UIBackgroundModes: audio) is required so
the narration and breathing cues continue while the user meditates with the screen locked.
To reproduce: open the Practice tab, tap Start, then lock the device or go to the Home
Screen — the guided voiceover keeps playing (visible in the Lock Screen Now Playing
controls). A screen recording on a physical device is attached.
```

## Screen recording (the reliable fix)

The single most reliable way to clear a 2.5.4 audio rejection is a screen recording on a
**physical iPhone**:

1. Open the app → Practice tab → tap **Start**.
2. Swipe to the **Home Screen** (or lock the phone) — keep recording.
3. Show the voiceover still audible + the **Lock Screen / Control Center Now Playing**
   controls showing the meditation playing.

Then App Store Connect → submission → **Reply to App Review**, attach the recording with the
reply text above.
