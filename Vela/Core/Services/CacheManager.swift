import Foundation
import Combine

/// Centralized Clean Cache & Storage Manager.
/// Safely inspects and clears every temporary cache bucket without touching
/// user subscriptions, history, playlists, settings, or completed offline downloads.
public final class CacheManager: ObservableObject {
    public static let shared = CacheManager()

    @Published public private(set) var buckets: [CacheBucketInfo] = []
    @Published public private(set) var totalCacheBytes: Int64 = 0
    @Published public private(set) var offlineDownloadsBytes: Int64 = 0
    @Published public private(set) var deviceFreeBytes: Int64 = 0
    @Published public private(set) var lastCleanedMessage: String?
    @Published public private(set) var isScanning: Bool = false

    private let fm = FileManager.default

    private init() {}

    public func refreshStats() {
        isScanning = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }

            let thumbDir = ImageCache.shared.diskDirectory
            let (thumbSize, thumbCount) = self.directoryStats(url: thumbDir)

            let httpDir = self.cachesRoot.appendingPathComponent("vela_http_cache", isDirectory: true)
            let urlCacheDisk = Int64(URLCache.shared.currentDiskUsage)
            let (httpDirSize, httpCount) = self.directoryStats(url: httpDir)
            let httpTotal = max(httpDirSize, urlCacheDisk)

            let sbStats = self.directoryStats(url: SponsorBlockService.shared.cacheDirectory)
            let rydStats = self.directoryStats(url: DislikeService.shared.cacheDirectory)
            let daStats = self.directoryStats(url: DeArrowService.shared.cacheDirectory)
            let enhSize = sbStats.0 + rydStats.0 + daStats.0
            let enhCount = sbStats.1 + rydStats.1 + daStats.1

            let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            let (tmpSize, tmpCount) = self.directoryStats(url: tmpDir)

            let downloadTempDir = DownloadManager.shared.tempDirectory
            let (dlTmpSize, dlTmpCount) = self.directoryStats(url: downloadTempDir)

            let (dlSize, _) = self.directoryStats(url: DownloadManager.shared.downloadsDirectory)

            let freeSpace = self.availableDeviceSpace()

            let list: [CacheBucketInfo] = [
                CacheBucketInfo(
                    id: "thumbnails",
                    title: "Thumbnails & Avatars",
                    subtitle: "Cached feed images and channel art",
                    iconName: "photo.stack.fill",
                    sizeBytes: thumbSize,
                    itemCount: thumbCount,
                    isSafeToClear: true
                ),
                CacheBucketInfo(
                    id: "http",
                    title: "API & Feed Cache",
                    subtitle: "InnerTube responses, search & URLCache",
                    iconName: "network",
                    sizeBytes: httpTotal,
                    itemCount: httpCount,
                    isSafeToClear: true
                ),
                CacheBucketInfo(
                    id: "enhancements",
                    title: "SponsorBlock, RYD & DeArrow",
                    subtitle: "Cached segments, dislike ratios & titles",
                    iconName: "shield.lefthalf.filled",
                    sizeBytes: enhSize,
                    itemCount: enhCount,
                    isSafeToClear: true
                ),
                CacheBucketInfo(
                    id: "playerTemp",
                    title: "Player Buffers & Temp Files",
                    subtitle: "Temporary media fragments & system temp",
                    iconName: "film.stack.fill",
                    sizeBytes: tmpSize,
                    itemCount: tmpCount,
                    isSafeToClear: true
                ),
                CacheBucketInfo(
                    id: "downloadTemp",
                    title: "Incomplete Downloads",
                    subtitle: "Partial or cancelled download leftovers",
                    iconName: "arrow.down.doc.fill",
                    sizeBytes: dlTmpSize,
                    itemCount: dlTmpCount,
                    isSafeToClear: true
                )
            ]

            let total = list.reduce(Int64(0)) { $0 + $1.sizeBytes }

            DispatchQueue.main.async {
                self.buckets = list
                self.totalCacheBytes = total
                self.offlineDownloadsBytes = dlSize
                self.deviceFreeBytes = freeSpace
                self.isScanning = false
            }
        }
    }

    @discardableResult
    public func clearBucket(id: String) -> Int64 {
        let before = buckets.first(where: { $0.id == id })?.sizeBytes ?? 0
        switch id {
        case "thumbnails":
            ImageCache.shared.clearAll()
        case "http":
            HTTPClient.shared.clearURLCache()
            let httpDir = cachesRoot.appendingPathComponent("vela_http_cache", isDirectory: true)
            clearDirectoryContents(httpDir)
        case "enhancements":
            SponsorBlockService.shared.clearCache()
            DislikeService.shared.clearCache()
            DeArrowService.shared.clearCache()
        case "playerTemp":
            let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            clearDirectoryContents(tmpDir)
        case "downloadTemp":
            clearDirectoryContents(DownloadManager.shared.tempDirectory)
        default:
            break
        }
        lastCleanedMessage = "Freed \(Formatters.byteCount(before))"
        refreshStats()
        return before
    }

    @discardableResult
    public func cleanAllCache() -> Int64 {
        let freed = totalCacheBytes
        ImageCache.shared.clearAll()
        HTTPClient.shared.clearURLCache()
        clearDirectoryContents(cachesRoot.appendingPathComponent("vela_http_cache", isDirectory: true))
        SponsorBlockService.shared.clearCache()
        DislikeService.shared.clearCache()
        DeArrowService.shared.clearCache()
        clearDirectoryContents(URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true))
        clearDirectoryContents(DownloadManager.shared.tempDirectory)
        lastCleanedMessage = freed > 0 ? "Cleaned \(Formatters.byteCount(freed)) of cache" : "Cache is already clean"
        refreshStats()
        return freed
    }

    public func enforceAutoCleanIfNeeded() {
        let settings = AppSettings.shared
        if settings.autoCleanCacheOnLaunch {
            _ = cleanAllCache()
            return
        }
        let maxBytes = Int64(settings.maxCacheSizeMB) * 1024 * 1024
        refreshStats()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self = self else { return }
            if self.totalCacheBytes > maxBytes {
                _ = self.clearBucket(id: "thumbnails")
                _ = self.clearBucket(id: "playerTemp")
                _ = self.clearBucket(id: "http")
            }
        }
    }

    private var cachesRoot: URL {
        fm.urls(for: .cachesDirectory, in: .userDomainMask).first!
    }

    private func directoryStats(url: URL) -> (Int64, Int) {
        guard fm.fileExists(atPath: url.path) else { return (0, 0) }
        var total: Int64 = 0
        var count = 0
        if let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator {
                guard let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                      values.isRegularFile == true else { continue }
                total += Int64(values.fileSize ?? 0)
                count += 1
            }
        }
        return (total, count)
    }

    private func clearDirectoryContents(_ url: URL) {
        guard fm.fileExists(atPath: url.path),
              let items = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) else { return }
        for item in items {
            try? fm.removeItem(at: item)
        }
    }

    private func availableDeviceSpace() -> Int64 {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        if let vals = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let cap = vals.volumeAvailableCapacityForImportantUsage {
            return cap
        }
        if let vals = try? home.resourceValues(forKeys: [.volumeAvailableCapacityKey]),
           let cap = vals.volumeAvailableCapacity {
            return Int64(cap)
        }
        return 0
    }
}
