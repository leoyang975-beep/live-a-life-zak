import Foundation

enum MediaKind: String, Codable, Equatable {
    case photo
    case video
}

struct MediaItem: Identifiable, Codable, Equatable {
    var id: UUID
    var kind: MediaKind
    var fileName: String

    init(id: UUID = UUID(), kind: MediaKind, fileName: String) {
        self.id = id
        self.kind = kind
        self.fileName = fileName
    }
}

/// One page of the book: a few moments, the user's own words, the user's own voice.
struct StoryPage: Identifiable, Codable, Equatable {
    var id: UUID
    var createdAt: Date
    var media: [MediaItem]
    /// What the user said first (transcript, editable before saving).
    var transcript: String
    /// The follow-up question that was asked, if any.
    var followUpQuestion: String?
    /// What the user answered, if anything.
    var followUpAnswer: String
    /// Original voice takes, in order. Never uploaded anywhere.
    var audioFileNames: [String]
    /// Hand-edited text. Once set, nothing overwrites it automatically.
    var editedText: String

    var assembledText: String {
        [transcript, followUpAnswer]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    var displayText: String {
        let edited = editedText.trimmingCharacters(in: .whitespacesAndNewlines)
        return edited.isEmpty ? assembledText : edited
    }

    var firstLine: String {
        let text = displayText.replacingOccurrences(of: "\n", with: " ")
        return text.isEmpty ? "A quiet moment" : text
    }
}

enum StoryAssembler {
    /// Builds a page from a draft. Pure and testable.
    /// The page id comes from the draft, so retrying a failed save
    /// updates the same page instead of creating a duplicate.
    static func makePage(
        id: UUID,
        media: [MediaItem],
        transcript: String,
        followUpQuestion: String?,
        followUpAnswer: String,
        audioFileNames: [String],
        createdAt: Date = Date()
    ) -> StoryPage {
        StoryPage(
            id: id,
            createdAt: createdAt,
            media: media,
            transcript: transcript.trimmingCharacters(in: .whitespacesAndNewlines),
            followUpQuestion: followUpQuestion,
            followUpAnswer: followUpAnswer.trimmingCharacters(in: .whitespacesAndNewlines),
            audioFileNames: audioFileNames,
            editedText: ""
        )
    }
}
