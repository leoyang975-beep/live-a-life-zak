import XCTest
@testable import LiveALife

@MainActor
final class LiveALifeTests: XCTestCase {

    // MARK: - Assembly

    func testAssembledPageKeepsUserWordsVerbatim() {
        let page = StoryAssembler.makePage(
            id: UUID(),
            media: [MediaItem(kind: .photo, fileName: "a.jpg")],
            transcript: "This was Saturday breakfast. The toast was burnt.",
            followUpQuestion: "What happened instead?",
            followUpAnswer: "Dad just flipped the toast over.",
            audioFileNames: ["voice.m4a"]
        )
        XCTAssertEqual(
            page.displayText,
            "This was Saturday breakfast. The toast was burnt.\n\nDad just flipped the toast over."
        )
        XCTAssertEqual(page.media.count, 1)
        XCTAssertEqual(page.audioFileNames, ["voice.m4a"])
    }

    func testHandEditIsNeverOverwrittenByAssembly() {
        var page = StoryAssembler.makePage(
            id: UUID(),
            media: [],
            transcript: "Original words.",
            followUpQuestion: nil,
            followUpAnswer: "",
            audioFileNames: []
        )
        page.editedText = "My edited words."
        XCTAssertEqual(page.displayText, "My edited words.")
    }

    // MARK: - Persistence

    private func temporaryStore() -> (LibraryStore, URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("LiveALifeTests-\(UUID().uuidString)", isDirectory: true)
        return (LibraryStore(root: root), root)
    }

    func testPersistenceRoundTrip() throws {
        let (store, root) = temporaryStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let page = StoryAssembler.makePage(
            id: UUID(),
            media: [MediaItem(kind: .video, fileName: "clip.mov")],
            transcript: "One train, twenty minutes late.",
            followUpQuestion: nil,
            followUpAnswer: "",
            audioFileNames: ["take.m4a"],
            createdAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        try store.save(page)

        let reopened = LibraryStore(root: root)
        XCTAssertEqual(reopened.pages.count, 1)
        XCTAssertEqual(reopened.pages.first, page)
    }

    func testRetrySaveWithSameIDDoesNotDuplicate() throws {
        let (store, root) = temporaryStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let draftID = UUID()
        let first = StoryAssembler.makePage(
            id: draftID, media: [], transcript: "First try.",
            followUpQuestion: nil, followUpAnswer: "", audioFileNames: ["voice.m4a"]
        )
        let retry = StoryAssembler.makePage(
            id: draftID, media: [], transcript: "First try.",
            followUpQuestion: nil, followUpAnswer: "", audioFileNames: ["voice.m4a"]
        )
        try store.save(first)
        try store.save(retry)

        XCTAssertEqual(store.pages.count, 1)
        XCTAssertEqual(store.pages.first?.audioFileNames, ["voice.m4a"])

        let reopened = LibraryStore(root: root)
        XCTAssertEqual(reopened.pages.count, 1)
    }

    func testEditedTextPersists() throws {
        let (store, root) = temporaryStore()
        defer { try? FileManager.default.removeItem(at: root) }

        let page = StoryAssembler.makePage(
            id: UUID(), media: [], transcript: "Draft words.",
            followUpQuestion: nil, followUpAnswer: "", audioFileNames: []
        )
        try store.save(page)
        try store.updateEditedText(pageID: page.id, text: "Final words.")

        let reopened = LibraryStore(root: root)
        XCTAssertEqual(reopened.pages.first?.displayText, "Final words.")
    }

    // MARK: - Follow-up guardrail

    func testGuardRejectsInventedScene() {
        XCTAssertFalse(FollowUpGuard.isSafe(
            question: "What did the morning light look like through the kitchen window?",
            sourceText: "We had breakfast together."
        ))
    }

    func testGuardRejectsFlippedNegation() {
        XCTAssertFalse(FollowUpGuard.isSafe(
            question: "Why did everyone laugh?",
            sourceText: "Dad did not laugh; he just flipped the toast over."
        ))
    }

    func testGuardAcceptsSafeQuestion() {
        XCTAssertTrue(FollowUpGuard.isSafe(
            question: "What happened instead?",
            sourceText: "Dad did not laugh; he just flipped the toast over."
        ))
    }

    func testGuardRejectsStatementAndDoubleQuestion() {
        XCTAssertFalse(FollowUpGuard.isSafe(
            question: "That sounds lovely.",
            sourceText: "We walked home."
        ))
        XCTAssertFalse(FollowUpGuard.isSafe(
            question: "Where were you? Who was there?",
            sourceText: "We walked home."
        ))
    }

    func testLocalFollowUpRespectsNegation() {
        let question = LocalFollowUp.question(for: "Dad did not laugh at all.")
        XCTAssertEqual(question, "What happened instead?")
        XCTAssertTrue(FollowUpGuard.isSafe(
            question: question,
            sourceText: "Dad did not laugh at all."
        ))
    }

    func testLocalFollowUpAnswersInChinese() {
        let question = LocalFollowUp.question(for: "奶奶教我做番茄鸡蛋面。")
        XCTAssertTrue(question.hasSuffix("？"))
    }
}
