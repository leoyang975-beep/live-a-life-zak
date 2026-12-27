import Foundation

/// Local-first storage: media and voice files plus a JSON index,
/// all inside the app sandbox. Nothing leaves the phone.
@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var pages: [StoryPage] = []

    let root: URL
    var mediaDir: URL { root.appendingPathComponent("Media", isDirectory: true) }
    var audioDir: URL { root.appendingPathComponent("Audio", isDirectory: true) }
    private var indexURL: URL { root.appendingPathComponent("pages.json") }

    init(root: URL = LibraryStore.defaultRoot) {
        self.root = root
        try? FileManager.default.createDirectory(at: mediaDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: audioDir, withIntermediateDirectories: true)
        load()
    }

    nonisolated static var defaultRoot: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return docs.appendingPathComponent("LiveALifeLibrary", isDirectory: true)
    }

    // MARK: - Files

    func url(for item: MediaItem) -> URL {
        mediaDir.appendingPathComponent(item.fileName)
    }

    func audioURL(fileName: String) -> URL {
        audioDir.appendingPathComponent(fileName)
    }

    func importMedia(data: Data, fileExtension: String, kind: MediaKind) throws -> MediaItem {
        let ext = fileExtension.isEmpty ? (kind == .photo ? "jpg" : "mov") : fileExtension
        let name = "\(UUID().uuidString).\(ext)"
        try data.write(to: mediaDir.appendingPathComponent(name), options: [.atomic])
        return MediaItem(kind: kind, fileName: name)
    }

    func importMediaFile(at source: URL, kind: MediaKind) throws -> MediaItem {
        let ext = source.pathExtension.isEmpty ? "mov" : source.pathExtension
        let name = "\(UUID().uuidString).\(ext)"
        let destination = mediaDir.appendingPathComponent(name)
        try FileManager.default.copyItem(at: source, to: destination)
        return MediaItem(kind: kind, fileName: name)
    }

    /// A fresh destination for a voice take. The file is written by the
    /// recorder directly into the library, so a failed page save can
    /// never lose the original voice.
    func newAudioDestination() -> (url: URL, fileName: String) {
        let name = "\(UUID().uuidString).m4a"
        return (audioDir.appendingPathComponent(name), name)
    }

    // MARK: - Pages

    func page(id: UUID) -> StoryPage? {
        pages.first { $0.id == id }
    }

    /// Idempotent upsert: saving the same page id twice (e.g. retrying
    /// after a failure) updates it in place, never duplicates it.
    func save(_ page: StoryPage) throws {
        if let index = pages.firstIndex(where: { $0.id == page.id }) {
            pages[index] = page
        } else {
            pages.append(page)
        }
        pages.sort { $0.createdAt > $1.createdAt }
        try persist()
    }

    /// Hand edits live in `editedText` and are never overwritten by assembly.
    func updateEditedText(pageID: UUID, text: String) throws {
        guard let index = pages.firstIndex(where: { $0.id == pageID }) else { return }
        pages[index].editedText = text
        try persist()
    }

    func delete(_ page: StoryPage) {
        for item in page.media {
            try? FileManager.default.removeItem(at: url(for: item))
        }
        for name in page.audioFileNames {
            try? FileManager.default.removeItem(at: audioURL(fileName: name))
        }
        pages.removeAll { $0.id == page.id }
        try? persist()
    }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([StoryPage].self, from: data)
        else { return }
        pages = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    private func persist() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(pages)
        try data.write(to: indexURL, options: [.atomic])
    }
}
