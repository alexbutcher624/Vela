import Foundation

public final class DislikeService {
    public static let shared = DislikeService()
    private let http = HTTPClient.shared
    private let cacheDir: URL
    private var memoryCache: [String: DislikeInfo] = [:]

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        self.cacheDir = caches.appendingPathComponent("EnhancementCache/RYD", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    public func fetchVotes(for videoId: String) async -> DislikeInfo? {
        guard AppSettings.shared.returnDislikeEnabled else { return nil }
        if let cached = memoryCache[videoId], !cached.isExpired {
            return cached
        }

        let fileURL = cacheDir.appendingPathComponent("\(videoId).json")
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(DislikeInfo.self, from: data),
           !decoded.isExpired {
            memoryCache[videoId] = decoded
            return decoded
        }

        guard let url = URL(string: "https://returnyoutubedislikeapi.com/votes?videoId=\(videoId)") else {
            return nil
        }

        do {
            guard let json = try await http.getJSON(url: url) as? [String: Any] else { return nil }
            let info = DislikeInfo(
                id: videoId,
                likes: J.int64(json["likes"]) ?? 0,
                dislikes: J.int64(json["dislikes"]) ?? 0,
                rating: J.double(json["rating"]) ?? 0,
                viewCount: J.int64(json["viewCount"]) ?? 0,
                fetchedAt: Date()
            )
            memoryCache[videoId] = info
            if let encoded = try? JSONEncoder().encode(info) {
                try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
                try? encoded.write(to: fileURL, options: .atomic)
            }
            return info
        } catch {
            return nil
        }
    }

    public func clearCache() {
        memoryCache.removeAll()
        try? FileManager.default.removeItem(at: cacheDir)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    public var cacheDirectory: URL { cacheDir }
}
