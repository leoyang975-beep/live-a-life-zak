import AVFoundation
import Foundation

/// Records the user's original voice straight into the library.
/// The file exists before any page save is attempted, so a failure
/// downstream can never lose the recording.
@MainActor
final class AudioRecorder: NSObject, ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var elapsed: TimeInterval = 0
    /// Recent input levels (0...1) for the breathing waveform.
    @Published private(set) var levels: [CGFloat] = []
    @Published var errorMessage: String?

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var currentURL: URL?
    private(set) var currentFileName: String?

    func start(to url: URL, fileName: String) async -> Bool {
        errorMessage = nil
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else {
            errorMessage = "Microphone is off for this app. You can type below instead, or allow it in Settings."
            return false
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)

            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
            let newRecorder = try AVAudioRecorder(url: url, settings: settings)
            newRecorder.isMeteringEnabled = true
            newRecorder.delegate = self
            guard newRecorder.record() else {
                errorMessage = "Recording could not start. Your words so far are safe — try again, or type below."
                return false
            }
            recorder = newRecorder
            currentURL = url
            currentFileName = fileName
            elapsed = 0
            levels = []
            isRecording = true
            startTimer()
            return true
        } catch {
            errorMessage = "Recording could not start. Your words so far are safe — try again, or type below."
            return false
        }
    }

    /// Stops and returns the saved take, if it has any audio in it.
    func stop() -> (url: URL, fileName: String)? {
        timer?.invalidate()
        timer = nil
        recorder?.stop()
        recorder = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])

        guard let url = currentURL, let name = currentFileName else { return nil }
        currentURL = nil
        currentFileName = nil
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue ?? 0
        guard size > 0 else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        return (url, name)
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        guard let recorder, isRecording else { return }
        recorder.updateMeters()
        elapsed = recorder.currentTime
        let power = recorder.averagePower(forChannel: 0) // -160...0 dB
        let normalized = max(0, min(1, (power + 50) / 50))
        levels.append(CGFloat(normalized))
        if levels.count > 42 { levels.removeFirst(levels.count - 42) }
    }
}

extension AudioRecorder: AVAudioRecorderDelegate {
    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        Task { @MainActor in
            self.errorMessage = "That recording hit a problem. Nothing else was lost — you can record again or type below."
            self.isRecording = false
        }
    }
}

/// Plays a page's original voice takes back to back.
@MainActor
final class VoicePlayer: NSObject, ObservableObject {
    @Published private(set) var isPlaying = false
    private var player: AVAudioPlayer?
    private var queue: [URL] = []

    func toggle(urls: [URL]) {
        if isPlaying {
            stop()
        } else {
            queue = urls
            playNext()
        }
    }

    func stop() {
        player?.stop()
        player = nil
        queue = []
        isPlaying = false
    }

    private func playNext() {
        guard !queue.isEmpty else {
            isPlaying = false
            player = nil
            return
        }
        let url = queue.removeFirst()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            player = try AVAudioPlayer(contentsOf: url)
            player?.delegate = self
            player?.play()
            isPlaying = true
        } catch {
            playNext()
        }
    }
}

extension VoicePlayer: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.playNext() }
    }
}
