import Foundation

public final class SponsorBlockService {
    public static let shared = SponsorBlockService()
    private let http = HTTPClient.shared
    private let cacheDir: URL
    private let lock = NSLock()
    private var memoryCache: [String: [SponsorSegment]] = [:]

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        self.cacheDir = caches.appendingPathComponent("EnhancementCache/SponsorBlock", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    public func fetchSegments(for videoId: String) async -> [SponsorSegment] {
        guard AppSettings.shared.sponsorBlockEnabled else { return [] }
        lock.lock()
        let mem = memoryCache[videoId]
        lock.unlock()
        if let mem = mem { return mem }

        let fileURL = cacheDir.appendingPathComponent("\(videoId).json")
        if let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
           let mod = attrs[.modificationDate] as? Date,
           Date().timeIntervalSince(mod) < 43_200,
           let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([SponsorSegment].self, from: data) {
            lock.lock()
            memoryCache[videoId] = decoded
            lock.unlock()
            return decoded
        }

        let base = AppSettings.shared.sponsorBlockServerURL
            .trimmingCharacters(in: CharacterSet(charactersIn: " /"))
        let server = base.isEmpty ? "https://sponsor.ajay.app" : base

        let categories = SponsorCategory.allCases.map(\.rawValue)
        guard let catJSON = try? JSONSerialization.data(withJSONObject: categories),
              let catStr = String(data: catJSON, encoding: .utf8),
              let encodedCats = catStr.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "\(server)/api/skipSegments?videoID=\(videoId)&categories=\(encodedCats)&actionTypes=%5B%22skip%22,%22poi%22%5D") else {
            return []
        }

        do {
            guard let raw = try await http.getJSON(url: url) as? [[String: Any]] else { return [] }
            let segments: [SponsorSegment] = raw.compactMap { item in
                guard let uuid = J.string(item["UUID"]),
                      let catRaw = J.string(item["category"]),
                      let cat = SponsorCategory(rawValue: catRaw),
                      let segArr = J.array(item["segment"]),
                      segArr.count >= 2,
                      let start = J.double(segArr[0]),
                      let end = J.double(segArr[1]) else { return nil }
                let action = J.string(item["actionType"]) ?? "skip"
                return SponsorSegment(id: uuid, category: cat, startTime: start, endTime: end, actionType: action)
            }.sorted { $0.startTime < $1.startTime }

            if let encoded = try? JSONEncoder().encode(segments) {
                try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
                try? encoded.write(to: fileURL, options: .atomic)
            }
            lock.lock()
            memoryCache[videoId] = segments
            lock.unlock()
            DebugLogger.shared.log("SponsorBlock", "Loaded \(segments.count) segments for \(videoId)")
            return segments
        } catch {
            // 404 simply means no crowdsourced segments for this video yet
            return []
        }
    }

    public func clearCache() {
        lock.lock()
        memoryCache.removeAll()
        lock.unlock()
        try? FileManager.default.removeItem(at: cacheDir)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    public var cacheDirectory: URL { cacheDir }
}
