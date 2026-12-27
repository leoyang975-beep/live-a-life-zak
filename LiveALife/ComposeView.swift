import CoreTransferable
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// A picked video, copied out of the photo library.
struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            let copy = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(UUID().uuidString).\(received.file.pathExtension)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedMovie(url: copy)
        }
    }
}

/// The whole product on one screen, in order:
/// pick moments -> talk -> one question -> make the page.
struct ComposeView: View {
    @EnvironmentObject private var store: LibraryStore
    @Environment(\.dismiss) private var dismiss
    let onSaved: (UUID) -> Void

    /// Fixed for this draft: retrying a failed save reuses it,
    /// so a page can never be duplicated.
    @State private var draftID = UUID()
    @State private var media: [MediaItem] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isImporting = false

    @State private var transcript = ""
    @State private var answer = ""
    @State private var audioFileNames: [String] = []

    @State private var followUp: FollowUpResult?
    @State private var isAsking = false
    @State private var isTranscribing = false
    @State private var recordingForAnswer = false

    @State private var isSaving = false
    @State private var saveError: String?
    @State private var madePage = false

    @AppStorage("voicePrompts") private var voicePrompts = true
    @StateObject private var recorder = AudioRecorder()
    @StateObject private var speaker = PromptSpeaker()

    private var canMakePage: Bool {
        !media.isEmpty
            && (!transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !audioFileNames.isEmpty)
            && !recorder.isRecording
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.paper.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        title
                        mediaSection
                        talkSection
                        if let followUp {
                            followUpSection(followUp)
                        }
                        if let saveError {
                            Text(saveError)
                                .font(.subheadline)
                                .foregroundStyle(Color.clayDeep)
                        }
                        Spacer(minLength: 90)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                }
            }
            .safeAreaInset(edge: .bottom) { bottomBar }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        speaker.stop()
                        if recorder.isRecording { _ = recorder.stop() }
                        dismiss()
                    }
                    .foregroundStyle(Color.inkSoft)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        voicePrompts.toggle()
                        if !voicePrompts { speaker.stop() }
                    } label: {
                        Image(systemName: voicePrompts ? "speaker.wave.2" : "speaker.slash")
                            .foregroundStyle(Color.inkSoft)
                    }
                    .accessibilityLabel(voicePrompts ? "Mute spoken questions" : "Unmute spoken questions")
                }
            }
            .onChange(of: pickerItems) { _, items in
                guard !items.isEmpty else { return }
                Task { await importPicked(items) }
            }
            .onDisappear { speaker.stop() }
        }
        .preferredColorScheme(.light)
    }

    // MARK: - Sections

    private var title: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("A NEW PAGE")
                .font(.caption.weight(.semibold))
                .tracking(3)
                .foregroundStyle(Color.clay)
            Text(media.isEmpty ? "Choose the moments." : "Now, tell it like it was.")
                .font(.serif(.title, weight: .semibold))
                .foregroundStyle(Color.ink)
                .animation(.easeInOut(duration: 0.3), value: media.isEmpty)
        }
    }

    private var mediaSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if media.isEmpty {
                PhotosPicker(
                    selection: $pickerItems,
                    maxSelectionCount: 9,
                    matching: .any(of: [.images, .videos])
                ) {
                    VStack(spacing: 12) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 34))
                            .foregroundStyle(Color.clay)
                        Text("Choose photos & videos")
                            .font(.headline)
                            .foregroundStyle(Color.ink)
                        Text("Up to 9. The order you pick is the order in your book.")
                            .font(.subheadline)
                            .foregroundStyle(Color.inkSoft)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 38)
                    .background(Color.paperCard, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(Color.hairline, style: StrokeStyle(lineWidth: 1, dash: [6, 5]))
                    )
                }
                .accessibilityLabel("Choose up to 9 photos and videos")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(media.enumerated()), id: \.element.id) { index, item in
                            ZStack(alignment: .topTrailing) {
                                MediaView(item: item)
                                    .frame(width: 148, height: 188)
                                Text("\(index + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(6)
                                    .background(Circle().fill(Color.ink.opacity(0.55)))
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                                    .padding(8)
                                Button {
                                    withAnimation(.spring(duration: 0.35)) {
                                        media.removeAll { $0.id == item.id }
                                    }
                                    Haptics.tap()
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.title3)
                                        .foregroundStyle(.white)
                                        .shadow(radius: 4)
                                }
                                .padding(8)
                                .accessibilityLabel("Remove moment \(index + 1)")
                            }
                            .transition(.scale(scale: 0.9).combined(with: .opacity))
                        }

                        if media.count < 9 {
                            PhotosPicker(
                                selection: $pickerItems,
                                maxSelectionCount: 9 - media.count,
                                matching: .any(of: [.images, .videos])
                            ) {
                                VStack(spacing: 8) {
                                    Image(systemName: "plus")
                                        .font(.title2.weight(.medium))
                                    Text("Add")
                                        .font(.subheadline.weight(.medium))
                                }
                                .foregroundStyle(Color.inkSoft)
                                .frame(width: 92, height: 188)
                                .background(Color.paperCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(Color.hairline)
                                )
                            }
                            .accessibilityLabel("Add more moments")
                        }
                    }
                    .padding(.vertical, 2)
                }
                if isImporting {
                    Label("Bringing your moments in…", systemImage: "hourglass")
                        .font(.subheadline)
                        .foregroundStyle(Color.inkSoft)
                }
            }
        }
    }

    private var talkSection: some View {
        VStack(spacing: 18) {
            if recorder.isRecording && !recordingForAnswer {
                recordingUI
            } else if followUp == nil {
                recordButton(forAnswer: false, label: transcript.isEmpty ? "Tap to talk" : "Add more")
            }

            if isTranscribing {
                Label("Listening back to your words…", systemImage: "waveform")
                    .font(.subheadline)
                    .foregroundStyle(Color.inkSoft)
            }

            if let error = recorder.errorMessage {
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(Color.clayDeep)
                    .multilineTextAlignment(.center)
            }

            editor(
                text: $transcript,
                placeholder: "Or type it here, in your own words…",
                label: "Your words"
            )

            if followUp == nil && !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !recorder.isRecording {
                Button {
                    Task { await askFollowUp() }
                } label: {
                    if isAsking {
                        Label("Thinking of one good question…", systemImage: "ellipsis.bubble")
                    } else {
                        Label("Ask me one question", systemImage: "bubble.left")
                    }
                }
                .font(.headline)
                .foregroundStyle(Color.clayDeep)
                .disabled(isAsking)
            }
        }
    }

    private func followUpSection(_ result: FollowUpResult) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Rectangle().fill(Color.hairline).frame(height: 1)
            Text(result.question)
                .font(.serif(.title3, weight: .medium))
                .foregroundStyle(Color.ink)
                .lineSpacing(4)
            Text(result.source.label)
                .font(.caption)
                .foregroundStyle(Color.inkSoft)

            if recorder.isRecording && recordingForAnswer {
                recordingUI
            } else {
                recordButton(forAnswer: true, label: answer.isEmpty ? "Answer by voice" : "Add more")
                    .frame(maxWidth: .infinity)
            }

            editor(
                text: $answer,
                placeholder: "Or type your answer…",
                label: "Your answer"
            )
        }
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }

    private var recordingUI: some View {
        VStack(spacing: 14) {
            WaveformView(levels: recorder.levels, active: true)
            Text(timeString(recorder.elapsed))
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(Color.ink)
            Text("Recording your voice — it stays on this iPhone.")
                .font(.subheadline)
                .foregroundStyle(Color.inkSoft)
            Button {
                Task { await stopRecording() }
            } label: {
                Label("Done talking", systemImage: "stop.circle.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityLabel("Stop recording")
        }
        .transition(.opacity)
    }

    private func recordButton(forAnswer: Bool, label: String) -> some View {
        Button {
            Task { await startRecording(forAnswer: forAnswer) }
        } label: {
            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color.clay)
                        .frame(width: 84, height: 84)
                        .shadow(color: Color.clay.opacity(0.35), radius: 16, y: 6)
                    Image(systemName: "mic.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(.white)
                }
                Text(label)
                    .font(.headline)
                    .foregroundStyle(Color.ink)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func editor(text: Binding<String>, placeholder: String, label: String) -> some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: text)
                .font(.serif(.body))
                .foregroundStyle(Color.ink)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 96)
                .padding(10)
                .accessibilityLabel(label)
            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .font(.serif(.body))
                    .foregroundStyle(Color.inkSoft.opacity(0.7))
                    .padding(.horizontal, 15)
                    .padding(.vertical, 18)
                    .allowsHitTesting(false)
            }
        }
        .background(Color.paperCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.hairline)
        )
    }

    private var bottomBar: some View {
        VStack(spacing: 6) {
            Button {
                Task { await makePage() }
            } label: {
                if madePage {
                    Label("Page made", systemImage: "checkmark")
                } else if isSaving {
                    Label("Making your page…", systemImage: "book.pages")
                } else {
                    Label(saveError == nil ? "Make my page" : "Try saving again", systemImage: "book.pages")
                }
            }
            .buttonStyle(PrimaryButtonStyle(enabled: canMakePage && !isSaving))
            .disabled(!canMakePage || isSaving || madePage)
            .accessibilityLabel("Make my page")

            if media.isEmpty {
                Text("Start with a few moments.")
                    .font(.caption)
                    .foregroundStyle(Color.inkSoft)
            } else if transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && audioFileNames.isEmpty {
                Text("Say or type a few words, then make the page.")
                    .font(.caption)
                    .foregroundStyle(Color.inkSoft)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 10)
        .background(Color.paper.opacity(0.92))
    }

    // MARK: - Actions

    private func importPicked(_ items: [PhotosPickerItem]) async {
        isImporting = true
        defer {
            isImporting = false
            pickerItems = []
        }
        for item in items where media.count < 9 {
            let isVideo = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
            do {
                if isVideo, let movie = try await item.loadTransferable(type: PickedMovie.self) {
                    let imported = try store.importMediaFile(at: movie.url, kind: .video)
                    withAnimation(.spring(duration: 0.4)) { media.append(imported) }
                } else if let data = try await item.loadTransferable(type: Data.self) {
                    let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                    let imported = try store.importMedia(data: data, fileExtension: ext, kind: .photo)
                    withAnimation(.spring(duration: 0.4)) { media.append(imported) }
                }
            } catch {
                saveError = "One moment could not be brought in. The others are safe."
            }
        }
        if !media.isEmpty { Haptics.tap() }
    }

    private func startRecording(forAnswer: Bool) async {
        speaker.stop()
        recordingForAnswer = forAnswer
        let destination = store.newAudioDestination()
        if await recorder.start(to: destination.url, fileName: destination.fileName) {
            Haptics.recordStart()
        }
    }

    private func stopRecording() async {
        guard let take = recorder.stop() else { return }
        Haptics.tap()
        audioFileNames.append(take.fileName)
        isTranscribing = true
        let text = await SpeechService.transcribe(url: take.url)
        isTranscribing = false
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            // Voice is kept even when words could not be heard.
            if recordingForAnswer {
                if answer.isEmpty { answer = "" }
            }
            return
        }
        if recordingForAnswer {
            answer = answer.isEmpty ? text : answer + " " + text
        } else {
            transcript = transcript.isEmpty ? text : transcript + " " + text
        }
    }

    private func askFollowUp() async {
        isAsking = true
        let result = await FollowUpService.makeQuestion(transcript: transcript)
        isAsking = false
        withAnimation(.easeInOut(duration: 0.4)) {
            followUp = result
        }
        if voicePrompts {
            speaker.speak(result.question)
        }
    }

    private func makePage() async {
        guard canMakePage, !isSaving else { return }
        isSaving = true
        saveError = nil
        speaker.stop()
        let page = StoryAssembler.makePage(
            id: draftID,
            media: media,
            transcript: transcript,
            followUpQuestion: followUp?.question,
            followUpAnswer: answer,
            audioFileNames: audioFileNames
        )
        do {
            try store.save(page)
            madePage = true
            Haptics.pageMade()
            try? await Task.sleep(nanoseconds: 650_000_000)
            onSaved(page.id)
        } catch {
            // Same draft id on retry: no duplicate page, no lost voice.
            saveError = "Your page could not be saved yet. Your moments, words, and voice are still here — try again."
        }
        isSaving = false
    }

    private func timeString(_ interval: TimeInterval) -> String {
        let total = Int(interval)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
