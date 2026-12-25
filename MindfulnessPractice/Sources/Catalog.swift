import Foundation

/// One choice in the clock menu: a length, and the practice that plays it.
/// (Breathing has its own shorter 5-minute recording, and each Meditation length is a
/// practice of its own, so changing the length can also change the practice.)
struct LengthOption: Hashable {
    let sessionId: String
    let seconds: Double

    init(_ sessionId: String, minutes: Double) {
        self.sessionId = sessionId
        self.seconds = minutes * 60
    }
}

/// One practice: an intro clip, a silence that scales with the chosen length, and an outro
/// clip that always ends exactly on it. Guided practices have clips per voice
/// (`<id>-<voiceId>-intro` / `-outro`); Meditation has no narration, only an opening and a
/// closing bell shared by all its lengths (`meditation-intro` / `-outro`).
struct MeditationSession: Identifiable, Hashable {
    let id: String
    private let nameEN: String
    private let nameZH: String
    private let subtitleEN: String
    private let subtitleZH: String
    let isGuided: Bool
    /// What the clock menu offers while this practice is selected.
    let lengthOptions: [LengthOption]

    init(id: String, name: (en: String, zh: String), subtitle: (en: String, zh: String),
         isGuided: Bool = true, lengthOptions: [LengthOption]) {
        self.id = id
        (nameEN, nameZH) = name
        (subtitleEN, subtitleZH) = subtitle
        self.isGuided = isGuided
        self.lengthOptions = lengthOptions
    }

    /// The lengths this practice itself can run for (seconds).
    var ownLengths: [Double] { lengthOptions.filter { $0.sessionId == id }.map(\.seconds) }

    /// "Breathing - 10 mins" / "呼吸 - 10 分钟"
    func title(length: Double, in language: AppLanguage) -> String {
        "\(language.t(nameEN, nameZH)) - \(language.minutes(length))"
    }
    func subtitle(in language: AppLanguage) -> String { language.t(subtitleEN, subtitleZH) }

    private func clip(for voice: Voice) -> String { isGuided ? "\(id)-\(voice.id)" : "meditation" }
    func introResource(for voice: Voice) -> String { clip(for: voice) + "-intro" }
    func outroResource(for voice: Voice) -> String { clip(for: voice) + "-outro" }
}

/// A narration voice. `id` matches the generated audio-file suffix.
struct Voice: Identifiable, Hashable {
    let id: String
    let label: String
    /// Also the language the app is shown in while this voice is selected.
    let language: AppLanguage
}

/// A background soundtrack bundled with the app.
struct BundledTrack: Identifiable, Hashable {
    let id: String
    let titleEN: String
    let titleZH: String

    func title(in language: AppLanguage) -> String { language.t(titleEN, titleZH) }

    var url: URL? {
        Bundle.main.url(forResource: id, withExtension: "mp3")
            ?? Bundle.main.url(forResource: id, withExtension: "mp3", subdirectory: "music")
    }
}

enum Catalog {
    private static let breathingLengths = [
        LengthOption("awareness5", minutes: 5), LengthOption("awareness10", minutes: 10),
        LengthOption("awareness10", minutes: 15), LengthOption("awareness10", minutes: 20),
    ]
    /// Silent sits to build up to, one step at a time.
    private static let meditationLengths = [10.0, 20, 30, 60].map {
        LengthOption("meditation\(Int($0))", minutes: $0)
    }

    static let sessions: [MeditationSession] = [
        MeditationSession(
            id: "original",
            name: ("Mindfulness", "正念"),
            subtitle: ("Breathe with the light", "随光而息"),
            lengthOptions: [5.0, 10, 15, 20].map { LengthOption("original", minutes: $0) }
        ),
        MeditationSession(
            id: "awareness5",
            name: ("Breathing", "呼吸"),
            subtitle: ("Awareness of breath", "觉察呼吸"),
            lengthOptions: breathingLengths
        ),
        MeditationSession(
            id: "awareness10",
            name: ("Breathing", "呼吸"),
            subtitle: ("Awareness of breath", "觉察呼吸"),
            lengthOptions: breathingLengths
        ),
        MeditationSession(
            id: "sitting10",
            name: ("Sitting", "静坐"),
            subtitle: ("Open awareness", "开放觉察"),
            lengthOptions: [10.0, 15, 20, 30].map { LengthOption("sitting10", minutes: $0) }
        ),
    ] + meditationLengths.map { option in
        MeditationSession(
            id: option.sessionId,
            name: ("Meditation", "冥想"),
            subtitle: ("No narration, just a bell", "无旁白，仅有钟声"),
            isGuided: false,
            lengthOptions: meditationLengths
        )
    }

    /// Soundtracks shipped in the app (`Resources/music/<id>.mp3`). The first is the
    /// default background music on a fresh install.
    static let bundledTracks: [BundledTrack] = [
        BundledTrack(id: "stillness-in-the-breath", titleEN: "Stillness in the Breath", titleZH: "息中寂静"),
        BundledTrack(id: "breath-between-bowls", titleEN: "Breath Between Bowls", titleZH: "钵声之间"),
    ]

    static let voices: [Voice] = [
        Voice(id: "en-f", label: "English · Female", language: .en),
        Voice(id: "en-m", label: "English · Male", language: .en),
        Voice(id: "zh-f", label: "中文 · 女声", language: .zh),
        Voice(id: "zh-m", label: "中文 · 男声", language: .zh),
    ]

    static func session(_ id: String) -> MeditationSession {
        sessions.first { $0.id == id } ?? sessions[0]
    }
    static func voice(_ id: String) -> Voice {
        voices.first { $0.id == id } ?? voices[0]
    }
}
