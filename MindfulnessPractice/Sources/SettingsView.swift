import SwiftUI
import UniformTypeIdentifiers

/// Settings tab: narration voice, background animation, and background music
/// (bundled soundtracks, a song from the Music library, or the user's own files).
struct SettingsView: View {
    @EnvironmentObject private var settings: PracticeSettings
    @State private var showingMusicPicker = false
    @State private var showingFileImporter = false
    @State private var musicHint: String?

    private var lang: AppLanguage { settings.language }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(lang.t("Narration voice", "旁白语音"), selection: $settings.voiceId) {
                        ForEach(Catalog.voices) { voice in
                            Text(voice.label).tag(voice.id)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text(lang.t("Voice", "语音"))
                } footer: {
                    Text(lang.t("Choose a 中文 voice to use the whole app in Chinese.",
                                "选择 English 语音，即可切换回英文界面。"))
                }

                Section(lang.t("Background animation", "动态背景")) {
                    backdropGrid
                }

                Section {
                    Toggle(lang.t("Play background music", "播放背景音乐"), isOn: $settings.musicEnabled)
                    volumeControl
                } header: {
                    Text(lang.t("Background music", "背景音乐"))
                }

                Section {
                    ForEach(Catalog.bundledTracks) { track in
                        trackRow(title: track.title(in: lang), detail: lang.t("Included", "内置"), icon: "music.note",
                                 choice: .bundled(track.id))
                    }
                    if settings.hasLibrarySong, let title = settings.musicTitle {
                        trackRow(title: title, detail: lang.t("Apple Music library", "Apple Music 音乐库"), icon: "music.note.house",
                                 choice: .library)
                            .swipeActions {
                                Button(lang.t("Remove", "移除"), role: .destructive) { settings.removeLibrarySong() }
                            }
                    }
                    ForEach(settings.importedMusic, id: \.self) { name in
                        trackRow(title: ImportedMusic.title(for: name), detail: lang.t("Your file", "你的文件"),
                                 icon: "waveform", choice: .file(name))
                    }
                    .onDelete { offsets in
                        offsets.map { settings.importedMusic[$0] }.forEach(settings.deleteImportedMusic)
                    }
                } header: {
                    Text(lang.t("Soundtrack", "配乐"))
                }

                Section {
                    Button {
                        showingMusicPicker = true
                    } label: {
                        Label(lang.t("Add from Apple Music", "从 Apple Music 添加"), systemImage: "music.note.list")
                    }
                    Button {
                        showingFileImporter = true
                    } label: {
                        Label(lang.t("Import MP3 or audio file", "导入 MP3 或音频文件"), systemImage: "square.and.arrow.down")
                    }
                } footer: {
                    Text(musicHint ?? lang.t("""
                    Import MP3, M4A, WAV or AAC files from the Files app — including iCloud Drive, \
                    Google Drive, Dropbox and OneDrive. From Apple Music you can use songs you own \
                    that are downloaded to this iPhone; streaming-only songs are copy-protected and \
                    can’t play inside other apps. Swipe left on your own tracks to remove them.
                    """, """
                    可从“文件”App 导入 MP3、M4A、WAV 或 AAC 文件，包括 iCloud 云盘、Google Drive、\
                    Dropbox 和 OneDrive。Apple Music 仅支持你已购买并下载到这台 iPhone 的歌曲；\
                    仅供串流的歌曲受版权保护，无法在其他 App 中播放。向左滑动可移除你自己的曲目。
                    """))
                }
            }
            .navigationTitle(lang.t("Settings", "设置"))
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
        }
        .onAppear { settings.refreshImportedMusic() }
        .onChange(of: settings.voiceId) { _, _ in musicHint = nil }
        .sheet(isPresented: $showingMusicPicker) {
            MusicPicker(language: lang) { title, persistentID, url in
                if url == nil {
                    musicHint = lang.t(
                        "“\(title)” is copy-protected or not downloaded, so it can’t play inside this app. Choose a song you own that’s downloaded to this iPhone, or import an MP3.",
                        "“\(title)”受版权保护或尚未下载，无法在本 App 中播放。请选择你已购买并下载到这台 iPhone 的歌曲，或导入 MP3。")
                } else {
                    musicHint = nil
                    settings.setLibrarySong(title: title, persistentID: persistentID)
                }
            }
            .ignoresSafeArea()
        }
        .fileImporter(isPresented: $showingFileImporter, allowedContentTypes: [.audio],
                      allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): musicHint = settings.importMusic(from: urls)
            case .failure(let error): musicHint = error.localizedDescription
            }
        }
    }

    // MARK: - Background animation

    private var backdropGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 12) {
            ForEach(Backdrop.allCases) { backdrop in
                let selected = settings.backdrop == backdrop
                Button {
                    settings.backdropId = backdrop.rawValue
                } label: {
                    VStack(spacing: 6) {
                        BackdropView(style: backdrop)
                            .frame(height: 92)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(selected ? Theme.accent : Color.white.opacity(0.12),
                                                  lineWidth: selected ? 2.5 : 1)
                            )
                        Text(backdrop.title(in: lang))
                            .font(.caption)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(selected ? Theme.ink : Theme.mutedInk)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)   // keeps each tile's tap separate inside the Form row
                .accessibilityLabel(backdrop.title(in: lang))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: - Music

    private func trackRow(title: String, detail: String, icon: String, choice: MusicChoice) -> some View {
        let selected = settings.activeMusicChoice == choice
        return Button {
            musicHint = nil
            settings.select(choice)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Theme.mutedInk)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.accent)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var volumeControl: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "speaker.fill").foregroundStyle(Theme.mutedInk)
                Slider(value: $settings.musicVolume, in: 0...1)
                    .tint(Theme.accent)
                Image(systemName: "speaker.wave.3.fill").foregroundStyle(Theme.mutedInk)
            }
            Text(lang.t("Volume", "音量") + " \(Int(settings.musicVolume * 100))%")
                .font(.caption)
                .foregroundStyle(Theme.mutedInk)
        }
    }
}

#Preview {
    SettingsView().environmentObject(PracticeSettings())
}
