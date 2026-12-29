import Foundation

public final class DeArrowService {
    public static let shared = DeArrowService()
    private let http = HTTPClient.shared
    private let cacheDir: URL
    private var memoryCache: [String: DeArrowBranding] = [:]

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        self.cacheDir = caches.appendingPathComponent("EnhancementCache/DeArrow", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    public func fetchBranding(for videoId: String) async -> DeArrowBranding? {
        guard AppSettings.shared.deArrowEnabled else { return nil }
        if let cached = memoryCache[videoId], !cached.isExpired {
            return cached
        }

        let fileURL = cacheDir.appendingPathComponent("\(videoId).json")
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(DeArrowBranding.self, from: data),
           !decoded.isExpired {
            memoryCache[videoId] = decoded
            return decoded
        }

        guard let url = URL(string: "https://sponsor.ajay.app/api/branding?videoID=\(videoId)") else {
            return nil
        }

        do {
            guard let json = try await http.getJSON(url: url) as? [String: Any] else { return nil }
            var betterTitle: String?
            if let titles = J.array(json["titles"]) as? [[String: Any]], let first = titles.first {
                let raw = J.string(first["title"])?.trimmingCharacters(in: .whitespacesAndNewlines)
                if let r = raw, !r.isEmpty {
                    betterTitle = r.replacingOccurrences(of: ">", with: "")
                }
            }
            var thumbTime: Double?
            if let thumbs = J.array(json["thumbnails"]) as? [[String: Any]], let first = thumbs.first {
                if J.bool(first["original"]) != true {
                    thumbTime = J.double(first["timestamp"])
                }
            }
            let branding = DeArrowBranding(videoID: videoId, title: betterTitle, thumbnailTimestamp: thumbTime, fetchedAt: Date())
            memoryCache[videoId] = branding
            if let encoded = try? JSONEncoder().encode(branding) {
                try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
                try? encoded.write(to: fileURL, options: .atomic)
            }
            return branding
        } catch {
            return nil
        }
    }

    public func thumbnailURL(for videoId: String, timestamp: Double) -> URL? {
        URL(string: "https://dearrow-thumb.ajay.app/api/v1/getThumbnail?videoID=\(videoId)&time=\(timestamp)")
    }

    public func clearCache() {
        memoryCache.removeAll()
        try? FileManager.default.removeItem(at: cacheDir)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    public var cacheDirectory: URL { cacheDir }
}
