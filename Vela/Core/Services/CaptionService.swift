import Foundation

public final class CaptionService {
    public static let shared = CaptionService()
    private let http = HTTPClient.shared

    private init() {}

    public func fetchCues(from track: CaptionTrack) async throws -> [CaptionCue] {
        var components = URLComponents(url: track.baseURL, resolvingAgainstBaseURL: false)
        var items = components?.queryItems ?? []
        items.removeAll { $0.name == "fmt" }
        items.append(URLQueryItem(name: "fmt", value: "json3"))
        components?.queryItems = items
        let url = components?.url ?? track.baseURL

        let raw = try await http.getText(url: url)
        if let data = raw.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let events = json["events"] as? [[String: Any]] {
            var cues: [CaptionCue] = []
            for (idx, ev) in events.enumerated() {
                let startMs = J.double(ev["tStartMs"]) ?? 0
                let durMs = J.double(ev["dDurationMs"]) ?? 2500
                guard let segs = ev["segs"] as? [[String: Any]] else { continue }
                let text = segs.compactMap { $0["utf8"] as? String }.joined()
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    cues.append(CaptionCue(id: idx, start: startMs / 1000.0, end: (startMs + durMs) / 1000.0, text: text))
                }
            }
            if !cues.isEmpty { return cues }
        }
        return parseVTTOrXML(raw)
    }

    public func fetchRawVTT(from track: CaptionTrack) async throws -> String {
        var components = URLComponents(url: track.baseURL, resolvingAgainstBaseURL: false)
        var items = components?.queryItems ?? []
        items.removeAll { $0.name == "fmt" }
        items.append(URLQueryItem(name: "fmt", value: "vtt"))
        components?.queryItems = items
        let url = components?.url ?? track.baseURL
        return try await http.getText(url: url)
    }

    public func parseVTTOrXML(_ raw: String) -> [CaptionCue] {
        var cues: [CaptionCue] = []
        let blocks = raw.components(separatedBy: "\n\n")
        var idx = 0
        for block in blocks {
            let lines = block.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
            guard let timeLineIdx = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
            let pair = lines[timeLineIdx].components(separatedBy: "-->")
            guard pair.count == 2 else { continue }
            let start = parseVTTTimestamp(pair[0])
            let end = parseVTTTimestamp(pair[1].components(separatedBy: " ").first ?? "")
            let text = lines[(timeLineIdx + 1)...].joined(separator: " ")
                .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                cues.append(CaptionCue(id: idx, start: start, end: max(end, start + 1), text: text))
                idx += 1
            }
        }
        if !cues.isEmpty { return cues }

        // Fallback XML <text start=".." dur="..">
        let pattern = #"<text[^>]*start="([^"]+)"(?:[^>]*dur="([^"]+)")?[^>]*>(.*?)</text>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return [] }
        let nsRange = NSRange(raw.startIndex..., in: raw)
        for match in regex.matches(in: raw, range: nsRange) {
            let start = Range(match.range(at: 1), in: raw).flatMap { Double(raw[$0]) } ?? 0
            let dur = Range(match.range(at: 2), in: raw).flatMap { Double(raw[$0]) } ?? 2.5
            guard let textRange = Range(match.range(at: 3), in: raw) else { continue }
            let decoded = String(raw[textRange])
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&#39;", with: "'")
                .replacingOccurrences(of: "&quot;", with: "\"")
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !decoded.isEmpty {
                cues.append(CaptionCue(id: idx, start: start, end: start + dur, text: decoded))
                idx += 1
            }
        }
        return cues
    }

    private func parseVTTTimestamp(_ ts: String) -> Double {
        let cleaned = ts.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let parts = cleaned.split(separator: ":").compactMap { Double($0) }
        if parts.count == 3 { return parts[0] * 3600 + parts[1] * 60 + parts[2] }
        if parts.count == 2 { return parts[0] * 60 + parts[1] }
        return parts.first ?? 0
    }
}
