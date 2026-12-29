import Foundation

// MARK: - Local Subscriptions (Account-Optional)

public struct LocalSubscription: Identifiable, Codable, Hashable {
    public let id: String // Channel UC... ID
    public var name: String
    public var handle: String
    public var avatarURL: URL?
    public var subscriberCountText: String
    public var groupId: String?
    public var addedAt: Date

    public init(
        id: String,
        name: String,
        handle: String = "",
        avatarURL: URL? = nil,
        subscriberCountText: String = "",
        groupId: String? = nil,
        addedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.handle = handle
        self.avatarURL = avatarURL
        self.subscriberCountText = subscriberCountText
        self.groupId = groupId
        self.addedAt = addedAt
    }
}

public struct SubscriptionGroup: Identifiable, Codable, Hashable {
    public let id: String
    public var name: String
    public var colorHex: String

    public init(id: String = UUID().uuidString, name: String, colorHex: String = "#FF5E5B") {
        self.id = id
        self.name = name
        self.colorHex = colorHex
    }
}

// MARK: - History & Playlists

public struct WatchHistoryEntry: Identifiable, Codable, Hashable {
    public var id: String { video.id }
    public var video: VideoItem
    public var watchedAt: Date
    public var progressSeconds: Double
    public var durationSeconds: Double

    public var progressRatio: Double {
        guard durationSeconds > 0 else { return 0 }
        return min(max(progressSeconds / durationSeconds, 0), 1)
    }

    public init(video: VideoItem, watchedAt: Date = Date(), progressSeconds: Double = 0, durationSeconds: Double = 0) {
        self.video = video
        self.watchedAt = watchedAt
        self.progressSeconds = progressSeconds
        self.durationSeconds = durationSeconds > 0 ? durationSeconds : video.durationSeconds
    }
}

public struct LocalPlaylist: Identifiable, Codable, Hashable {
    public let id: String
    public var name: String
    public var description: String
    public var videos: [VideoItem]
    public var createdAt: Date
    public var updatedAt: Date
    public var isSystem: Bool

    public init(
        id: String = UUID().uuidString,
        name: String,
        description: String = "",
        videos: [VideoItem] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isSystem: Bool = false
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.videos = videos
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isSystem = isSystem
    }

    public static let watchLaterID = "vela.system.watchlater"
    public static let favoritesID = "vela.system.favorites"
}

// MARK: - Offline Downloads

public enum DownloadKind: String, Codable {
    case video
    case audioOnly
}

public enum DownloadState: String, Codable {
    case queued
    case downloading
    case completed
    case failed
    case cancelled
}

public struct DownloadItem: Identifiable, Codable, Hashable {
    public let id: String
    public let videoId: String
    public var title: String
    public var channelName: String
    public var channelId: String
    public var durationSeconds: Double
    public var description: String
    public var kind: DownloadKind
    public var qualityLabel: String
    public var state: DownloadState
    public var progress: Double
    public var bytesWritten: Int64
    public var totalBytes: Int64
    public var localMediaFileName: String?
    public var localThumbnailFileName: String?
    public var localCaptionFileNames: [String]
    public var chapters: [VideoChapter]
    public var errorMessage: String?
    public var createdAt: Date
    public var sourceURL: URL?

    public init(
        id: String = UUID().uuidString,
        videoId: String,
        title: String,
        channelName: String,
        channelId: String,
        durationSeconds: Double,
        description: String = "",
        kind: DownloadKind,
        qualityLabel: String,
        state: DownloadState = .queued,
        progress: Double = 0,
        bytesWritten: Int64 = 0,
        totalBytes: Int64 = 0,
        localMediaFileName: String? = nil,
        localThumbnailFileName: String? = nil,
        localCaptionFileNames: [String] = [],
        chapters: [VideoChapter] = [],
        errorMessage: String? = nil,
        createdAt: Date = Date(),
        sourceURL: URL? = nil
    ) {
        self.id = id
        self.videoId = videoId
        self.title = title
        self.channelName = channelName
        self.channelId = channelId
        self.durationSeconds = durationSeconds
        self.description = description
        self.kind = kind
        self.qualityLabel = qualityLabel
        self.state = state
        self.progress = progress
        self.bytesWritten = bytesWritten
        self.totalBytes = totalBytes
        self.localMediaFileName = localMediaFileName
        self.localThumbnailFileName = localThumbnailFileName
        self.localCaptionFileNames = localCaptionFileNames
        self.chapters = chapters
        self.errorMessage = errorMessage
        self.createdAt = createdAt
        self.sourceURL = sourceURL
    }
}

// MARK: - Playback Queue

public struct PlaybackQueueItem: Identifiable, Hashable {
    public let id: String
    public let video: VideoItem

    public init(video: VideoItem) {
        self.id = "\(video.id)-\(UUID().uuidString.prefix(6))"
        self.video = video
    }
}

// MARK: - Subscription Import/Export Payload

public struct SubscriptionExportPayload: Codable {
    public var schemaVersion: Int = 1
    public var appName: String = "Vela"
    public var exportedAt: Date = Date()
    public var subscriptions: [LocalSubscription]
    public var groups: [SubscriptionGroup]
}

// MARK: - Cache Bucket Info

public struct CacheBucketInfo: Identifiable, Hashable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let iconName: String
    public let sizeBytes: Int64
    public let itemCount: Int
    public let isSafeToClear: Bool
}
