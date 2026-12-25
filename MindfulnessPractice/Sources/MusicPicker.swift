import SwiftUI
import MediaPlayer

/// Wraps `MPMediaPickerController` so the user can pick background music from their
/// own Music library. Returns the chosen item's title, persistent id (for restoring
/// the choice later) and playable file URL (nil for tracks with no local/owned
/// asset, e.g. DRM-protected Apple Music that hasn't been downloaded).
struct MusicPicker: UIViewControllerRepresentable {
    var language: AppLanguage = .en
    var onPick: (_ title: String, _ persistentID: UInt64, _ url: URL?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> MPMediaPickerController {
        let picker = MPMediaPickerController(mediaTypes: .music)
        picker.allowsPickingMultipleItems = false
        picker.showsCloudItems = true
        picker.prompt = language.t("Choose background music for your session", "为练习选择背景音乐")
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: MPMediaPickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, MPMediaPickerControllerDelegate {
        let parent: MusicPicker
        init(_ parent: MusicPicker) { self.parent = parent }

        func mediaPicker(_ mediaPicker: MPMediaPickerController, didPickMediaItems collection: MPMediaItemCollection) {
            let item = collection.items.first
            let title = item?.title ?? parent.language.t("Background music", "背景音乐")
            parent.onPick(title, item?.persistentID ?? 0, item?.assetURL)
            parent.dismiss()
        }

        func mediaPickerDidCancel(_ mediaPicker: MPMediaPickerController) {
            parent.dismiss()
        }
    }
}

/// Resolves a previously-picked song (by persistent id) back to a playable URL.
enum MusicLibrary {
    static func assetURL(forPersistentID id: UInt64) -> URL? {
        guard id != 0 else { return nil }
        let query = MPMediaQuery.songs()
        query.addFilterPredicate(
            MPMediaPropertyPredicate(value: id, forProperty: MPMediaItemPropertyPersistentID)
        )
        return query.items?.first?.assetURL
    }
}
