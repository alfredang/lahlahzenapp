import AVFoundation
import Foundation

/// Where the background music comes from. Persisted as `key`.
enum MusicChoice: Hashable {
    /// One of `Catalog.bundledTracks`, by id.
    case bundled(String)
    /// The song picked from the user's Apple Music / iTunes library
    /// (its title + persistent id live in `PracticeSettings`).
    case library
    /// An audio file the user imported, stored in the app's Documents folder.
    case file(String)

    static let `default` = MusicChoice.bundled(Catalog.bundledTracks[0].id)

    init?(key: String) {
        if key == "library" { self = .library; return }
        if key.hasPrefix("bundled:") { self = .bundled(String(key.dropFirst(8))); return }
        if key.hasPrefix("file:") { self = .file(String(key.dropFirst(5))); return }
        return nil
    }

    var key: String {
        switch self {
        case .bundled(let id): "bundled:\(id)"
        case .library: "library"
        case .file(let name): "file:\(name)"
        }
    }
}

/// A music choice resolved to something playable (`url` is nil when it can't be played,
/// e.g. a copy-protected Apple Music track).
struct ResolvedMusic: Equatable {
    let key: String
    let title: String
    let url: URL?
}

/// The user's own audio files (MP3, M4A, WAV…). They live in the app's Documents
/// folder, which is also visible in the Files app ("On My iPhone › LahLah
/// Zen") and Finder file sharing, so files dropped in there show up too.
enum ImportedMusic {
    static let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "caf", "flac"]

    enum ImportError: Error {
        case unplayable(String)
        func message(in language: AppLanguage) -> String {
            switch self {
            case .unplayable(let name):
                language.t("“\(name)” isn’t an audio file this iPhone can play.",
                           "这台 iPhone 无法播放“\(name)”。")
            }
        }
    }

    static var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static func url(for name: String) -> URL { folder.appendingPathComponent(name) }

    static func title(for name: String) -> String {
        (name as NSString).deletingPathExtension
    }

    static func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: url(for: name).path)
    }

    /// Imported audio files, alphabetically.
    static func list() -> [String] {
        let items = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return items
            .filter { audioExtensions.contains(($0 as NSString).pathExtension.lowercased()) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Copy a file picked in the Files app (iCloud Drive, Google Drive, Dropbox…) into
    /// the app, check it plays, and return its stored file name.
    static func importFile(from source: URL) throws -> String {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let dest = uniqueDestination(for: source.lastPathComponent)

        // Coordinated read so cloud-provider files are downloaded before we copy them.
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { readURL in
            do { try FileManager.default.copyItem(at: readURL, to: dest) } catch { copyError = error }
        }
        if let error = coordinationError ?? copyError { throw error }

        do {
            _ = try AVAudioPlayer(contentsOf: dest)
        } catch {
            try? FileManager.default.removeItem(at: dest)
            throw ImportError.unplayable(source.lastPathComponent)
        }
        return dest.lastPathComponent
    }

    static func delete(_ name: String) {
        try? FileManager.default.removeItem(at: url(for: name))
    }

    private static func uniqueDestination(for fileName: String) -> URL {
        let base = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        var candidate = url(for: fileName)
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = url(for: ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
            n += 1
        }
        return candidate
    }
}
