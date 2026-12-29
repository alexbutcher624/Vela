import Foundation

// MARK: - Video & Feed Models

public struct VideoItem: Identifiable, Codable, Hashable {
    public let id: String
    public var title: String
    public var channelName: String
    public var channelId: String
    public var channelAvatarURL: URL?
    public var thumbnailURL: URL?
    public var durationText: String
    public var durationSeconds: Double
    public var viewCountText: String
    public var publishedText: String
    public var isLive: Bool
    public var isShort: Bool
    public var descriptionSnippet: String

    public init(
        id: String,
        title: String,
        channelName: String = "",
        channelId: String = "",
        channelAvatarURL: URL? = nil,
        thumbnailURL: URL? = nil,
        durationText: String = "",
        durationSeconds: Double = 0,
        viewCountText: String = "",
        publishedText: String = "",
        isLive: Bool = false,
        isShort: Bool = false,
        descriptionSnippet: String = ""
    ) {
        self.id = id
        self.title = title
        self.channelName = channelName
        self.channelId = channelId
        self.channelAvatarURL = channelAvatarURL
        self.thumbnailURL = thumbnailURL ?? URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")
        self.durationText = durationText
        self.durationSeconds = durationSeconds
        self.viewCountText = viewCountText
        self.publishedText = publishedText
        self.isLive = isLive
        self.isShort = isShort
        self.descriptionSnippet = descriptionSnippet
    }

    public var watchURL: URL? {
        URL(string: "https://www.youtube.com/watch?v=\(id)")
    }

    public var highResThumbnailURL: URL? {
        URL(string: "https://i.ytimg.com/vi/\(id)/maxresdefault.jpg") ?? thumbnailURL
    }
}

public struct VideoDetail: Identifiable, Hashable {
    public let id: String
    public var title: String
    public var channelName: String
    public var channelId: String
    public var channelAvatarURL: URL?
    public var subscriberCountText: String
    public var description: String
    public var viewCount: Int64
    public var viewCountText: String
    public var likeCount: Int64
    public var publishedDateText: String
    public var durationSeconds: Double
    public var isLive: Bool
    public var hlsManifestURL: URL?
    public var formats: [StreamFormat]
    public var captionTracks: [CaptionTrack]
    public var chapters: [VideoChapter]
    public var relatedVideos: [VideoItem]
    public var thumbnailURL: URL?
    public var sourceClient: String
    public var commentsContinuation: String?

    public init(
        id: String,
        title: String,
        channelName: String = "",
        channelId: String = "",
        channelAvatarURL: URL? = nil,
        subscriberCountText: String = "",
        description: String = "",
        viewCount: Int64 = 0,
        viewCountText: String = "",
        likeCount: Int64 = 0,
        publishedDateText: String = "",
        durationSeconds: Double = 0,
        isLive: Bool = false,
        hlsManifestURL: URL? = nil,
        formats: [StreamFormat] = [],
        captionTracks: [CaptionTrack] = [],
        chapters: [VideoChapter] = [],
        relatedVideos: [VideoItem] = [],
        thumbnailURL: URL? = nil,
        sourceClient: String = "",
        commentsContinuation: String? = nil
    ) {
        self.id = id
        self.title = title
        self.channelName = channelName
        self.channelId = channelId
        self.channelAvatarURL = channelAvatarURL
        self.subscriberCountText = subscriberCountText
        self.description = description
        self.viewCount = viewCount
        self.viewCountText = viewCountText
        self.likeCount = likeCount
        self.publishedDateText = publishedDateText
        self.durationSeconds = durationSeconds
        self.isLive = isLive
        self.hlsManifestURL = hlsManifestURL
        self.formats = formats
        self.captionTracks = captionTracks
        self.chapters = chapters
        self.relatedVideos = relatedVideos
        self.thumbnailURL = thumbnailURL ?? URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")
        self.sourceClient = sourceClient
        self.commentsContinuation = commentsContinuation
    }

    public var asVideoItem: VideoItem {
        VideoItem(
            id: id,
            title: title,
            channelName: channelName,
            channelId: channelId,
            channelAvatarURL: channelAvatarURL,
            thumbnailURL: thumbnailURL,
            durationText: Formatters.duration(durationSeconds),
            durationSeconds: durationSeconds,
            viewCountText: viewCountText.isEmpty ? Formatters.compactCount(viewCount) + " views" : viewCountText,
            publishedText: publishedDateText,
            isLive: isLive
        )
    }
}

public struct StreamFormat: Identifiable, Hashable, Codable {
    public let id: String
    public let itag: Int
    public let url: URL
    public let mimeType: String
    public let qualityLabel: String
    public let height: Int
    public let width: Int
    public let bitrate: Int
    public let fps: Int
    public let hasVideo: Bool
    public let hasAudio: Bool
    public let contentLength: Int64?
    public let audioQuality: String?
    public let languageCode: String?
    public let isHLSVariant: Bool

    public init(
        itag: Int,
        url: URL,
        mimeType: String,
        qualityLabel: String = "",
        height: Int = 0,
        width: Int = 0,
        bitrate: Int = 0,
        fps: Int = 0,
        hasVideo: Bool = false,
        hasAudio: Bool = false,
        contentLength: Int64? = nil,
        audioQuality: String? = nil,
        languageCode: String? = nil,
        isHLSVariant: Bool = false
    ) {
        self.id = "\(itag)-\(height)-\(bitrate)-\(isHLSVariant ? "hls" : "raw")-\(url.absoluteString.hashValue)"
        self.itag = itag
        self.url = url
        self.mimeType = mimeType
        self.qualityLabel = qualityLabel
        self.height = height
        self.width = width
        self.bitrate = bitrate
        self.fps = fps
        self.hasVideo = hasVideo
        self.hasAudio = hasAudio
        self.contentLength = contentLength
        self.audioQuality = audioQuality
        self.languageCode = languageCode
        self.isHLSVariant = isHLSVariant
    }

    public var isMuxed: Bool { hasVideo && hasAudio }
    public var isAudioOnly: Bool { hasAudio && !hasVideo }
    public var isVideoOnly: Bool { hasVideo && !hasAudio }

    public var isMP4Compatible: Bool {
        let lower = mimeType.lowercased()
        return lower.contains("mp4") || lower.contains("m4a") || lower.contains("avc1") || lower.contains("mp4a") || lower.contains("m3u8") || isHLSVariant
    }

    public var displayName: String {
        if isAudioOnly {
            let kbps = max(bitrate / 1000, 64)
            return "Audio · \(kbps) kbps (M4A)"
        }
        var label = qualityLabel.isEmpty ? (height > 0 ? "\(height)p" : "Stream") : qualityLabel
        if fps >= 50 && !label.contains("60") && !label.contains("50") {
            label += "\(fps)"
        }
        if isHLSVariant {
            label += " · HLS"
        } else if isMuxed {
            label += " · MP4"
        }
        return label
    }

    public var estimatedSizeText: String? {
        guard let len = contentLength, len > 0 else { return nil }
        return Formatters.byteCount(len)
    }
}

public struct CaptionTrack: Identifiable, Hashable, Codable {
    public let id: String
    public let name: String
    public let languageCode: String
    public let baseURL: URL
    public let isAutoGenerated: Bool

    public init(name: String, languageCode: String, baseURL: URL, isAutoGenerated: Bool = false) {
        self.id = "\(languageCode)-\(isAutoGenerated ? "auto" : "manual")"
        self.name = name
        self.languageCode = languageCode
        self.baseURL = baseURL
        self.isAutoGenerated = isAutoGenerated
    }
}

public struct CaptionCue: Identifiable, Hashable, Codable {
    public let id: Int
    public let start: Double
    public let end: Double
    public let text: String
}

public struct VideoChapter: Identifiable, Hashable, Codable {
    public let id: String
    public let title: String
    public let startSeconds: Double
    public let thumbnailURL: URL?

    public init(title: String, startSeconds: Double, thumbnailURL: URL? = nil) {
        self.id = "\(Int(startSeconds))-\(title.prefix(20))"
        self.title = title
        self.startSeconds = startSeconds
        self.thumbnailURL = thumbnailURL
    }
}

public struct CommentItem: Identifiable, Hashable {
    public let id: String
    public let authorName: String
    public let authorAvatarURL: URL?
    public let text: String
    public let publishedText: String
    public let likeCountText: String
    public let replyCount: Int
    public let isPinned: Bool
    public let isHearted: Bool
    public let isAuthorChannelOwner: Bool
    public let repliesContinuation: String?
    public var replies: [CommentItem] = []

    public init(
        id: String,
        authorName: String,
        authorAvatarURL: URL? = nil,
        text: String,
        publishedText: String = "",
        likeCountText: String = "",
        replyCount: Int = 0,
        isPinned: Bool = false,
        isHearted: Bool = false,
        isAuthorChannelOwner: Bool = false,
        repliesContinuation: String? = nil,
        replies: [CommentItem] = []
    ) {
        self.id = id
        self.authorName = authorName
        self.authorAvatarURL = authorAvatarURL
        self.text = text
        self.publishedText = publishedText
        self.likeCountText = likeCountText
        self.replyCount = replyCount
        self.isPinned = isPinned
        self.isHearted = isHearted
        self.isAuthorChannelOwner = isAuthorChannelOwner
        self.repliesContinuation = repliesContinuation
        self.replies = replies
    }
}

public struct ChannelDetail: Identifiable, Hashable {
    public let id: String
    public var name: String
    public var handle: String
    public var avatarURL: URL?
    public var bannerURL: URL?
    public var subscriberCountText: String
    public var videoCountText: String
    public var description: String
    public var videos: [VideoItem]
    public var shorts: [VideoItem]
    public var playlists: [PlaylistSummary]
    public var videosContinuation: String?

    public init(
        id: String,
        name: String,
        handle: String = "",
        avatarURL: URL? = nil,
        bannerURL: URL? = nil,
        subscriberCountText: String = "",
        videoCountText: String = "",
        description: String = "",
        videos: [VideoItem] = [],
        shorts: [VideoItem] = [],
        playlists: [PlaylistSummary] = [],
        videosContinuation: String? = nil
    ) {
        self.id = id
        self.name = name
        self.handle = handle
        self.avatarURL = avatarURL
        self.bannerURL = bannerURL
        self.subscriberCountText = subscriberCountText
        self.videoCountText = videoCountText
        self.description = description
        self.videos = videos
        self.shorts = shorts
        self.playlists = playlists
        self.videosContinuation = videosContinuation
    }
}

public struct PlaylistSummary: Identifiable, Hashable, Codable {
    public let id: String
    public var title: String
    public var authorName: String
    public var thumbnailURL: URL?
    public var videoCountText: String

    public init(id: String, title: String, authorName: String = "", thumbnailURL: URL? = nil, videoCountText: String = "") {
        self.id = id
        self.title = title
        self.authorName = authorName
        self.thumbnailURL = thumbnailURL
        self.videoCountText = videoCountText
    }
}

public struct PlaylistDetail: Identifiable, Hashable {
    public let id: String
    public var title: String
    public var authorName: String
    public var description: String
    public var videoCountText: String
    public var thumbnailURL: URL?
    public var videos: [VideoItem]
    public var continuation: String?
}

public struct FeedPage {
    public var videos: [VideoItem]
    public var shorts: [VideoItem]
    public var chips: [FeedChip]
    public var continuation: String?

    public init(videos: [VideoItem] = [], shorts: [VideoItem] = [], chips: [FeedChip] = [], continuation: String? = nil) {
        self.videos = videos
        self.shorts = shorts
        self.chips = chips
        self.continuation = continuation
    }
}

public struct FeedChip: Identifiable, Hashable {
    public let id: String
    public let title: String
    public let continuationToken: String?
    public let isSelected: Bool

    public init(title: String, continuationToken: String? = nil, isSelected: Bool = false) {
        self.id = title + (continuationToken?.prefix(8) ?? "")
        self.title = title
        self.continuationToken = continuationToken
        self.isSelected = isSelected
    }
}

// MARK: - Search Filters

public enum SearchFilterType: String, CaseIterable, Identifiable {
    case all = "All"
    case video = "Videos"
    case channel = "Channels"
    case playlist = "Playlists"

    public var id: String { rawValue }

    public var spParam: String? {
        switch self {
        case .all: return nil
        case .video: return "EgIQAQ%3D%3D"
        case .channel: return "EgIQAg%3D%3D"
        case .playlist: return "EgIQAw%3D%3D"
        }
    }
}

public enum SearchSortOrder: String, CaseIterable, Identifiable {
    case relevance = "Relevance"
    case uploadDate = "Upload Date"
    case viewCount = "View Count"
    case rating = "Rating"

    public var id: String { rawValue }

    public var spParam: String? {
        switch self {
        case .relevance: return nil
        case .uploadDate: return "CAI%3D"
        case .viewCount: return "CAM%3D"
        case .rating: return "CAE%3D"
        }
    }
}

public enum SearchDurationFilter: String, CaseIterable, Identifiable {
    case any = "Any Length"
    case short = "Under 4 min"
    case medium = "4–20 min"
    case long = "Over 20 min"

    public var id: String { rawValue }

    public var spParam: String? {
        switch self {
        case .any: return nil
        case .short: return "EgIYAQ%3D%3D"
        case .medium: return "EgIYAw%3D%3D"
        case .long: return "EgIYAg%3D%3D"
        }
    }
}

public struct SearchResultsPage {
    public var videos: [VideoItem]
    public var channels: [LocalSubscription]
    public var playlists: [PlaylistSummary]
    public var continuation: String?

    public init(videos: [VideoItem] = [], channels: [LocalSubscription] = [], playlists: [PlaylistSummary] = [], continuation: String? = nil) {
        self.videos = videos
        self.channels = channels
        self.playlists = playlists
        self.continuation = continuation
    }
}

// MARK: - Shared Formatters

public enum Formatters {
    public static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%d:%02d", m, s)
    }

    public static func compactCount(_ count: Int64) -> String {
        let absVal = Double(abs(count))
        let sign = count < 0 ? "-" : ""
        if absVal >= 1_000_000_000 {
            return String(format: "%@%.1fB", sign, absVal / 1_000_000_000)
        } else if absVal >= 1_000_000 {
            return String(format: "%@%.1fM", sign, absVal / 1_000_000)
        } else if absVal >= 1_000 {
            return String(format: "%@%.1fK", sign, absVal / 1_000)
        }
        return "\(count)"
    }

    public static func byteCount(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, bytes), countStyle: .file)
    }

    public static func parseDurationText(_ text: String) -> Double {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ":")
            .compactMap { Double($0) }
        guard !parts.isEmpty else { return 0 }
        if parts.count == 3 {
            return parts[0] * 3600 + parts[1] * 60 + parts[2]
        } else if parts.count == 2 {
            return parts[0] * 60 + parts[1]
        } else {
            return parts[0]
        }
    }

    public static func extractVideoID(from input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count == 11,
           trimmed.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil {
            return trimmed
        }
        guard let url = URL(string: trimmed),
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let host = (components.host ?? "").lowercased()
        if host.contains("youtu.be") {
            let id = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return id.count == 11 ? id : nil
        }
        if host.contains("youtube.com") || host.contains("youtube-nocookie.com") {
            if let v = components.queryItems?.first(where: { $0.name == "v" })?.value, v.count == 11 {
                return v
            }
            let pathParts = components.path.split(separator: "/").map(String.init)
            for marker in ["shorts", "embed", "live", "v"] {
                if let idx = pathParts.firstIndex(of: marker), idx + 1 < pathParts.count {
                    let candidate = pathParts[idx + 1]
                    if candidate.count >= 11 {
                        return String(candidate.prefix(11))
                    }
                }
            }
        }
        return nil
    }
}
