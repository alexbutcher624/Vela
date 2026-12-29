import Foundation

public final class SponsorBlockService {
    public static let shared = SponsorBlockService()
    private let http = HTTPClient.shared
    private let cacheDir: URL
    private var memoryCache: [String: [SponsorSegment]] = [:]
    private let queue = DispatchQueue(label: "com.vela.sponsorblock.cache", attributes: .concurrent)

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        self.cacheDir = caches.appendingPathComponent("EnhancementCache/SponsorBlock", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    public func fetchSegments(for videoId: String) async -> [SponsorSegment] {
        guard AppSettings.shared.sponsorBlockEnabled else { return [] }
        if let cached = memoryCache[videoId] { return cached }

        let fileURL = cacheDir.appendingPathComponent("\(videoId).json")
        if let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
           let mod = attrs[.modificationDate] as? Date,
           Date().timeIntervalSince(mod) < 43_200,
           let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([SponsorSegment].self, from: data) {
            queue.async(flags: .barrier) { self.memoryCache[videoId] = decoded }
            return decoded
        }

        let categories = SponsorCategory.allCases.map(\.rawValue)
        guard let catJSON = try? JSONSerialization.data(withJSONObject: categories),
              let catStr = String(data: catJSON, encoding: .utf8),
              let encodedCats = catStr.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://sponsor.ajay.app/api/skipSegments?videoID=\(videoId)&categories=\(encodedCats)&actionTypes=%5B%22skip%22,%22poi%22%5D") else {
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
            queue.async(flags: .barrier) { self.memoryCache[videoId] = segments }
            return segments
        } catch {
            return []
        }
    }

    public func clearCache() {
        queue.async(flags: .barrier) { self.memoryCache.removeAll() }
        try? FileManager.default.removeItem(at: cacheDir)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    public var cacheDirectory: URL { cacheDir }
}
