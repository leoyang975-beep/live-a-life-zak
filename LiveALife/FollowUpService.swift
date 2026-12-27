import Foundation

enum FollowUpSource {
    case deepSeek
    case local

    var label: String {
        switch self {
        case .deepSeek: return "Asked by DeepSeek · your words only, no photos or voice sent"
        case .local: return "A gentle prompt · made on this iPhone"
        }
    }
}

struct FollowUpResult {
    var question: String
    var source: FollowUpSource
}

/// Truthfulness guardrail. A follow-up question must never invent a
/// scene, an emotion, or flip a negation into its opposite.
/// Anything that fails falls back to a safe local prompt.
enum FollowUpGuard {
    /// Words that describe a scene or feeling. If a question uses one
    /// that the user never said, it is inventing facts.
    static let inventedWords = [
        "kitchen", "window", "stood", "standing", "watching", "smiled",
        "laughed", "happy", "lonely", "cried", "crying", "beautiful",
        "sunset", "morning light", "warm", "cozy", "peaceful"
    ]

    /// Phrases that flip a negation ("Dad did not laugh" -> laughter).
    static let flippedPhrases = [
        "everyone laughed", "did you laugh", "why did you laugh",
        "how happy", "why were you happy", "made you smile"
    ]

    static func isSafe(question: String, sourceText: String) -> Bool {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowerQ = q.lowercased()
        let lowerSource = sourceText.lowercased()

        guard q.hasSuffix("?") || q.hasSuffix("？") else { return false }
        guard q.count <= 160 else { return false }
        let questionMarks = q.filter { $0 == "?" || $0 == "？" }.count
        guard questionMarks == 1 else { return false }

        for word in inventedWords where lowerQ.contains(word) && !lowerSource.contains(word) {
            return false
        }

        let sourceHasNegation = [" not ", "n't", " never ", " no ", "没有", "不", "没"]
            .contains { lowerSource.contains($0) }
        if sourceHasNegation {
            for phrase in flippedPhrases where lowerQ.contains(phrase) {
                return false
            }
            // General flip check: if the source negates a verb
            // ("did not laugh", "never cried") and the question uses
            // that same verb positively, it flips the negation.
            let questionNegated = [" not ", "n't", " never ", "没有", "没"]
                .contains { lowerQ.contains($0) }
            if !questionNegated {
                for verb in negatedVerbs(in: lowerSource) {
                    let stem = String(verb.prefix(max(4, verb.count - 2)))
                    if lowerQ.contains(stem) {
                        return false
                    }
                }
            }
        }
        return true
    }

    /// Verbs the source explicitly negated: the word right after
    /// "not" / "n't" / "never" ("did not laugh" -> "laugh").
    static func negatedVerbs(in lowerSource: String) -> [String] {
        let words = lowerSource
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        var verbs: [String] = []
        for (index, word) in words.enumerated() {
            let isNegator = word == "not" || word == "never" || word.hasSuffix("n")
                && index + 1 < words.count && words[index + 1] == "t"
            if isNegator {
                let verbIndex = word == "not" || word == "never" ? index + 1 : index + 2
                if verbIndex < words.count {
                    verbs.append(words[verbIndex])
                }
            }
        }
        return verbs
    }
}

/// Safe on-device prompts. They ask about what the user already said
/// without asserting anything new.
enum LocalFollowUp {
    static func question(for text: String) -> String {
        let isChinese = text.unicodeScalars.contains { $0.value >= 0x4E00 && $0.value <= 0x9FFF }
        let lower = text.lowercased()

        let hasNegation = [" not ", "n't", " never ", "没有", "没"].contains { lower.contains($0) }
        if hasNegation {
            return isChinese ? "那后来实际发生了什么？" : "What happened instead?"
        }

        let peopleWords = ["mom", "dad", "mother", "father", "friend", "sister",
                           "brother", "grandma", "grandpa", "wife", "husband",
                           "妈妈", "爸爸", "朋友", "奶奶", "爷爷", "姐姐", "哥哥"]
        if peopleWords.contains(where: { lower.contains($0) }) {
            return isChinese
                ? "和他们在一起的那个瞬间，你最记得什么？"
                : "What do you remember most about being with them then?"
        }

        let defaultsEN = [
            "What part of that stays with you most?",
            "What do you remember right before that?",
            "If you could keep one detail from that moment, what would it be?"
        ]
        let defaultsZH = [
            "那个瞬间里，最留在你心里的是什么？",
            "在那之前，你还记得什么？",
            "如果只能留下一个细节，你会留什么？"
        ]
        let pool = isChinese ? defaultsZH : defaultsEN
        return pool[abs(text.count) % pool.count]
    }
}

/// Optional DeepSeek Flash follow-up. Only the transcript text is sent,
/// only with explicit consent, only with the user's own key.
enum DeepSeekClient {
    static let model = "deepseek-flash"
    static let endpoint = URL(string: "https://api.deepseek.com/chat/completions")!

    static let systemPrompt = """
    You ask exactly one short, warm follow-up question about what the user just said, \
    like a friend listening. Rules: use only facts the user stated; never invent a scene, \
    place, person, emotion, or detail; never flip a negation or a correction; \
    reply in the same language as the user; output only the question, nothing else.
    """

    static func question(for transcript: String, apiKey: String) async throws -> String {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": transcript]
            ],
            "max_tokens": 120,
            "temperature": 0.7
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String
        else {
            throw URLError(.cannotParseResponse)
        }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum FollowUpService {
    /// DeepSeek when consented and keyed, local prompt otherwise.
    /// Never pretends a local prompt came from AI.
    static func makeQuestion(transcript: String) async -> FollowUpResult {
        let consent = UserDefaults.standard.bool(forKey: "deepSeekConsent")
        if consent, let key = KeychainStore.read(), !key.isEmpty {
            if let question = try? await DeepSeekClient.question(for: transcript, apiKey: key),
               FollowUpGuard.isSafe(question: question, sourceText: transcript) {
                return FollowUpResult(question: question, source: .deepSeek)
            }
        }
        return FollowUpResult(question: LocalFollowUp.question(for: transcript), source: .local)
    }
}
