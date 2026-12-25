import SwiftUI

struct PracticeView: View {
    @EnvironmentObject private var settings: PracticeSettings
    @StateObject private var viewModel = PracticePlayerViewModel()

    private var session: MeditationSession { settings.session }
    private var lang: AppLanguage { settings.language }
    private var title: String { session.title(length: settings.sessionLength, in: lang) }

    /// Everything that decides which audio is loaded, applied together in one step.
    private struct Selection: Equatable {
        let sessionId: String, voiceId: String, length: Double
    }

    var body: some View {
        NavigationStack {
            ZStack {
                BackdropView(style: settings.backdrop)
                    .id(settings.backdrop)
                    .transition(.opacity)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    header
                    Spacer(minLength: 0)
                    controls
                        .padding(.horizontal, 22)
                        .padding(.top, 18)
                        .padding(.bottom, 18)
                        .background(
                            LinearGradient(colors: [.clear, Theme.auraBottom.opacity(0.85)],
                                           startPoint: .top, endPoint: .bottom)
                                .ignoresSafeArea(edges: .bottom)
                        )
                }
            }
            .animation(.easeInOut(duration: 0.8), value: settings.backdrop)
            .toolbar { topNav }
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear { settings.refreshImportedMusic(); reloadAudio() }
        .onChange(of: Selection(sessionId: settings.sessionId, voiceId: settings.voiceId,
                                length: settings.sessionLength)) { _, _ in reloadAudio() }
        .onChange(of: settings.musicEnabled) { _, _ in applyMusic() }
        .onChange(of: settings.musicOnly) { _, _ in applyMusic() }
        .onChange(of: settings.musicChoiceKey) { _, _ in applyMusic() }
        .onChange(of: settings.musicPersistentID) { _, _ in applyMusic() }
        .onChange(of: settings.importedMusic) { _, _ in applyMusic() }
        .onChange(of: settings.musicVolume) { _, new in viewModel.setMusicVolume(new) }
    }

    // MARK: - Top navigation (session • length • backdrop • music toggle)

    @ToolbarContentBuilder
    private var topNav: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Menu {
                Picker(lang.t("Practice", "练习"), selection: $settings.sessionId) {
                    ForEach(Catalog.sessions) { s in
                        Text(s.title(length: settings.length(of: s), in: lang)).tag(s.id)
                    }
                }
            } label: {
                Label(title, systemImage: "square.stack.3d.up.fill")
                    .font(.system(.subheadline, design: .rounded))
                    .lineLimit(1)
            }
            .accessibilityIdentifier("practice.menu")
            .tint(Theme.ink)
        }

        ToolbarItemGroup(placement: .topBarTrailing) {
            lengthControl
            Menu {
                Picker(lang.t("Background", "背景"), selection: $settings.backdropId) {
                    ForEach(Backdrop.allCases) { b in
                        Label(b.title(in: lang), systemImage: b.icon).tag(b.rawValue)
                    }
                }
            } label: {
                Image(systemName: "sparkles")
            }
            .tint(Theme.ink)
            .accessibilityLabel(lang.t("Background animation", "动态背景"))
            musicButton
        }
    }

    /// Guided practices: "music only", which silences the narration and plays just the
    /// soundtrack. Meditation has no narration, so there it turns the music on or off.
    private var musicButton: some View {
        let on = session.isGuided ? settings.musicOnly : settings.musicEnabled
        return Button {
            if session.isGuided { settings.musicOnly.toggle() } else { settings.musicEnabled.toggle() }
        } label: {
            Image(systemName: "music.note")
                .symbolEffect(.bounce, value: on)
        }
        .tint(on ? Theme.accent : Theme.mutedInk)
        .accessibilityIdentifier("practice.music")
        .accessibilityLabel(session.isGuided ? lang.t("Music only", "仅播放音乐") : lang.t("Music", "音乐"))
        .accessibilityValue(on ? lang.t("On", "开") : lang.t("Off", "关"))
    }

    /// The clock: how long the practice lasts. Works for every practice.
    private var lengthControl: some View {
        Menu {
            Picker(lang.t("Length", "时长"), selection: $settings.lengthOption) {
                ForEach(session.lengthOptions, id: \.self) { option in
                    Text(lang.minutes(option.seconds)).tag(option)
                }
            }
        } label: {
            Label(lang.minutes(settings.sessionLength), systemImage: "timer")
                .font(.system(.subheadline, design: .rounded))
        }
        .tint(Theme.ink)
        .accessibilityIdentifier("practice.length")
        .accessibilityLabel(lang.t("Length", "时长"))
        .accessibilityValue(lang.minutes(settings.sessionLength))
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 33, weight: .regular, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Theme.ink)
                .accessibilityIdentifier("practice.title")
            Text(session.subtitle(in: lang))
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(Theme.mutedInk)
            if let musicNote {
                Label(musicNote, systemImage: "music.note")
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 4)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: musicNote)
        .shadow(color: .black.opacity(0.35), radius: 10, y: 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var musicNote: String? {
        if session.isGuided {
            return settings.musicOnly ? lang.t("Music only · narration off", "仅播放音乐 · 旁白已关闭") : nil
        }
        return settings.musicEnabled ? lang.t("Music on", "音乐已开启") : lang.t("Music off · silent", "音乐已关闭 · 静默")
    }

    // MARK: - Transport

    private var controls: some View {
        VStack(spacing: 18) {
            if viewModel.audioMissing {
                Text(lang.t("This voice isn’t available for this practice yet.", "此练习暂不支持该语音。"))
                    .font(.footnote)
                    .foregroundStyle(Theme.mutedInk)
                    .multilineTextAlignment(.center)
            }
            if let problem = viewModel.musicProblem {
                Text(problem.message(in: lang))
                    .font(.footnote)
                    .foregroundStyle(Theme.mutedInk)
                    .multilineTextAlignment(.center)
            }

            ScrubberView(clock: viewModel.clock, length: viewModel.sessionLength, onSeek: viewModel.seek)

            // Start turns into Stop once a session is running; Stop resets it to Start.
            // Pause / Resume only applies while a session is running.
            HStack(spacing: 44) {
                if viewModel.isSessionActive {
                    controlButton(title: lang.t("Stop", "停止"), systemImage: "stop.fill", prominent: true) { viewModel.stop() }
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                } else {
                    controlButton(title: lang.t("Start", "开始"), systemImage: "play.fill", prominent: true) { viewModel.start() }
                        .disabled(viewModel.audioMissing)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
                controlButton(title: viewModel.isPlaying || !viewModel.isSessionActive ? lang.t("Pause", "暂停") : lang.t("Resume", "继续"),
                              systemImage: viewModel.isPlaying || !viewModel.isSessionActive ? "pause.fill" : "play.fill") {
                    viewModel.isPlaying ? viewModel.pause() : viewModel.start()
                }
                .disabled(!viewModel.isSessionActive)
                .opacity(viewModel.isSessionActive ? 1 : 0.4)
            }
            .animation(.spring(duration: 0.3), value: viewModel.isSessionActive)
        }
    }

    // MARK: - Wiring

    private func reloadAudio() {
        viewModel.load(session: session, voice: settings.voice, length: settings.sessionLength)
        applyMusic()
    }

    private func applyMusic() {
        // Music only always plays the soundtrack, even if background music is off in Settings.
        let musicOnly = session.isGuided && settings.musicOnly
        let musicOn = settings.musicEnabled || musicOnly
        viewModel.setMix(narrationMuted: musicOnly, musicIsAlone: musicOnly || !session.isGuided)
        viewModel.applyMusic(enabled: musicOn, volume: settings.musicVolume,
                             music: musicOn ? settings.resolvedMusic() : nil)
    }

    private func controlButton(title: String, systemImage: String, prominent: Bool = false,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: systemImage)
                    .font(.system(size: prominent ? 32 : 28, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: prominent ? 72 : 62, height: prominent ? 72 : 62)
                    .background(prominent ? Theme.surfaceStrong : Theme.surface, in: Circle())
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                Text(title)
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(Theme.mutedInk)
            }
            .frame(minWidth: 76)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.control)
        .accessibilityLabel(title)
    }
}

/// Time played, scrubber, time left. The only part of the screen that redraws as time passes
/// (see `PlaybackClock`).
private struct ScrubberView: View {
    @ObservedObject var clock: PlaybackClock
    let length: Double
    let onSeek: (Double) -> Void
    /// Where the thumb is while the user drags it; nil = follow the clock.
    @State private var dragged: Double?

    var body: some View {
        HStack(spacing: 14) {
            Text(timeString(clock.time))
                .font(.system(.headline, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .frame(width: 58, alignment: .leading)

            Slider(value: Binding(get: { dragged ?? min(clock.time, length) }, set: { dragged = $0 }),
                   in: 0...max(length, 1),
                   onEditingChanged: { editing in
                       if editing {
                           dragged = dragged ?? clock.time
                       } else {
                           if let dragged { onSeek(dragged) }
                           dragged = nil
                       }
                   })
                .tint(Theme.progress)

            Text("-\(timeString(max(length - clock.time, 0)))")
                .font(.system(.headline, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .frame(width: 68, alignment: .trailing)
        }
    }

    private func timeString(_ seconds: Double) -> String {
        let total = max(Int(seconds.rounded(.down)), 0)
        return "\(total / 60):" + String(format: "%02d", total % 60)
    }
}

#Preview {
    PracticeView().environmentObject(PracticeSettings())
}
