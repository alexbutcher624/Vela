import Foundation
import UIKit

public final class ImageCache {
    public static let shared = ImageCache()
    private let memory = NSCache<NSString, UIImage>()
    public let diskDirectory: URL
    private let ioQueue = DispatchQueue(label: "com.vela.imagecache.io", qos: .utility)

    private init() {
        memory.countLimit = 180
        memory.totalCostLimit = 48 * 1024 * 1024 // 48 MB
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        self.diskDirectory = caches.appendingPathComponent("ThumbnailCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: diskDirectory, withIntermediateDirectories: true)
    }

    public func image(for url: URL) -> UIImage? {
        let key = cacheKey(for: url)
        if let mem = memory.object(forKey: key as NSString) {
            return mem
        }
        let fileURL = diskDirectory.appendingPathComponent(key)
        if let data = try? Data(contentsOf: fileURL), let img = UIImage(data: data) {
            memory.setObject(img, forKey: key as NSString, cost: data.count)
            return img
        }
        return nil
    }

    public func loadImage(from url: URL) async -> UIImage? {
        if let cached = image(for: url) { return cached }
        do {
            var req = URLRequest(url: url)
            req.cachePolicy = .returnCacheDataElseLoad
            let (data, _) = try await HTTPClient.shared.data(for: req)
            guard let img = UIImage(data: data) else { return nil }
            let key = cacheKey(for: url)
            memory.setObject(img, forKey: key as NSString, cost: data.count)
            ioQueue.async { [diskDirectory] in
                try? FileManager.default.createDirectory(at: diskDirectory, withIntermediateDirectories: true)
                try? data.write(to: diskDirectory.appendingPathComponent(key), options: .atomic)
            }
            return img
        } catch {
            return nil
        }
    }

    public func clearAll() {
        memory.removeAllObjects()
        try? FileManager.default.removeItem(at: diskDirectory)
        try? FileManager.default.createDirectory(at: diskDirectory, withIntermediateDirectories: true)
    }

    private func cacheKey(for url: URL) -> String {
        let str = url.absoluteString
        var hash: UInt64 = 14695981039346656037
        for byte in str.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1099511628211
        }
        return String(format: "%016llx.img", hash)
    }
}
