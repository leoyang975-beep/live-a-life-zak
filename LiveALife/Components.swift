import AVFoundation
import AVKit
import SwiftUI

/// A photo, or a video with a poster frame and a play button.
struct MediaView: View {
    @EnvironmentObject private var store: LibraryStore
    let item: MediaItem
    var cornerRadius: CGFloat = 18

    @State private var image: UIImage?
    @State private var showPlayer = false

    var body: some View {
        ZStack {
            Color.ink.opacity(0.06)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            if item.kind == .video {
                Button {
                    Haptics.tap()
                    showPlayer = true
                } label: {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 54))
                        .foregroundStyle(.white.opacity(0.92))
                        .shadow(radius: 8)
                }
                .accessibilityLabel("Play video")
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: item.id) { await loadImage() }
        .fullScreenCover(isPresented: $showPlayer) {
            ZStack(alignment: .topTrailing) {
                Color.black.ignoresSafeArea()
                VideoPlayer(player: AVPlayer(url: store.url(for: item)))
                    .ignoresSafeArea()
                Button {
                    showPlayer = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title)
                        .foregroundStyle(.white.opacity(0.9))
                        .padding()
                }
                .accessibilityLabel("Close video")
            }
        }
    }

    private func loadImage() async {
        let url = store.url(for: item)
        let kind = item.kind
        let loaded = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            switch kind {
            case .photo:
                return UIImage(contentsOfFile: url.path)
            case .video:
                let asset = AVURLAsset(url: url)
                let generator = AVAssetImageGenerator(asset: asset)
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 1200, height: 1200)
                if let cgImage = try? generator.copyCGImage(at: .zero, actualTime: nil) {
                    return UIImage(cgImage: cgImage)
                }
                return nil
            }
        }.value
        image = loaded
    }
}

/// Breathing bars driven by the live microphone level.
struct WaveformView: View {
    let levels: [CGFloat]
    var active: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(0..<42, id: \.self) { index in
                let level = index < levels.count ? levels[index] : 0.06
                Capsule()
                    .fill(active ? Color.clay : Color.ink.opacity(0.18))
                    .frame(width: 3, height: 6 + level * 44)
            }
        }
        .frame(height: 54)
        .animation(.easeOut(duration: 0.08), value: levels.count)
        .accessibilityHidden(true)
    }
}

/// The one and only settings surface: the user's own DeepSeek key.
struct APIKeyView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var keyText: String = ""
    @State private var consent: Bool = UserDefaults.standard.bool(forKey: "deepSeekConsent")
    @State private var hasSavedKey: Bool = KeychainStore.read() != nil

    var body: some View {
        NavigationStack {
            ZStack {
                Color.paper.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("One question,\nasked well.")
                            .font(.serif(.title, weight: .semibold))
                            .foregroundStyle(Color.ink)

                        Text("With your own DeepSeek key, the app can ask one follow-up question about what you just said. Only your words as text are sent — never your photos, videos, or voice. Without a key, a gentle on-device prompt is used instead.")
                            .font(.subheadline)
                            .foregroundStyle(Color.inkSoft)
                            .lineSpacing(4)

                        SecureField(hasSavedKey ? "Key saved — paste to replace" : "DeepSeek API key", text: $keyText)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(14)
                            .background(Color.paperCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color.hairline)
                            )

                        Toggle(isOn: $consent) {
                            Text("Send my words (text only) to DeepSeek for one follow-up question")
                                .font(.subheadline)
                                .foregroundStyle(Color.ink)
                        }
                        .tint(Color.clay)

                        Button("Save") {
                            if !keyText.trimmingCharacters(in: .whitespaces).isEmpty {
                                KeychainStore.save(keyText.trimmingCharacters(in: .whitespaces))
                                hasSavedKey = true
                                keyText = ""
                            }
                            UserDefaults.standard.set(consent, forKey: "deepSeekConsent")
                            Haptics.tap()
                            dismiss()
                        }
                        .buttonStyle(PrimaryButtonStyle())

                        if hasSavedKey {
                            Button("Remove saved key", role: .destructive) {
                                KeychainStore.delete()
                                hasSavedKey = false
                                consent = false
                                UserDefaults.standard.set(false, forKey: "deepSeekConsent")
                            }
                            .buttonStyle(QuietButtonStyle())
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(24)
                }
            }
            .navigationTitle("Follow-up question")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.light)
    }
}
