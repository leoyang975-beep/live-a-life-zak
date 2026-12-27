import AVFoundation
import Foundation
import Speech

/// On-device transcription of a saved voice take.
/// If transcription fails or is denied, the original voice is still
/// kept and the page can still be made — the user just types instead.
enum SpeechService {
    static func transcribe(url: URL) async -> String? {
        let authorized = await requestAuthorization()
        guard authorized else { return nil }

        let recognizer = SFSpeechRecognizer(locale: Locale.current)
            ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        guard let recognizer, recognizer.isAvailable else { return nil }

        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        return await withCheckedContinuation { continuation in
            let box = ResumeBox()
            recognizer.recognitionTask(with: request) { result, error in
                if let result, result.isFinal {
                    box.resume(continuation, with: result.bestTranscription.formattedString)
                } else if error != nil {
                    box.resume(continuation, with: nil)
                }
            }
        }
    }

    private static func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }
}

/// Guarantees a continuation is resumed exactly once.
private final class ResumeBox {
    private let lock = NSLock()
    private var done = false

    func resume(_ continuation: CheckedContinuation<String?, Never>, with value: String?) {
        lock.lock()
        defer { lock.unlock() }
        guard !done else { return }
        done = true
        continuation.resume(returning: value)
    }
}

/// Reads the follow-up question aloud, like a friend asking.
/// Always mutable from the compose screen.
@MainActor
final class PromptSpeaker: NSObject, ObservableObject {
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String) {
        stop()
        let utterance = AVSpeechUtterance(string: text)
        let isChinese = text.unicodeScalars.contains { $0.value >= 0x4E00 && $0.value <= 0x9FFF }
        utterance.voice = AVSpeechSynthesisVoice(language: isChinese ? "zh-CN" : "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        synthesizer.speak(utterance)
    }

    func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }
}

extension PromptSpeaker: AVSpeechSynthesizerDelegate {}
