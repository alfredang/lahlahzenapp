import Foundation

/// User choices that persist across launches (session, voice, length, background
/// animation, and the background-music selection / volume). Backed by `UserDefaults`.
@MainActor
final class PracticeSettings: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var sessionId: String { didSet { defaults.set(sessionId, forKey: K.session) } }
    @Published var voiceId: String { didSet { defaults.set(voiceId, forKey: K.voice) } }
    /// Chosen length (seconds) per practice id. Missing = the practice's default (see `length(of:)`).
    @Published private var lengths: [String: Double] { didSet { defaults.set(lengths, forKey: K.lengths) } }
    /// `Backdrop.rawValue` of the animated background behind the practice screen.
    @Published var backdropId: String { didSet { defaults.set(backdropId, forKey: K.backdrop) } }

    @Published var musicEnabled: Bool { didSet { defaults.set(musicEnabled, forKey: K.musicOn) } }
    /// "Music only" (the music-note button on the Practice screen): the narration is
    /// silenced and the soundtrack plays on its own for the session's length.
    @Published var musicOnly: Bool { didSet { defaults.set(musicOnly, forKey: K.musicOnly) } }
    /// 0...1 — scales the (already quiet) background-music level. Default 0.5.
    @Published var musicVolume: Double { didSet { defaults.set(musicVolume, forKey: K.musicVol) } }
    /// `MusicChoice.key` of the selected soundtrack.
    @Published var musicChoiceKey: String { didSet { defaults.set(musicChoiceKey, forKey: K.musicChoice) } }
    /// The song picked from the Music library (shown as one more soundtrack option).
    @Published var musicTitle: String? { didSet { defaults.set(musicTitle, forKey: K.musicTitle) } }
    /// Persistent id of that `MPMediaItem`, so the song survives relaunch.
    @Published var musicPersistentID: UInt64 { didSet { defaults.set(String(musicPersistentID), forKey: K.musicID) } }
    /// File names of the user's imported audio files (see `ImportedMusic`).
    @Published private(set) var importedMusic: [String] = []

    var session: MeditationSession { Catalog.session(sessionId) }
    var voice: Voice { Catalog.voice(voiceId) }
    /// The whole app follows the narration voice's language.
    var language: AppLanguage { voice.language }
    var sessionLength: Double { length(of: session) }
    var backdrop: Backdrop { Backdrop(rawValue: backdropId) ?? .aurora }
    var hasLibrarySong: Bool { musicPersistentID != 0 && musicTitle != nil }

    init() {
        sessionId = defaults.string(forKey: K.session) ?? Catalog.sessions[0].id
        voiceId = defaults.string(forKey: K.voice) ?? Catalog.voices[0].id
        // Up to 1.3 there was one length, used by the first practice only.
        let oldLength = defaults.double(forKey: K.length)
        lengths = defaults.dictionary(forKey: K.lengths) as? [String: Double]
            ?? (oldLength > 0 ? ["original": oldLength] : [:])
        backdropId = defaults.string(forKey: K.backdrop) ?? Backdrop.aurora.rawValue
        // Music is on by default now that the app ships its own soundtracks.
        musicEnabled = defaults.object(forKey: K.musicOn) as? Bool ?? true
        musicOnly = defaults.bool(forKey: K.musicOnly)
        let storedVol = defaults.object(forKey: K.musicVol) as? Double
        musicVolume = storedVol ?? 0.5
        let title = defaults.string(forKey: K.musicTitle)
        let pid = UInt64(defaults.string(forKey: K.musicID) ?? "") ?? 0
        musicTitle = title
        musicPersistentID = pid
        // Earlier versions only had a library song: keep using it if one was chosen.
        musicChoiceKey = defaults.string(forKey: K.musicChoice)
            ?? (pid != 0 ? MusicChoice.library.key : MusicChoice.default.key)
        importedMusic = ImportedMusic.list()
    }

    // MARK: - Length (the clock)

    /// The chosen length of a practice: 10 minutes until the user picks another, or the
    /// practice's own length when it only has one.
    func length(of session: MeditationSession) -> Double {
        let own = session.ownLengths
        if let chosen = lengths[session.id], own.contains(chosen) { return chosen }
        return own.contains(10 * 60) ? 10 * 60 : own[0]
    }

    /// The clock's selection. Setting it may switch to the practice that has that length.
    var lengthOption: LengthOption {
        get { LengthOption(sessionId, minutes: sessionLength / 60) }
        set {
            lengths[newValue.sessionId] = newValue.seconds
            if newValue.sessionId != sessionId { sessionId = newValue.sessionId }
        }
    }

    // MARK: - Background music

    /// The selection that will actually play: falls back to the default bundled
    /// track when the chosen one has gone (file deleted, library song removed).
    var activeMusicChoice: MusicChoice {
        switch MusicChoice(key: musicChoiceKey) {
        case .bundled(let id) where Catalog.bundledTracks.contains(where: { $0.id == id }):
            return .bundled(id)
        case .library where hasLibrarySong:
            return .library
        case .file(let name) where importedMusic.contains(name):
            return .file(name)
        default:
            return .default
        }
    }

    /// The active choice resolved to a title + playable URL.
    func resolvedMusic() -> ResolvedMusic {
        let choice = activeMusicChoice
        switch choice {
        case .bundled(let id):
            let track = Catalog.bundledTracks.first { $0.id == id } ?? Catalog.bundledTracks[0]
            return ResolvedMusic(key: choice.key, title: track.title(in: language), url: track.url)
        case .library:
            return ResolvedMusic(key: choice.key, title: musicTitle ?? language.t("Library song", "音乐库歌曲"),
                                 url: MusicLibrary.assetURL(forPersistentID: musicPersistentID))
        case .file(let name):
            return ResolvedMusic(key: choice.key, title: ImportedMusic.title(for: name),
                                 url: ImportedMusic.url(for: name))
        }
    }

    func select(_ choice: MusicChoice) {
        musicChoiceKey = choice.key
        musicEnabled = true
    }

    func setLibrarySong(title: String, persistentID: UInt64) {
        musicTitle = title
        musicPersistentID = persistentID
        select(.library)
    }

    func removeLibrarySong() {
        musicTitle = nil
        musicPersistentID = 0
        if musicChoiceKey == MusicChoice.library.key { musicChoiceKey = MusicChoice.default.key }
    }

    /// Import files picked in the Files app. Selects the last one that worked and
    /// returns a message describing any that failed (nil when all succeeded).
    func importMusic(from urls: [URL]) -> String? {
        var failures: [String] = []
        var lastImported: String?
        for url in urls {
            do { lastImported = try ImportedMusic.importFile(from: url) }
            catch let error as ImportedMusic.ImportError { failures.append(error.message(in: language)) }
            catch { failures.append(error.localizedDescription) }
        }
        refreshImportedMusic()
        if let lastImported { select(.file(lastImported)) }
        return failures.isEmpty ? nil : failures.joined(separator: "\n")
    }

    func deleteImportedMusic(_ name: String) {
        ImportedMusic.delete(name)
        refreshImportedMusic()
        if musicChoiceKey == MusicChoice.file(name).key { musicChoiceKey = MusicChoice.default.key }
    }

    /// Re-scan Documents (files can also arrive via the Files app or Finder).
    func refreshImportedMusic() {
        let list = ImportedMusic.list()
        if list != importedMusic { importedMusic = list }
    }

    private enum K {
        static let session = "pref.sessionId"
        static let voice = "pref.voiceId"
        static let length = "pref.sessionLength"   // up to 1.3
        static let lengths = "pref.lengths"
        static let backdrop = "pref.backdrop"
        static let musicOn = "pref.musicEnabled"
        static let musicOnly = "pref.musicOnly"
        static let musicVol = "pref.musicVolume"
        static let musicChoice = "pref.musicChoice"
        static let musicTitle = "pref.musicTitle"
        static let musicID = "pref.musicPersistentID"
    }
}
