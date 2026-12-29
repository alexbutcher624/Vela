import Foundation
import Combine

public final class DownloadManager: NSObject, ObservableObject {
    public static let shared = DownloadManager()

    @Published public private(set) var items: [DownloadItem] = []

    public let downloadsDirectory: URL
    public let tempDirectory: URL
    private let metadataURL: URL
    private let fm = FileManager.default
    private var session: URLSession!
    private var activeTasks: [String: URLSessionDownloadTask] = [:]

    private override init() {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.downloadsDirectory = docs.appendingPathComponent("Downloads", isDirectory: true)
        let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first!
        self.tempDirectory = caches.appendingPathComponent("DownloadTemp", isDirectory: true)
        self.metadataURL = docs.appendingPathComponent("VelaLibrary/downloads.json")
        super.init()

        try? fm.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true)
        try? fm.createDirectory(at: tempDirectory, withIntermediateDirectories: true)

        let config = URLSessionConfiguration.default
        config.httpMaximumConnectionsPerHost = 4
        config.timeoutIntervalForResource = 3600
        self.session = URLSession(configuration: config, delegate: self, delegateQueue: .main)
        loadItems()
    }

    // MARK: - Enqueue

    public func enqueueDownload(
        detail: VideoDetail,
        format: StreamFormat,
        kind: DownloadKind,
        downloadCaptions: Bool
    ) {
        let item = DownloadItem(
            videoId: detail.id,
            title: detail.title,
            channelName: detail.channelName,
            channelId: detail.channelId,
            durationSeconds: detail.durationSeconds,
            description: detail.description,
            kind: kind,
            qualityLabel: kind == .audioOnly ? "Audio M4A" : format.displayName,
            state: .queued,
            chapters: detail.chapters,
            sourceURL: format.url
        )
        items.insert(item, at: 0)
        saveItems()

        // Download thumbnail & captions asynchronously
        Task {
            await downloadSidecars(for: item.id, detail: detail, includeCaptions: downloadCaptions)
        }
        startTask(for: item.id, url: format.url, ext: kind == .audioOnly ? "m4a" : "mp4")
    }

    public func cancel(id: String) {
        activeTasks[id]?.cancel()
        activeTasks[id] = nil
        if let idx = items.firstIndex(where: { $0.id == id }) {
            items[idx].state = .cancelled
            items[idx].progress = 0
            saveItems()
        }
    }

    public func retry(id: String) {
        guard let item = items.first(where: { $0.id == id }), let url = item.sourceURL else { return }
        startTask(for: id, url: url, ext: item.kind == .audioOnly ? "m4a" : "mp4")
    }

    public func delete(id: String) {
        activeTasks[id]?.cancel()
        activeTasks[id] = nil
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let item = items.remove(at: idx)
        if let media = item.localMediaFileName {
            try? fm.removeItem(at: downloadsDirectory.appendingPathComponent(media))
        }
        if let thumb = item.localThumbnailFileName {
            try? fm.removeItem(at: downloadsDirectory.appendingPathComponent(thumb))
        }
        for cap in item.localCaptionFileNames {
            try? fm.removeItem(at: downloadsDirectory.appendingPathComponent(cap))
        }
        saveItems()
        CacheManager.shared.refreshStats()
    }

    public func localMediaURL(for item: DownloadItem) -> URL? {
        guard item.state == .completed, let name = item.localMediaFileName else { return nil }
        let url = downloadsDirectory.appendingPathComponent(name)
        return fm.fileExists(atPath: url.path) ? url : nil
    }

    public func localThumbnailURL(for item: DownloadItem) -> URL? {
        guard let name = item.localThumbnailFileName else { return nil }
        let url = downloadsDirectory.appendingPathComponent(name)
        return fm.fileExists(atPath: url.path) ? url : nil
    }

    public func completedDownload(for videoId: String) -> DownloadItem? {
        items.first { $0.videoId == videoId && $0.state == .completed && localMediaURL(for: $0) != nil }
    }

    public func asVideoDetail(for item: DownloadItem) -> VideoDetail? {
        guard let mediaURL = localMediaURL(for: item) else { return nil }
        let fmt = StreamFormat(
            itag: 0,
            url: mediaURL,
            mimeType: item.kind == .audioOnly ? "audio/mp4" : "video/mp4",
            qualityLabel: item.qualityLabel,
            height: 0,
            hasVideo: item.kind == .video,
            hasAudio: true
        )
        let capTracks: [CaptionTrack] = item.localCaptionFileNames.compactMap { name in
            let url = downloadsDirectory.appendingPathComponent(name)
            guard fm.fileExists(atPath: url.path) else { return nil }
            let lang = name.components(separatedBy: "_").last?.replacingOccurrences(of: ".vtt", with: "") ?? "en"
            return CaptionTrack(name: "Offline (\(lang.uppercased()))", languageCode: lang, baseURL: url)
        }
        return VideoDetail(
            id: item.videoId,
            title: item.title,
            channelName: item.channelName,
            channelId: item.channelId,
            description: item.description,
            durationSeconds: item.durationSeconds,
            formats: [fmt],
            captionTracks: capTracks,
            chapters: item.chapters,
            thumbnailURL: localThumbnailURL(for: item),
            sourceClient: "OFFLINE"
        )
    }

    // MARK: - Private

    private func startTask(for id: String, url: URL, ext: String) {
        if let idx = items.firstIndex(where: { $0.id == id }) {
            items[idx].state = .downloading
            items[idx].errorMessage = nil
            items[idx].localMediaFileName = "\(id).\(ext)"
            saveItems()
        }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3)", forHTTPHeaderField: "User-Agent")
        let task = session.downloadTask(with: req)
        task.taskDescription = id
        activeTasks[id] = task
        task.resume()
    }

    private func downloadSidecars(for id: String, detail: VideoDetail, includeCaptions: Bool) async {
        // Thumbnail
        if let thumbURL = detail.thumbnailURL ?? detail.asVideoItem.highResThumbnailURL,
           let (data, _) = try? await HTTPClient.shared.data(for: URLRequest(url: thumbURL)) {
            let fileName = "\(id)_thumb.jpg"
            let dest = downloadsDirectory.appendingPathComponent(fileName)
            try? data.write(to: dest, options: .atomic)
            await MainActor.run {
                if let idx = self.items.firstIndex(where: { $0.id == id }) {
                    self.items[idx].localThumbnailFileName = fileName
                    self.saveItems()
                }
            }
        }

        // Captions
        if includeCaptions {
            let pref = AppSettings.shared.preferredCaptionLanguage
            let targetTrack = detail.captionTracks.first { $0.languageCode.hasPrefix(pref) && !$0.isAutoGenerated }
                ?? detail.captionTracks.first { $0.languageCode.hasPrefix(pref) }
                ?? detail.captionTracks.first
            if let track = targetTrack,
               let vtt = try? await CaptionService.shared.fetchRawVTT(from: track) {
                let fileName = "\(id)_\(track.languageCode).vtt"
                let dest = downloadsDirectory.appendingPathComponent(fileName)
                try? vtt.write(to: dest, atomically: true, encoding: .utf8)
                await MainActor.run {
                    if let idx = self.items.firstIndex(where: { $0.id == id }) {
                        self.items[idx].localCaptionFileNames.append(fileName)
                        self.saveItems()
                    }
                }
            }
        }
    }

    private func loadItems() {
        guard let data = try? Data(contentsOf: metadataURL),
              let decoded = try? JSONDecoder().decode([DownloadItem].self, from: data) else { return }
        self.items = decoded.map { item in
            var copy = item
            if copy.state == .downloading || copy.state == .queued {
                copy.state = .failed
                copy.errorMessage = "Interrupted — tap retry."
            }
            return copy
        }
    }

    private func saveItems() {
        let dir = metadataURL.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: metadataURL, options: .atomic)
        }
    }
}

extension DownloadManager: URLSessionDownloadDelegate {
    public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard let id = downloadTask.taskDescription,
              let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].bytesWritten = totalBytesWritten
        items[idx].totalBytes = totalBytesExpectedToWrite
        if totalBytesExpectedToWrite > 0 {
            items[idx].progress = min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0), 1)
        }
    }

    public func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard let id = downloadTask.taskDescription,
              let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let fileName = items[idx].localMediaFileName ?? "\(id).mp4"
        let dest = downloadsDirectory.appendingPathComponent(fileName)
        try? fm.removeItem(at: dest)
        do {
            try fm.moveItem(at: location, to: dest)
            items[idx].localMediaFileName = fileName
            items[idx].progress = 1.0
            items[idx].state = .completed
            if let attrs = try? fm.attributesOfItem(atPath: dest.path),
               let size = attrs[.size] as? Int64 {
                items[idx].totalBytes = size
                items[idx].bytesWritten = size
            }
        } catch {
            items[idx].state = .failed
            items[idx].errorMessage = error.localizedDescription
        }
        activeTasks[id] = nil
        saveItems()
        CacheManager.shared.refreshStats()
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error = error,
              let id = task.taskDescription,
              let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let nsErr = error as NSError
        if nsErr.code == NSURLErrorCancelled {
            items[idx].state = .cancelled
        } else {
            items[idx].state = .failed
            items[idx].errorMessage = error.localizedDescription
        }
        activeTasks[id] = nil
        saveItems()
    }
}
