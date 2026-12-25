import AVFoundation
import Foundation

/// Why the chosen soundtrack can't play (worded by the view in the app's language).
enum MusicProblem: Equatable {
    case copyProtected(String)
    case unplayable(String)

    func message(in language: AppLanguage) -> String {
        switch self {
        case .copyProtected(let title):
            language.t("“\(title)” can’t be played here — Apple Music streaming songs are copy-protected. Pick a song you own, or another soundtrack.",
                       "无法在此播放“\(title)”——Apple Music 串流歌曲受版权保护。请选择你已购买的歌曲，或其他配乐。")
        case .unplayable(let title):
            language.t("Couldn’t play “\(title)”.", "无法播放“\(title)”。")
        }
    }
}

/// The running time, on its own so that only the scrubber redraws five times a second.
/// Publishing it from the view model redrew the whole screen, and an open toolbar menu
/// (the clock, the practice list) then lost taps while a session was running.
@MainActor
final class PlaybackClock: ObservableObject {
    @Published fileprivate(set) var time: Double = 0
}

/// Drives playback for the currently-selected session + voice.
///
/// Playback is scheduled on the audio-device clock (`play(atTime:)`) rather than a
/// `Timer`, so the experience keeps running unbroken when the phone locks or the
/// app is suspended — including the closing words or bell, which are scheduled
/// to end exactly at the chosen length. The `Timer` only updates the
/// on-screen scrubber while the app is in the foreground.
@MainActor
final class PracticePlayerViewModel: ObservableObject {
    @Published var isPlaying = false
    /// True from Start until Stop (or the session ends) — including while paused.
    /// Drives the Start ⇄ Stop button.
    @Published private(set) var isSessionActive = false
    let clock = PlaybackClock()
    private var currentTime: Double {
        get { clock.time }
        set { clock.time = newValue }
    }
    @Published private(set) var sessionLength: Double = 0
    @Published var audioMissing = false
    @Published private(set) var musicProblem: MusicProblem?

    private var introPlayer: AVAudioPlayer?   // opening clip (or bell)
    private var outroPlayer: AVAudioPlayer?   // closing clip (or bell)
    /// Loops silence from Start to Stop, so iOS never suspends the app in the long quiet
    /// stretches of a session (above all Meditation with the music off) before the closing.
    private let keepAlivePlayer = PracticePlayerViewModel.makeSilence()
    private var musicPlayer: AVAudioPlayer?
    private var introDuration: Double = 0
    private var outroDuration: Double = 0

    private var loadedClip: String?
    private var preferredLength: Double = 10 * 60
    private var musicVolumePref = 0.5
    /// Music-only mode: narration is muted (kept running silently so toggling back
    /// mid-session drops straight into the right place) and the music plays fuller.
    private var narrationMuted = false
    /// No voice to sit beneath (music only, or a practice without narration).
    private var musicIsAlone = false
    private var loadedMusicKey: String?
    private var resumeAfterInterruption = false

    private var ticker: Timer?
    private var anchorDate: Date?
    private var anchorElapsed: Double = 0

    private let minGap: Double = 5         // shortest mid-session silence we allow
    private let musicFadeOut: Double = 8   // music fades over the final seconds

    init() {
        configureAudioSession()
        registerForInterruptions()
    }

    // MARK: - Configuration (driven by PracticeSettings via the View)

    /// Load the audio for a session + voice. A new recording stops any current playback;
    /// a new length for the same one is applied in place, even mid-session.
    func load(session: MeditationSession, voice: Voice, length: Double) {
        let clip = session.introResource(for: voice)
        if clip == loadedClip {
            setLength(length)
            return
        }
        stop()
        loadedClip = clip
        preferredLength = length

        introPlayer = makePlayer(named: clip)
        introDuration = introPlayer?.duration ?? 0
        outroPlayer = makePlayer(named: session.outroResource(for: voice))
        outroDuration = outroPlayer?.duration ?? 0

        audioMissing = (introPlayer == nil || outroPlayer == nil)
        applyNarrationVolume()
        recomputeSessionLength()
    }

    private func setLength(_ length: Double) {
        guard length != preferredLength else { return }
        let now = isPlaying ? clampedNow() : currentTime
        preferredLength = length
        recomputeSessionLength()
        // Already past the new end: go straight to the closing rather than cutting off.
        if isSessionActive { seek(to: min(now, sessionLength - outroDuration)) }
    }

    // MARK: - Background music

    /// Apply the background-music settings. Switching track mid-session swaps the
    /// music in place without interrupting the voice.
    func applyMusic(enabled: Bool, volume: Double, music: ResolvedMusic?) {
        musicVolumePref = volume
        guard enabled, let music else {
            musicPlayer?.stop()
            musicPlayer = nil
            loadedMusicKey = nil
            musicProblem = nil
            return
        }
        if music.key != loadedMusicKey || musicPlayer == nil {
            musicPlayer?.stop()
            musicPlayer = nil
            loadedMusicKey = music.key
            loadMusic(music)
            if isPlaying, let player = musicPlayer {
                startMusic(player, at: player.deviceCurrentTime + 0.05, sessionTime: clampedNow())
            }
        }
        musicPlayer?.volume = musicLevel
    }

    func setMusicVolume(_ volume: Double) {
        musicVolumePref = volume
        musicPlayer?.volume = musicLevel
    }

    /// `narrationMuted`: music only. `musicIsAlone`: no voice is heard, so the music plays
    /// fuller. Takes effect immediately, even mid-session.
    func setMix(narrationMuted: Bool, musicIsAlone: Bool) {
        self.narrationMuted = narrationMuted
        self.musicIsAlone = musicIsAlone
        applyNarrationVolume()
        musicPlayer?.volume = musicLevel
    }

    private func applyNarrationVolume() {
        let v: Float = narrationMuted ? 0 : 1
        introPlayer?.volume = v
        outroPlayer?.volume = v
    }

    /// Background music sits gently beneath the voice: a 0...1 user setting scaled
    /// into a quiet ceiling so it never overpowers the narration. On its own it plays
    /// at a fuller level.
    private var musicLevel: Float { Float(musicVolumePref) * (musicIsAlone ? 0.9 : 0.45) }

    private func loadMusic(_ music: ResolvedMusic) {
        guard let url = music.url else {
            musicProblem = .copyProtected(music.title)
            return
        }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = musicLevel
            player.prepareToPlay()
            musicPlayer = player
            musicProblem = nil
        } catch {
            musicProblem = .unplayable(music.title)
        }
    }

    /// Start the music at the position it would be at `sessionTime` into the session
    /// (so pause/resume and seeking stay in step), looping just enough to cover the
    /// rest of the session — all on the device clock, so it carries on when locked.
    private func startMusic(_ music: AVAudioPlayer, at deviceTime: TimeInterval, sessionTime: Double) {
        let unit = max(music.duration, 1)
        let position = sessionTime.truncatingRemainder(dividingBy: unit)
        let remainingAfterFirstPass = sessionLength - sessionTime - (unit - position)
        music.numberOfLoops = remainingAfterFirstPass > 0 ? Int(ceil(remainingAfterFirstPass / unit)) : 0
        music.currentTime = position
        music.volume = musicLevel
        music.play(atTime: deviceTime)
    }

    // MARK: - Transport

    /// Start a session, or resume a paused one from where it left off.
    func start() {
        guard introPlayer != nil, !isPlaying else { return }
        if currentTime >= sessionLength - 0.3 { currentTime = 0 }
        try? AVAudioSession.sharedInstance().setActive(true)
        keepAlivePlayer?.play()
        schedule(from: currentTime)
        isPlaying = true
        isSessionActive = true
        startTicker()
    }

    func pause() {
        guard isPlaying else { return }
        currentTime = clampedNow()
        introPlayer?.pause()
        outroPlayer?.pause()
        musicPlayer?.pause()
        keepAlivePlayer?.pause()
        isPlaying = false
        ticker?.invalidate()
    }

    func stop() {
        introPlayer?.stop()
        outroPlayer?.stop()
        musicPlayer?.stop()
        keepAlivePlayer?.stop()
        introPlayer?.currentTime = 0
        outroPlayer?.currentTime = 0
        ticker?.invalidate()
        isPlaying = false
        isSessionActive = false
        currentTime = 0
        anchorDate = nil
        musicPlayer?.volume = musicLevel
    }

    func seek(to seconds: Double) {
        let clamped = min(max(seconds, 0), sessionLength)
        currentTime = clamped
        if isPlaying {
            introPlayer?.pause()
            outroPlayer?.pause()
            musicPlayer?.pause()
            schedule(from: clamped)
        }
    }

    // MARK: - Scheduling

    /// Schedule both clips (and music) on the shared device clock so playback is
    /// driven by hardware time — robust to the app being suspended in the background.
    private func schedule(from t: Double) {
        guard let intro = introPlayer else { return }
        let base = intro.deviceCurrentTime + 0.2
        let outroStart = sessionLength - outroDuration

        // Opening, then (after the silence) the closing.
        if t < introDuration {
            intro.currentTime = t
            intro.play(atTime: base)
        }
        if let outro = outroPlayer {
            if t <= outroStart {
                outro.currentTime = 0
                outro.play(atTime: base + (outroStart - t))
            } else {
                outro.currentTime = min(t - outroStart, max(outro.duration - 0.05, 0))
                outro.play(atTime: base)
            }
        }

        // Music: loop enough to cover the remaining session, then fall silent.
        if let music = musicPlayer {
            startMusic(music, at: base, sessionTime: t)
        }

        anchorElapsed = t
        anchorDate = Date().addingTimeInterval(0.2)
    }

    // MARK: - Internals

    private func recomputeSessionLength() {
        sessionLength = max(preferredLength, introDuration + outroDuration + minGap)
    }

    /// Two seconds of silence as an in-memory WAV, looping until stopped.
    private static func makeSilence() -> AVAudioPlayer? {
        let rate: UInt32 = 8_000, bytes: UInt32 = rate * 2 * 2   // 16-bit mono
        var wav = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { wav.append(contentsOf: $0) } }
        wav.append(contentsOf: Array("RIFF".utf8)); put(36 + bytes); wav.append(contentsOf: Array("WAVEfmt ".utf8))
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(rate); put(rate * 2); put(UInt16(2)); put(UInt16(16))
        wav.append(contentsOf: Array("data".utf8)); put(bytes); wav.append(Data(count: Int(bytes)))
        let player = try? AVAudioPlayer(data: wav)
        player?.numberOfLoops = -1
        return player
    }

    private func makePlayer(named name: String) -> AVAudioPlayer? {
        let url = Bundle.main.url(forResource: name, withExtension: "m4a")
            ?? Bundle.main.url(forResource: name, withExtension: "m4a", subdirectory: "audio")
        guard let url else { return nil }
        let player = try? AVAudioPlayer(contentsOf: url)
        player?.prepareToPlay()
        return player
    }

    private func clampedNow() -> Double {
        guard let anchorDate else { return currentTime }
        return min(anchorElapsed + Date().timeIntervalSince(anchorDate), sessionLength)
    }

    private func configureAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            assertionFailure("Audio session setup failed: \(error)")
        }
    }

    private func registerForInterruptions() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            // Extract Sendable primitives before hopping onto the main actor.
            let info = note.userInfo
            let typeRaw = info?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionRaw = info?[AVAudioSessionInterruptionOptionKey] as? UInt
            MainActor.assumeIsolated {
                self?.handleInterruption(typeRaw: typeRaw, optionRaw: optionRaw)
            }
        }
    }

    private func handleInterruption(typeRaw: UInt?, optionRaw: UInt?) {
        guard let typeRaw, let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else { return }
        switch type {
        case .began:
            // Only auto-resume a session the interruption paused, not one the user paused.
            resumeAfterInterruption = isPlaying
            if isPlaying { pause() }
        case .ended:
            let opts = optionRaw.map { AVAudioSession.InterruptionOptions(rawValue: $0) }
            if resumeAfterInterruption, opts?.contains(.shouldResume) == true { start() }
            resumeAfterInterruption = false
        @unknown default:
            break
        }
    }

    private func startTicker() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        guard isPlaying else { return }
        currentTime = clampedNow()
        let remaining = sessionLength - currentTime
        if let music = musicPlayer, remaining < musicFadeOut {
            music.volume = musicLevel * Float(max(remaining, 0) / musicFadeOut)
        }
        if remaining <= 0.05 { stop() }
    }
}
