import Foundation

public enum AISummaryError: LocalizedError {
    case missingAPIKey
    case invalidResponse
    case apiError(String)

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Add your free Gemini API key in Settings → Enhancements → AI Video Summaries."
        case .invalidResponse:
            return "Could not parse the summary response from Gemini."
        case .apiError(let msg):
            return msg
        }
    }
}

public final class AISummaryService {
    public static let shared = AISummaryService()
    private let http = HTTPClient.shared

    private init() {}

    public func summarize(detail: VideoDetail, cues: [CaptionCue]) async throws -> AISummaryResult {
        let apiKey = AppSettings.shared.geminiAPIKey
        guard !apiKey.isEmpty else { throw AISummaryError.missingAPIKey }
        let model = AppSettings.shared.geminiModel.isEmpty ? "gemini-2.0-flash" : AppSettings.shared.geminiModel

        let transcriptText: String
        if !cues.isEmpty {
            transcriptText = cues.prefix(400).map { "[\(Formatters.duration($0.start))] \($0.text)" }.joined(separator: "\n")
        } else {
            transcriptText = String(detail.description.prefix(6000))
        }

        let prompt = """
        Summarize the following YouTube video clearly and concisely. Return STRICT JSON only with keys:
        - "summary": a crisp 2-3 sentence overview
        - "keyPoints": an array of 4-6 concise bullet takeaways (strings)
        - "chapters": an array of up to 6 timeline highlights like "0:00 - Topic" (strings)

        Video Title: \(detail.title)
        Channel: \(detail.channelName)
        Duration: \(Formatters.duration(detail.durationSeconds))
        Content:
        \(transcriptText)
        """

        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(apiKey)") else {
            throw AISummaryError.invalidResponse
        }

        let body: [String: Any] = [
            "contents": [
                ["parts": [["text": prompt]]]
            ],
            "generationConfig": [
                "temperature": 0.3,
                "responseMimeType": "application/json"
            ]
        ]

        let response = try await http.postJSON(url: url, body: body)
        if let errMsg = J.string(J.at(response, "error", "message")) {
            throw AISummaryError.apiError(errMsg)
        }
        guard let text = J.string(J.at(response, "candidates", "0", "content", "parts", "0", "text")) else {
            throw AISummaryError.invalidResponse
        }

        let cleaned = text
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let data = cleaned.data(using: .utf8),
           let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let summary = J.string(parsed["summary"]) ?? cleaned
            let points = (parsed["keyPoints"] as? [String]) ?? []
            let chapters = (parsed["chapters"] as? [String]) ?? []
            return AISummaryResult(videoId: detail.id, summary: summary, keyPoints: points, chapters: chapters, modelName: model)
        }

        return AISummaryResult(videoId: detail.id, summary: cleaned, keyPoints: [], chapters: [], modelName: model)
    }
}
