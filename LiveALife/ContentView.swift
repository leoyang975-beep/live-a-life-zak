import SwiftUI

/// Home is the book itself: a declaration, then your pages.
/// One main action — begin a new page.
struct ContentView: View {
    @EnvironmentObject private var store: LibraryStore
    @State private var path: [UUID] = []
    @State private var showCompose = false
    @State private var showKey = false

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Color.paper.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        header
                        if store.pages.isEmpty {
                            emptyState
                        } else {
                            shelf
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 18)
                    .padding(.bottom, 120)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    Haptics.tap()
                    showCompose = true
                } label: {
                    Label("Begin a page", systemImage: "plus")
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, 24)
                .padding(.bottom, 10)
                .accessibilityLabel("Begin a new page")
            }
            .navigationDestination(for: UUID.self) { pageID in
                ReaderView(pageID: pageID)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showKey = true
                    } label: {
                        Image(systemName: "key")
                            .foregroundStyle(Color.inkSoft)
                    }
                    .accessibilityLabel("Follow-up question settings")
                }
            }
            .fullScreenCover(isPresented: $showCompose) {
                ComposeView { savedID in
                    showCompose = false
                    // Let the cover dismiss, then open the new page.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                        path = [savedID]
                    }
                }
                .environmentObject(store)
            }
            .sheet(isPresented: $showKey) {
                APIKeyView()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("LIVE A LIFE!")
                .font(.caption.weight(.semibold))
                .tracking(3)
                .foregroundStyle(Color.clay)
            Text("I was here.\nI lived.")
                .font(.serif(.largeTitle, weight: .semibold))
                .foregroundStyle(Color.ink)
                .lineSpacing(2)
            Text("Pick a few moments. Say a few words.\nThey become a page of your book.")
                .font(.subheadline)
                .foregroundStyle(Color.inkSoft)
                .lineSpacing(4)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            Rectangle()
                .fill(Color.hairline)
                .frame(height: 1)
            Text("Your book is waiting for its first page.")
                .font(.serif(.title3))
                .foregroundStyle(Color.ink)
            Text("Photos stay on this iPhone. Your voice stays on this iPhone. Only the story is yours to keep.")
                .font(.subheadline)
                .foregroundStyle(Color.inkSoft)
                .lineSpacing(4)
        }
        .padding(.top, 12)
    }

    private var shelf: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("MY BOOK")
                .font(.caption.weight(.semibold))
                .tracking(3)
                .foregroundStyle(Color.inkSoft)

            ForEach(store.pages) { page in
                Button {
                    Haptics.tap()
                    path = [page.id]
                } label: {
                    HStack(spacing: 16) {
                        if let first = page.media.first {
                            MediaView(item: first, cornerRadius: 12)
                                .frame(width: 72, height: 88)
                        } else {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.ink.opacity(0.06))
                                .frame(width: 72, height: 88)
                                .overlay(
                                    Image(systemName: "waveform")
                                        .foregroundStyle(Color.clay)
                                )
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text(page.createdAt, format: .dateTime.month(.wide).day().year())
                                .font(.caption.weight(.semibold))
                                .tracking(1.5)
                                .foregroundStyle(Color.clay)
                            Text(page.firstLine)
                                .font(.serif(.body))
                                .foregroundStyle(Color.ink)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                            if !page.audioFileNames.isEmpty {
                                Label("Your voice", systemImage: "waveform")
                                    .font(.caption)
                                    .foregroundStyle(Color.inkSoft)
                            }
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.inkSoft.opacity(0.6))
                    }
                    .padding(14)
                    .background(Color.paperCard, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Color.hairline)
                    )
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button(role: .destructive) {
                        store.delete(page)
                    } label: {
                        Label("Delete page", systemImage: "trash")
                    }
                }
            }
        }
    }
}
