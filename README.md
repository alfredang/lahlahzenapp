# LahLah Zen

**LahLah Zen** (formerly Zen Mindfulness Practice) is a native iOS app for practicing mindfulness — **guided practices** in **4 voices** (English
female/male and 中文 female/male) and **silent Meditation** from 10 to 60 minutes, playing locally on your iPhone behind one of **6 calm animated
backdrops**. Pick a **practice** and **length**, choose your **voice**, and play **background music**
— two bundled soundtracks, a song from your Apple Music library, or your own MP3s — with a volume
control. A single Start ⇄ Stop button plus Pause / Resume and a scrubber drive the session. Playback **keeps running when the phone is locked**. No account,
no network, no data collection.

![LahLah Zen — practice screen](screenshot.png)

[![Download on the App Store](https://img.shields.io/badge/App%20Store-Download-0D96F6?logo=appstore&logoColor=white)](https://apps.apple.com/app/id6782172209)

## Tech Stack

![iOS](https://img.shields.io/badge/iOS-17.0%2B-black?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-6.0-FA7343?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-0066CC?logo=swift&logoColor=white)
![AVFoundation](https://img.shields.io/badge/AVFoundation-1575F9?logo=apple&logoColor=white)
![XcodeGen](https://img.shields.io/badge/XcodeGen-project.yml-2C3E50)

- **Swift 6 / SwiftUI** — single-screen declarative UI
- **AVFoundation** — `AVAudioPlayer` for the guided voice plus a looping background-music player
- **MediaPlayer** — `MPMediaPickerController` to pick background music from the user's library
- **Files import** — `fileImporter` for the user's own MP3 / M4A / WAV files (iCloud Drive, Google Drive, …)
- **XcodeGen** — the Xcode project is generated from [`project.yml`](project.yml)
- **GitHub Actions** — auto-build + sign + submit to the App Store on app-code pushes to `main`

## Features

- 🧘 **Guided practices** — Mindfulness, Breathing and Sitting, each closing with calm words or a
  struck meditation bell
- 🔔 **Meditation without narration** — 10, 20, 30 and 60 minutes, to build up step by step; a bell
  opens and closes the sit, and the music note turns the music on or off
- 🗣️ **4 voices** — English female & male (neural), 中文 female & male
- 🌏 **English and 中文** — choosing a 中文 voice changes the whole app to Chinese
- ⏱️ **The clock works for every practice** — e.g. 5 / 10 / 15 / 20 min for Breathing — and the ending
  always lands exactly at the chosen time, even when you change it mid-session
- 🔒 **Background-safe** — audio continues when the phone locks or the app is backgrounded
- 🎵 **Background music** — on by default with two bundled soundtracks ("Stillness in the Breath",
  "Breath Between Bowls"); add a song from your Apple Music library or import your own MP3s;
  volume control (default 50%), fades out at the end of the session
- 🎶 **Music only** — tap the music note on the Practice screen to silence the narration and just
  play the soundtrack for the session; tap again to bring the voice back, even mid-session
- 🌌 **6 animated backdrops** — Aurora, Breathing Orb, Ripples, Starry Night, Ocean Waves, Fireflies
- ▶️ **Start ⇄ Stop** toggle plus **Pause / Resume**, with a draggable progress scrubber
- 📱 **iPhone-only**, portrait, fully offline — nothing leaves the device

## App icon

The icon belongs to the LahLah family: cream paper, a white disc, an ember ring and a lotus. It is drawn by
[`scripts/icon/make_icon.swift`](scripts/icon/make_icon.swift), which also writes the Android and Google Play
icons when [`lahlahzenapp_android`](https://github.com/alfredang/lahlahzenapp_android) sits at
`../../Android/lahlahzenapp`. Edit the script, not the PNGs:

```bash
swift scripts/icon/make_icon.swift
```

## Architecture

> The Xcode project, target and bundle ID keep the original `MindfulnessPractice` name, so installed
> copies update in place.

Swift files under [`MindfulnessPractice/Sources/`](MindfulnessPractice/Sources/):

| File | Role |
|------|------|
| `MindfulnessPracticeApp.swift` | `@main` entry → `MainTabView` |
| `MainTabView.swift` | Bottom tabs (Practice / Settings / Feedback / About); owns the shared `PracticeSettings` |
| `Catalog.swift` | Data model — practices, their lengths, voices, bundled soundtracks; resolves audio file names |
| `Language.swift` | `AppLanguage` (English / 中文, follows the voice) and `t(en, zh)`, used for every on-screen string |
| `PracticeSettings.swift` | `@MainActor` `ObservableObject` persisting session/voice/length/backdrop/music to `UserDefaults` |
| `PracticeView.swift` | Practice UI — top-nav (session, length, backdrop, Music-only toggle), scrubber, transport, animated backdrop |
| `PracticePlayerViewModel.swift` | `@MainActor` `ObservableObject` — schedules intro/outro + music on the **audio-device clock** so the session survives backgrounding; handles interruptions |
| `SettingsView.swift` | Voice, backdrop grid, soundtrack list (bundled / Apple Music / imported), volume |
| `MusicSources.swift` | `MusicChoice` (bundled / library / file) and `ImportedMusic` (user files in Documents) |
| `MusicPicker.swift` | `MPMediaPickerController` wrapper; restores a saved song via `persistentID` |
| `Backdrops.swift` | The 6 backdrops (`Backdrop` enum + `BackdropView`); Canvas + `TimelineView` |
| `MoodAnimationView.swift` | The Aurora backdrop (drifting colour fields + rising motes) |
| `FeedbackView.swift` | Feedback tab |
| `AboutView.swift` | About tab (developer, privacy, terms, version) |
| `Theme.swift` | Central color palette (zen sage) |

Playback is driven by hardware time (`AVAudioPlayer.play(atTime:)`), not a foreground `Timer`, so
locking the phone never interrupts the session. Every practice is an intro clip and an
outro clip; the silence between them is sized at runtime so the ending lands exactly at the chosen length.

## Build & Run

This project uses [XcodeGen](https://github.com/yonaskolb/XcodeGen) — edit `project.yml`,
never the generated `.pbxproj`.

```bash
xcodegen generate                 # regenerate MindfulnessPractice.xcodeproj
open MindfulnessPractice.xcodeproj # ⌘R in Xcode, or:

xcodebuild -project MindfulnessPractice.xcodeproj \
  -scheme MindfulnessPractice -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17' build   # or `test` for the UI tests
```

> **Audio:** the narration tracks (4 guided practices × 4 voices, each an intro + outro pair) and the Meditation bells live in
> [`MindfulnessPractice/Resources/audio/`](MindfulnessPractice/Resources/audio/) and are
> regenerated by [`scripts/generate_audio.py`](scripts/generate_audio.py). English uses the
> neural on-device TTS [kyutai `pocket-tts`](https://github.com/kyutai-labs/pocket-tts) (female
> voice "anna", male voice-cloned); 中文 uses macOS `say`. All are slowed + warmed + softened
> (atempo, EQ, gentle reverb) in ffmpeg for a calm, unhurried delivery. The closing bell is
> synthesised from inharmonic partials and mixed in after mastering. The two bundled
> soundtracks live in [`MindfulnessPractice/Resources/music/`](MindfulnessPractice/Resources/music/).

## App Store submission & CI/CD

This repo bundles two project-level skills:
[`app-store-submission`](.claude/skills/app-store-submission/) (archive, sign, upload, and submit
via the ASC API + Xcode CLI) and [`ios-auto-release`](.claude/skills/ios-auto-release/) — a GitHub
Actions pipeline ([`.github/workflows/ios-release.yml`](.github/workflows/ios-release.yml)) that
**auto-builds, signs, uploads, and submits to the App Store on every push to `main` that changes
app code** (docs, CI and skill changes never trigger a release). The App Store's "What's New" text
comes from [`CHANGELOG.md`](CHANGELOG.md).

> **iOS 27 SDK (ITMS-90725).** From April 2027 the App Store only accepts builds made with Xcode 27.
> GitHub's hosted macOS runners don't have Xcode 27 yet (`macos-26` tops out at Xcode 26.6), so the
> workflow's **iOS SDK guard** warns on older SDKs now and blocks the upload from 1 April 2027.
> Until the runner ships Xcode 27, release from a Mac with Xcode 27 (archive → export with
> [`ExportOptions.plist`](ExportOptions.plist) → `altool` upload → submit via the ASC API).
> Versions 1.2 to 1.4 were built this way, with [`ExportOptions.local.plist`](ExportOptions.local.plist) since 1.3.

## Acknowledgements

Built by [Tertiary Infotech Academy Pte Ltd](https://www.tertiaryinfotech.com/).
