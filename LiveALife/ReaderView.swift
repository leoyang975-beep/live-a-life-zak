import SwiftUI

/// One page of the book: moments full-bleed, your words below,
/// your voice one tap away.
struct ReaderView: View {
    @EnvironmentObject private var store: LibraryStore
    let pageID: UUID

    @State private var mediaIndex = 0
    @State private var showEditor = false
    @State private var draftText = ""
    @StateObject private var player = VoicePlayer()

    private var page: StoryPage? { store.page(id: pageID) }

    var body: some View {
        ZStack {
            Color.paper.ignoresSafeArea()
            if let page {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        mediaCarousel(page)
                        VStack(alignment: .leading, spacing: 16) {
                            Text(page.createdAt, format: .dateTime.weekday(.wide).month(.wide).day().year())
                                .font(.caption.weight(.semibold))
                                .tracking(2)
                                .foregroundStyle(Color.clay)

                            if let question = page.followUpQuestion, !page.followUpAnswer.isEmpty {
                                Text(question)
                                    .font(.serif(.subheadline))
                                    .italic()
                                    .foregroundStyle(Color.inkSoft)
                            }

                            Text(page.displayText.isEmpty ? "A moment kept, even without words." : page.displayText)
                                .font(.serif(.title3))
                                .foregroundStyle(Color.ink)
                                .lineSpacing(7)
                                .textSelection(.enabled)

                            if !page.audioFileNames.isEmpty {
                                voiceButton(page)
                            }

                            Button {
                                draftText = page.displayText
                                showEditor = true
                            } label: {
                                Label("Edit my words", systemImage: "pencil")
                            }
                            .buttonStyle(QuietButtonStyle())
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 40)
                    }
                }
            } else {
                Text("This page could not be found.")
                    .font(.serif(.body))
                    .foregroundStyle(Color.inkSoft)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { player.stop() }
        .sheet(isPresented: $showEditor) {
            editorSheet
        }
    }

    private func mediaCarousel(_ page: StoryPage) -> some View {
        Group {
            if page.media.isEmpty {
                ZStack {
                    Color.ink.opacity(0.05)
                    Image(systemName: "waveform")
                        .font(.system(size: 44))
                        .foregroundStyle(Color.clay)
                }
                .frame(height: 320)
            } else {
                TabView(selection: $mediaIndex) {
                    ForEach(Array(page.media.enumerated()), id: \.element.id) { index, item in
                        MediaView(item: item, cornerRadius: 0)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: page.media.count > 1 ? .always : .never))
                .frame(height: 460)
            }
        }
    }

    private func voiceButton(_ page: StoryPage) -> some View {
        Button {
            Haptics.tap()
            player.toggle(urls: page.audioFileNames.map { store.audioURL(fileName: $0) })
        } label: {
            HStack(spacing: 12) {
                Image(systemName: player.isPlaying ? "stop.circle.fill" : "play.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Color.clay)
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.isPlaying ? "Playing your voice…" : "Hear your voice")
                        .font(.headline)
                        .foregroundStyle(Color.ink)
                    Text("The original recording, kept on this iPhone.")
                        .font(.caption)
                        .foregroundStyle(Color.inkSoft)
                }
                Spacer()
            }
            .padding(16)
            .background(Color.paperCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.hairline)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(player.isPlaying ? "Stop your voice" : "Play your original voice")
    }

    private var editorSheet: some View {
        NavigationStack {
            ZStack {
                Color.paper.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 14) {
                    Text("Your words, your way. Edits are never overwritten.")
                        .font(.subheadline)
                        .foregroundStyle(Color.inkSoft)
                    TextEditor(text: $draftText)
                        .font(.serif(.body))
                        .foregroundStyle(Color.ink)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .background(Color.paperCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color.hairline)
                        )
                }
                .padding(24)
            }
            .navigationTitle("Edit my words")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showEditor = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        try? store.updateEditedText(pageID: pageID, text: draftText)
                        Haptics.tap()
                        showEditor = false
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.light)
    }
}
