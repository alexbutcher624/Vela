import Foundation

public enum InnerTubeParser {
    // MARK: - Feed Page (Home / Trending / Continuations)

    public static func parseFeedPage(from json: [String: Any]) -> FeedPage {
        var videos: [VideoItem] = []
        var shorts: [VideoItem] = []
        var seenVideoIDs = Set<String>()
        var seenShortIDs = Set<String>()

        // Classic videoRenderer
        for renderer in J.collectAll(named: "videoRenderer", in: json) {
            if let v = parseVideoRenderer(renderer), !seenVideoIDs.contains(v.id) {
                seenVideoIDs.insert(v.id)
                if v.isShort {
                    if !seenShortIDs.contains(v.id) {
                        seenShortIDs.insert(v.id)
                        shorts.append(v)
                    }
                } else {
                    videos.append(v)
                }
            }
        }

        // Rich grid videos
        for renderer in J.collectAll(named: "gridVideoRenderer", in: json) {
            if let v = parseVideoRenderer(renderer), !seenVideoIDs.contains(v.id) {
                seenVideoIDs.insert(v.id)
                videos.append(v)
            }
        }

        // Compact videos (related / up next)
        for renderer in J.collectAll(named: "compactVideoRenderer", in: json) {
            if let v = parseVideoRenderer(renderer), !seenVideoIDs.contains(v.id) {
                seenVideoIDs.insert(v.id)
                videos.append(v)
            }
        }

        // Shorts / Reel renderers
        for renderer in J.collectAll(named: "reelItemRenderer", in: json) {
            if let s = parseReelRenderer(renderer), !seenShortIDs.contains(s.id) {
                seenShortIDs.insert(s.id)
                shorts.append(s)
            }
        }
        for renderer in J.collectAll(named: "shortsLockupViewModel", in: json) {
            if let s = parseShortsLockup(renderer), !seenShortIDs.contains(s.id) {
                seenShortIDs.insert(s.id)
                shorts.append(s)
            }
        }

        // Modern lockupViewModel fallback for browse/related
        for lockup in J.collectAll(named: "lockupViewModel", in: json) {
            if let v = parseLockupViewModel(lockup), !seenVideoIDs.contains(v.id) {
                seenVideoIDs.insert(v.id)
                videos.append(v)
            }
        }

        // Feed filter chips
        var chips: [FeedChip] = []
        for chipRenderer in J.collectAll(named: "chipCloudChipRenderer", in: json) {
            guard let title = J.text(chipRenderer["text"]), !title.isEmpty else { continue }
            let token = J.string(J.at(chipRenderer, "navigationEndpoint", "continuationCommand", "token"))
            let selected = J.bool(chipRenderer["isSelected"]) ?? false
            if !chips.contains(where: { $0.title == title }) {
                chips.append(FeedChip(title: title, continuationToken: token, isSelected: selected))
            }
        }

        let continuation = extractContinuationToken(in: json)
        return FeedPage(videos: videos, shorts: shorts, chips: chips, continuation: continuation)
    }

    // MARK: - Search Results

    public static func parseSearchResults(from json: [String: Any]) -> SearchResultsPage {
        var videos: [VideoItem] = []
        var channels: [LocalSubscription] = []
        var playlists: [PlaylistSummary] = []
        var seenVideos = Set<String>()
        var seenChannels = Set<String>()
        var seenPlaylists = Set<String>()

        for renderer in J.collectAll(named: "videoRenderer", in: json) {
            if let v = parseVideoRenderer(renderer), !seenVideos.contains(v.id) {
                seenVideos.insert(v.id)
                videos.append(v)
            }
        }

        for renderer in J.collectAll(named: "channelRenderer", in: json) {
            guard let id = J.string(renderer["channelId"]), !id.isEmpty, !seenChannels.contains(id) else { continue }
            seenChannels.insert(id)
            let name = J.text(renderer["title"]) ?? "Channel"
            let handle = J.text(renderer["subscriberCountText"]) ?? ""
            let subText = J.text(renderer["videoCountText"]) ?? ""
            let avatar = J.bestThumbnailURL(renderer["thumbnail"])
            let resolvedHandle = handle.hasPrefix("@") ? handle : ""
            let resolvedSubs = handle.hasPrefix("@") ? subText : handle
            channels.append(LocalSubscription(id: id, name: name, handle: resolvedHandle, avatarURL: avatar, subscriberCountText: resolvedSubs))
        }

        for renderer in J.collectAll(named: "playlistRenderer", in: json) {
            guard let id = J.string(renderer["playlistId"]), !id.isEmpty, !seenPlaylists.contains(id) else { continue }
            seenPlaylists.insert(id)
            let title = J.text(renderer["title"]) ?? "Playlist"
            let author = J.text(renderer["shortBylineText"]) ?? J.text(renderer["longBylineText"]) ?? ""
            let thumb = J.bestThumbnailURL(J.at(renderer, "thumbnails", "0")) ?? J.bestThumbnailURL(renderer["thumbnail"])
            let count = J.text(renderer["videoCountText"]) ?? (J.string(renderer["videoCount"]).map { "\($0) videos" } ?? "")
            playlists.append(PlaylistSummary(id: id, title: title, authorName: author, thumbnailURL: thumb, videoCountText: count))
        }

        for lockup in J.collectAll(named: "lockupViewModel", in: json) {
            let contentType = J.string(lockup["contentType"]) ?? ""
            if contentType.contains("PLAYLIST"), let id = J.string(lockup["contentId"]), !seenPlaylists.contains(id) {
                seenPlaylists.insert(id)
                let title = J.string(J.at(lockup, "metadata", "lockupMetadataViewModel", "title", "content")) ?? "Playlist"
                let thumb = J.bestThumbnailURL(J.at(lockup, "contentImage", "collectionThumbnailViewModel", "primaryThumbnail", "thumbnailViewModel", "image", "sources"))
                playlists.append(PlaylistSummary(id: id, title: title, thumbnailURL: thumb))
            } else if let v = parseLockupViewModel(lockup), !seenVideos.contains(v.id) {
                seenVideos.insert(v.id)
                videos.append(v)
            }
        }

        return SearchResultsPage(videos: videos, channels: channels, playlists: playlists, continuation: extractContinuationToken(in: json))
    }

    // MARK: - Player Response

    public static func parsePlayerResponse(from json: [String: Any], videoId: String, sourceClient: String) -> VideoDetail? {
        let playability = J.dict(json["playabilityStatus"])
        let status = J.string(playability?["status"]) ?? "UNKNOWN"
        guard status == "OK" || json["streamingData"] != nil else { return nil }

        let details = J.dict(json["videoDetails"]) ?? [:]
        let title = J.string(details["title"]) ?? "Untitled Video"
        let channelName = J.string(details["author"]) ?? ""
        let channelId = J.string(details["channelId"]) ?? ""
        let description = J.string(details["shortDescription"]) ?? ""
        let viewCount = J.int64(details["viewCount"]) ?? 0
        let durationSeconds = J.double(details["lengthSeconds"]) ?? 0
        let isLive = J.bool(details["isLiveContent"]) ?? false
        let thumb = J.bestThumbnailURL(details["thumbnail"]) ?? URL(string: "https://i.ytimg.com/vi/\(videoId)/maxresdefault.jpg")

        let micro = J.dict(J.at(json, "microformat", "playerMicroformatRenderer"))
        let publishDate = J.string(micro?["publishDate"]) ?? J.string(micro?["uploadDate"]) ?? ""

        // Streaming Data
        let streaming = J.dict(json["streamingData"]) ?? [:]
        let hlsURL = J.string(streaming["hlsManifestUrl"]).flatMap(URL.init(string:))

        var formats: [StreamFormat] = []
        if let rawMuxed = J.array(streaming["formats"]) as? [[String: Any]] {
            formats.append(contentsOf: rawMuxed.compactMap { parseFormat($0, defaultMuxed: true) })
        }
        if let rawAdaptive = J.array(streaming["adaptiveFormats"]) as? [[String: Any]] {
            formats.append(contentsOf: rawAdaptive.compactMap { parseFormat($0, defaultMuxed: false) })
        }

        // Caption tracks
        var captions: [CaptionTrack] = []
        if let rawTracks = J.array(J.at(json, "captions", "playerCaptionsTracklistRenderer", "captionTracks")) as? [[String: Any]] {
            for t in rawTracks {
                guard let urlStr = J.string(t["baseUrl"]), let url = URL(string: urlStr) else { continue }
                let lang = J.string(t["languageCode"]) ?? "en"
                let name = J.text(t["name"]) ?? lang.uppercased()
                let isAuto = J.string(t["kind"]) == "asr"
                captions.append(CaptionTrack(name: name, languageCode: lang, baseURL: url, isAutoGenerated: isAuto))
            }
        }

        // Description chapters fallback
        let chapters = parseChaptersFromDescription(description)

        return VideoDetail(
            id: videoId,
            title: title,
            channelName: channelName,
            channelId: channelId,
            description: description,
            viewCount: viewCount,
            viewCountText: viewCount > 0 ? "\(Formatters.compactCount(viewCount)) views" : "",
            publishedDateText: publishDate,
            durationSeconds: durationSeconds,
            isLive: isLive,
            hlsManifestURL: hlsURL,
            formats: formats,
            captionTracks: captions,
            chapters: chapters,
            thumbnailURL: thumb,
            sourceClient: sourceClient
        )
    }

    public static func parseFormat(_ dict: [String: Any], defaultMuxed: Bool) -> StreamFormat? {
        // Only accept direct non-ciphered HTTPS URLs (no DRM / Widevine / signatureCipher)
        guard let urlString = J.string(dict["url"]),
              let url = URL(string: urlString),
              dict["drmFamilies"] == nil else {
            return nil
        }
        let itag = J.int(dict["itag"]) ?? 0
        let mime = J.string(dict["mimeType"]) ?? ""
        let lowerMime = mime.lowercased()
        let hasVideo = defaultMuxed || lowerMime.hasPrefix("video/")
        let hasAudio = defaultMuxed || lowerMime.hasPrefix("audio/")
        let qualityLabel = J.string(dict["qualityLabel"]) ?? ""
        let height = J.int(dict["height"]) ?? 0
        let width = J.int(dict["width"]) ?? 0
        let bitrate = J.int(dict["bitrate"]) ?? 0
        let fps = J.int(dict["fps"]) ?? 0
        let contentLength = J.int64(dict["contentLength"])
        let audioQuality = J.string(dict["audioQuality"])
        let lang = J.string(J.at(dict, "audioTrack", "id")).map { String($0.prefix(2)) }

        return StreamFormat(
            itag: itag,
            url: url,
            mimeType: mime,
            qualityLabel: qualityLabel,
            height: height,
            width: width,
            bitrate: bitrate,
            fps: fps,
            hasVideo: hasVideo,
            hasAudio: hasAudio,
            contentLength: contentLength,
            audioQuality: audioQuality,
            languageCode: lang
        )
    }

    /// Parses an HLS master playlist (.m3u8) into selectable quality variants for manual quality locking.
    public static func parseHLSMasterPlaylist(_ text: String, baseURL: URL) -> [StreamFormat] {
        var variants: [StreamFormat] = []
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        var i = 0
        while i < lines.count {
            let line = lines[i]
            if line.hasPrefix("#EXT-X-STREAM-INF:") {
                let attrs = String(line.dropFirst("#EXT-X-STREAM-INF:".count))
                var width = 0
                var height = 0
                var bandwidth = 0
                var fps = 30
                for part in attrs.split(separator: ",") {
                    let kv = part.split(separator: "=", maxSplits: 1)
                    guard kv.count == 2 else { continue }
                    let key = kv[0].trimmingCharacters(in: .whitespaces)
                    let val = kv[1].trimmingCharacters(in: CharacterSet(charactersIn: " \""))
                    if key == "BANDWIDTH" { bandwidth = Int(val) ?? 0 }
                    if key == "FRAME-RATE" { fps = Int((Double(val) ?? 30).rounded()) }
                    if key == "RESOLUTION" {
                        let dims = val.split(separator: "x")
                        if dims.count == 2 {
                            width = Int(dims[0]) ?? 0
                            height = Int(dims[1]) ?? 0
                        }
                    }
                }
                if i + 1 < lines.count {
                    let next = lines[i + 1]
                    if !next.isEmpty && !next.hasPrefix("#"),
                       let variantURL = URL(string: next, relativeTo: baseURL)?.absoluteURL {
                        let label = height > 0 ? "\(height)p" : "\(max(bandwidth / 1000, 1))k"
                        variants.append(StreamFormat(
                            itag: 0,
                            url: variantURL,
                            mimeType: "application/x-mpegURL",
                            qualityLabel: label,
                            height: height,
                            width: width,
                            bitrate: bandwidth,
                            fps: fps,
                            hasVideo: true,
                            hasAudio: true,
                            isHLSVariant: true
                        ))
                    }
                }
            }
            i += 1
        }
        // Deduplicate by height keeping highest bitrate
        var bestByHeight: [Int: StreamFormat] = [:]
        for v in variants {
            if let existing = bestByHeight[v.height] {
                if v.bitrate > existing.bitrate { bestByHeight[v.height] = v }
            } else {
                bestByHeight[v.height] = v
            }
        }
        return bestByHeight.values.sorted { $0.height > $1.height }
    }

    // MARK: - Next Response (Related Videos, Full Description, Likes, Chapters, Comments Token)

    public static func enrichDetail(_ detail: inout VideoDetail, withNextJSON json: [String: Any]) {
        // Channel avatar & subscriber count
        if let owner = J.collectAll(named: "videoOwnerRenderer", in: json).first {
            if let avatar = J.bestThumbnailURL(owner["thumbnail"]) {
                detail.channelAvatarURL = avatar
            }
            if let subs = J.text(owner["subscriberCountText"]) {
                detail.subscriberCountText = subs
            }
            if detail.channelId.isEmpty,
               let cid = J.string(J.at(owner, "navigationEndpoint", "browseEndpoint", "browseId")) {
                detail.channelId = cid
            }
        }

        // Like count from primary info
        if let primary = J.collectAll(named: "videoPrimaryInfoRenderer", in: json).first {
            if let dateText = J.text(primary["dateText"]), !dateText.isEmpty {
                detail.publishedDateText = dateText
            }
            if let viewStr = J.text(J.at(primary, "viewCount", "videoViewCountRenderer", "viewCount")), !viewStr.isEmpty {
                detail.viewCountText = viewStr
            }
            // Attempt to extract like count from segmentedLikeDislikeButtonViewModel
            for toggle in J.collectAll(named: "likeButtonViewModel", in: primary) {
                if let a11y = J.string(J.at(toggle, "likeButtonViewModel", "toggleButtonViewModel", "toggleButtonViewModel", "defaultButtonViewModel", "buttonViewModel", "title")) {
                    let parsed = parseCompactNumber(a11y)
                    if parsed > 0 { detail.likeCount = parsed }
                }
            }
            if detail.likeCount == 0 {
                for btn in J.collectAll(named: "segmentedLikeDislikeButtonRenderer", in: primary) {
                    if let label = J.string(J.at(btn, "likeButton", "toggleButtonRenderer", "defaultText", "accessibility", "accessibilityData", "label")) {
                        let parsed = parseCompactNumber(label)
                        if parsed > 0 { detail.likeCount = parsed }
                    }
                }
            }
        }

        // Full description from secondary info
        if let secondary = J.collectAll(named: "videoSecondaryInfoRenderer", in: json).first {
            if let desc = J.text(secondary["attributedDescription"]) ?? J.text(secondary["description"]), !desc.isEmpty {
                detail.description = desc
            }
        }

        // Structured chapters from macroMarkersListItemRenderer
        let markerRenderers = J.collectAll(named: "macroMarkersListItemRenderer", in: json)
        var parsedChapters: [VideoChapter] = []
        for m in markerRenderers {
            guard let title = J.text(m["title"]) else { continue }
            let timeStr = J.text(m["timeDescription"]) ?? "0:00"
            let start = Formatters.parseDurationText(timeStr)
            let thumb = J.bestThumbnailURL(m["thumbnail"])
            if !parsedChapters.contains(where: { abs($0.startSeconds - start) < 1 && $0.title == title }) {
                parsedChapters.append(VideoChapter(title: title, startSeconds: start, thumbnailURL: thumb))
            }
        }
        if !parsedChapters.isEmpty {
            detail.chapters = parsedChapters.sorted { $0.startSeconds < $1.startSeconds }
        } else if detail.chapters.isEmpty {
            detail.chapters = parseChaptersFromDescription(detail.description)
        }

        // Related videos
        var related: [VideoItem] = []
        var seen = Set<String>([detail.id])
        for c in J.collectAll(named: "compactVideoRenderer", in: json) {
            if let v = parseVideoRenderer(c), !seen.contains(v.id) {
                seen.insert(v.id)
                related.append(v)
            }
        }
        for lockup in J.collectAll(named: "lockupViewModel", in: json) {
            if let v = parseLockupViewModel(lockup), !seen.contains(v.id) {
                seen.insert(v.id)
                related.append(v)
            }
        }
        detail.relatedVideos = related

        // Comments continuation token
        for section in J.collectAll(named: "itemSectionRenderer", in: json) {
            let sid = J.string(section["sectionIdentifier"]) ?? ""
            if sid.contains("comment") {
                if let token = extractContinuationToken(in: section) {
                    detail.commentsContinuation = token
                    break
                }
            }
        }
    }

    // MARK: - Comments

    public static func parseComments(from json: [String: Any]) -> (comments: [CommentItem], continuation: String?) {
        var comments: [CommentItem] = []
        var seen = Set<String>()

        // Classic commentRenderer
        for thread in J.collectAll(named: "commentThreadRenderer", in: json) {
            if let cDict = J.dict(J.at(thread, "comment", "commentRenderer")) {
                if let item = parseCommentRenderer(cDict, thread: thread), !seen.contains(item.id) {
                    seen.insert(item.id)
                    comments.append(item)
                }
            }
        }

        // Modern commentEntityPayload fallback
        if comments.isEmpty {
            for entity in J.collectAll(named: "commentEntityPayload", in: json) {
                if let item = parseCommentEntity(entity), !seen.contains(item.id) {
                    seen.insert(item.id)
                    comments.append(item)
                }
            }
        }

        let continuation = extractContinuationToken(in: json)
        return (comments, continuation)
    }

    private static func parseCommentRenderer(_ c: [String: Any], thread: [String: Any]) -> CommentItem? {
        guard let id = J.string(c["commentId"]) else { return nil }
        let author = J.text(c["authorText"]) ?? "User"
        let avatar = J.bestThumbnailURL(c["authorThumbnail"])
        let text = J.text(c["contentText"]) ?? ""
        let published = J.text(c["publishedTimeText"]) ?? ""
        let likes = J.text(c["voteCount"]) ?? ""
        let replyCount = J.int(c["replyCount"]) ?? 0
        let isPinned = c["pinnedCommentBadge"] != nil
        let isOwner = J.bool(c["authorIsChannelOwner"]) ?? false
        let isHearted = J.at(c, "actionButtons", "commentActionButtonsRenderer", "creatorHeart") != nil
        let repliesToken = extractContinuationToken(in: J.dict(thread["replies"]))

        return CommentItem(
            id: id,
            authorName: author,
            authorAvatarURL: avatar,
            text: text,
            publishedText: published,
            likeCountText: likes,
            replyCount: replyCount,
            isPinned: isPinned,
            isHearted: isHearted,
            isAuthorChannelOwner: isOwner,
            repliesContinuation: repliesToken
        )
    }

    private static func parseCommentEntity(_ entity: [String: Any]) -> CommentItem? {
        let props = J.dict(entity["properties"]) ?? [:]
        guard let id = J.string(props["commentId"]) else { return nil }
        let authorDict = J.dict(entity["author"]) ?? [:]
        let toolbar = J.dict(entity["toolbar"]) ?? [:]
        let authorName = J.string(authorDict["displayName"]) ?? "User"
        let avatar = J.string(authorDict["avatarThumbnailUrl"]).flatMap(URL.init(string:))
        let text = J.string(J.at(props, "content", "content")) ?? ""
        let published = J.string(props["publishedTime"]) ?? ""
        let likes = J.string(toolbar["likeCountNotliked"]) ?? J.string(toolbar["likeCountLiked"]) ?? ""
        let repliesStr = J.string(toolbar["replyCount"]) ?? "0"
        let isOwner = J.bool(authorDict["isCreator"]) ?? false

        return CommentItem(
            id: id,
            authorName: authorName,
            authorAvatarURL: avatar,
            text: text,
            publishedText: published,
            likeCountText: likes.trimmingCharacters(in: .whitespaces),
            replyCount: Int(repliesStr) ?? 0,
            isAuthorChannelOwner: isOwner
        )
    }

    // MARK: - Channel & Playlist

    public static func parseChannel(from json: [String: Any], channelId: String) -> ChannelDetail {
        var name = "Channel"
        var handle = ""
        var avatar: URL?
        var banner: URL?
        var subs = ""
        var videoCount = ""
        var desc = ""

        if let meta = J.dict(J.at(json, "metadata", "channelMetadataRenderer")) {
            name = J.string(meta["title"]) ?? name
            desc = J.string(meta["description"]) ?? ""
            avatar = J.bestThumbnailURL(meta["avatar"])
        }
        if let header = J.dict(J.at(json, "header", "c4TabbedHeaderRenderer")) {
            name = J.string(header["title"]) ?? name
            handle = J.text(header["channelHandleText"]) ?? ""
            subs = J.text(header["subscriberCountText"]) ?? ""
            videoCount = J.text(header["videosCountText"]) ?? ""
            avatar = avatar ?? J.bestThumbnailURL(header["avatar"])
            banner = J.bestThumbnailURL(header["banner"])
        }
        if let pageHeader = J.dict(J.at(json, "header", "pageHeaderRenderer")) {
            let vm = J.dict(J.at(pageHeader, "content", "pageHeaderViewModel"))
            if let t = J.string(J.at(vm, "title", "dynamicTextViewModel", "text", "content")) { name = t }
            if avatar == nil {
                avatar = J.bestThumbnailURL(J.at(vm, "image", "decoratedAvatarViewModel", "avatar", "avatarViewModel", "image", "sources"))
            }
            if banner == nil {
                banner = J.bestThumbnailURL(J.at(vm, "banner", "imageBannerViewModel", "image", "sources"))
            }
            if let rows = J.array(J.at(vm, "metadata", "contentMetadataViewModel", "metadataRows")) as? [[String: Any]] {
                for row in rows {
                    if let parts = J.array(row["metadataParts"]) as? [[String: Any]] {
                        for part in parts {
                            let content = J.string(J.at(part, "text", "content")) ?? ""
                            if content.hasPrefix("@") { handle = content }
                            else if content.lowercased().contains("subscriber") { subs = content }
                            else if content.lowercased().contains("video") { videoCount = content }
                        }
                    }
                }
            }
        }

        let feed = parseFeedPage(from: json)
        var playlists: [PlaylistSummary] = []
        for p in J.collectAll(named: "gridPlaylistRenderer", in: json) {
            if let pid = J.string(p["playlistId"]) {
                let ptitle = J.text(p["title"]) ?? "Playlist"
                let pthumb = J.bestThumbnailURL(p["thumbnail"])
                let pcount = J.text(p["videoCountText"]) ?? ""
                playlists.append(PlaylistSummary(id: pid, title: ptitle, authorName: name, thumbnailURL: pthumb, videoCountText: pcount))
            }
        }

        return ChannelDetail(
            id: channelId,
            name: name,
            handle: handle,
            avatarURL: avatar,
            bannerURL: banner,
            subscriberCountText: subs,
            videoCountText: videoCount,
            description: desc,
            videos: feed.videos,
            shorts: feed.shorts,
            playlists: playlists,
            videosContinuation: feed.continuation
        )
    }

    public static func parsePlaylist(from json: [String: Any], playlistId: String) -> PlaylistDetail {
        let meta = J.dict(J.at(json, "metadata", "playlistMetadataRenderer"))
        let title = J.string(meta?["title"]) ?? "Playlist"
        let desc = J.string(meta?["description"]) ?? ""
        var author = ""
        var countText = ""
        if let header = J.dict(J.at(json, "header", "playlistHeaderRenderer")) {
            author = J.text(header["ownerText"]) ?? ""
            countText = J.text(header["numVideosText"]) ?? ""
        }
        var videos: [VideoItem] = []
        var seen = Set<String>()
        for pv in J.collectAll(named: "playlistVideoRenderer", in: json) {
            guard let id = J.string(pv["videoId"]), !seen.contains(id) else { continue }
            seen.insert(id)
            let vTitle = J.text(pv["title"]) ?? "Video"
            let chName = J.text(pv["shortBylineText"]) ?? author
            let chId = J.string(J.at(pv, "shortBylineText", "runs", "0", "navigationEndpoint", "browseEndpoint", "browseId")) ?? ""
            let durText = J.text(pv["lengthText"]) ?? ""
            let durSec = J.double(pv["lengthSeconds"]) ?? Formatters.parseDurationText(durText)
            let thumb = J.bestThumbnailURL(pv["thumbnail"])
            let info = J.text(pv["videoInfo"]) ?? ""
            videos.append(VideoItem(
                id: id,
                title: vTitle,
                channelName: chName,
                channelId: chId,
                thumbnailURL: thumb,
                durationText: durText,
                durationSeconds: durSec,
                viewCountText: info
            ))
        }
        let thumb = videos.first?.thumbnailURL
        return PlaylistDetail(
            id: playlistId,
            title: title,
            authorName: author,
            description: desc,
            videoCountText: countText.isEmpty ? "\(videos.count) videos" : countText,
            thumbnailURL: thumb,
            videos: videos,
            continuation: extractContinuationToken(in: json)
        )
    }

    // MARK: - Helpers

    public static func parseVideoRenderer(_ r: [String: Any]) -> VideoItem? {
        guard let id = J.string(r["videoId"]), id.count == 11 else { return nil }
        guard let title = J.text(r["title"]), !title.isEmpty else { return nil }

        let channelName = J.text(r["ownerText"]) ?? J.text(r["shortBylineText"]) ?? J.text(r["longBylineText"]) ?? ""
        let channelId = J.string(J.at(r, "ownerText", "runs", "0", "navigationEndpoint", "browseEndpoint", "browseId"))
            ?? J.string(J.at(r, "shortBylineText", "runs", "0", "navigationEndpoint", "browseEndpoint", "browseId"))
            ?? J.string(J.at(r, "longBylineText", "runs", "0", "navigationEndpoint", "browseEndpoint", "browseId"))
            ?? ""
        let avatar = J.bestThumbnailURL(J.at(r, "channelThumbnailSupportedRenderers", "channelThumbnailWithLinkRenderer", "thumbnail"))
            ?? J.bestThumbnailURL(r["channelThumbnail"])
        let thumb = J.bestThumbnailURL(r["thumbnail"])
        let durationText = J.text(r["lengthText"]) ?? ""
        let durationSeconds = Formatters.parseDurationText(durationText)
        let views = J.text(r["shortViewCountText"]) ?? J.text(r["viewCountText"]) ?? ""
        let published = J.text(r["publishedTimeText"]) ?? ""
        let snippet = J.text(J.at(r, "detailedMetadataSnippets", "0", "snippetText")) ?? J.text(r["descriptionSnippet"]) ?? ""

        let badges = J.array(r["badges"]) as? [[String: Any]] ?? []
        let isLive = durationText.isEmpty && badges.contains {
            (J.string(J.at($0, "metadataBadgeRenderer", "style")) ?? "").contains("LIVE") ||
            (J.string(J.at($0, "metadataBadgeRenderer", "label")) ?? "").uppercased() == "LIVE"
        }

        let navURL = J.string(J.at(r, "navigationEndpoint", "commandMetadata", "webCommandMetadata", "url")) ?? ""
        let isShort = navURL.contains("/shorts/") || (durationSeconds > 0 && durationSeconds <= 60 && title.lowercased().contains("#short"))

        return VideoItem(
            id: id,
            title: title,
            channelName: channelName,
            channelId: channelId,
            channelAvatarURL: avatar,
            thumbnailURL: thumb,
            durationText: isLive ? "LIVE" : durationText,
            durationSeconds: durationSeconds,
            viewCountText: views,
            publishedText: published,
            isLive: isLive,
            isShort: isShort,
            descriptionSnippet: snippet
        )
    }

    private static func parseReelRenderer(_ r: [String: Any]) -> VideoItem? {
        guard let id = J.string(r["videoId"]), id.count == 11 else { return nil }
        let title = J.text(r["headline"]) ?? "Short"
        let views = J.text(r["viewCountText"]) ?? ""
        let thumb = J.bestThumbnailURL(r["thumbnail"])
        return VideoItem(id: id, title: title, thumbnailURL: thumb, durationText: "SHORT", durationSeconds: 60, viewCountText: views, isShort: true)
    }

    private static func parseShortsLockup(_ r: [String: Any]) -> VideoItem? {
        guard let entityId = J.string(r["entityId"]) else { return nil }
        let videoId = J.string(J.at(r, "onTap", "innertubeCommand", "reelWatchEndpoint", "videoId"))
            ?? entityId.replacingOccurrences(of: "shorts-shelf-item-", with: "")
        guard videoId.count == 11 else { return nil }
        let title = J.string(J.at(r, "overlayMetadata", "primaryText", "content")) ?? "Short"
        let views = J.string(J.at(r, "overlayMetadata", "secondaryText", "content")) ?? ""
        let thumb = J.bestThumbnailURL(J.at(r, "thumbnail", "sources")) ?? J.bestThumbnailURL(r["thumbnailViewModel"])
        return VideoItem(id: videoId, title: title, thumbnailURL: thumb, durationText: "SHORT", durationSeconds: 60, viewCountText: views, isShort: true)
    }

    private static func parseLockupViewModel(_ l: [String: Any]) -> VideoItem? {
        let type = J.string(l["contentType"]) ?? ""
        guard type.isEmpty || type.contains("VIDEO") else { return nil }
        guard let id = J.string(l["contentId"]), id.count == 11 else { return nil }
        guard let title = J.string(J.at(l, "metadata", "lockupMetadataViewModel", "title", "content")), !title.isEmpty else { return nil }
        let thumb = J.bestThumbnailURL(J.at(l, "contentImage", "thumbnailViewModel", "image", "sources"))
        let rows = J.array(J.at(l, "metadata", "lockupMetadataViewModel", "metadata", "contentMetadataViewModel", "metadataRows")) as? [[String: Any]] ?? []
        var channelName = ""
        var views = ""
        var published = ""
        if let firstRow = rows.first, let parts = J.array(firstRow["metadataParts"]) as? [[String: Any]] {
            channelName = J.string(J.at(parts.first, "text", "content")) ?? ""
        }
        if rows.count > 1, let parts = J.array(rows[1]["metadataParts"]) as? [[String: Any]] {
            if let p0 = parts.first { views = J.string(J.at(p0, "text", "content")) ?? "" }
            if parts.count > 1 { published = J.string(J.at(parts[1], "text", "content")) ?? "" }
        }
        let avatar = J.bestThumbnailURL(J.at(l, "metadata", "lockupMetadataViewModel", "image", "decoratedAvatarViewModel", "avatar", "avatarViewModel", "image", "sources"))
        var durationText = ""
        for ov in J.collectAll(named: "thumbnailBadgeViewModel", in: l) {
            if let t = J.string(ov["text"]), !t.isEmpty { durationText = t; break }
        }
        let isLive = durationText.uppercased() == "LIVE"
        return VideoItem(
            id: id,
            title: title,
            channelName: channelName,
            channelAvatarURL: avatar,
            thumbnailURL: thumb,
            durationText: durationText,
            durationSeconds: Formatters.parseDurationText(durationText),
            viewCountText: views,
            publishedText: published,
            isLive: isLive
        )
    }

    public static func parseChaptersFromDescription(_ description: String) -> [VideoChapter] {
        guard !description.isEmpty else { return [] }
        let pattern = #"^\s*(?:(\d{1,2}):)?(\d{1,2}):(\d{2})\s*[-–—:|•]?\s*(.+?)\s*$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else { return [] }
        let nsRange = NSRange(description.startIndex..., in: description)
        var chapters: [VideoChapter] = []
        for match in regex.matches(in: description, range: nsRange) {
            let h = Range(match.range(at: 1), in: description).flatMap { Double(description[$0]) } ?? 0
            let m = Range(match.range(at: 2), in: description).flatMap { Double(description[$0]) } ?? 0
            let s = Range(match.range(at: 3), in: description).flatMap { Double(description[$0]) } ?? 0
            guard let titleRange = Range(match.range(at: 4), in: description) else { continue }
            let title = String(description[titleRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, title.count <= 90 else { continue }
            let sec = h * 3600 + m * 60 + s
            chapters.append(VideoChapter(title: title, startSeconds: sec))
        }
        return chapters.count >= 2 ? chapters.sorted { $0.startSeconds < $1.startSeconds } : []
    }

    public static func extractContinuationToken(in node: Any?) -> String? {
        for item in J.collectAll(named: "continuationItemRenderer", in: node) {
            if let token = J.string(J.at(item, "continuationEndpoint", "continuationCommand", "token")), !token.isEmpty {
                return token
            }
        }
        for nextData in J.collectAll(named: "nextContinuationData", in: node) {
            if let token = J.string(nextData["continuation"]), !token.isEmpty {
                return token
            }
        }
        return nil
    }

    private static func parseCompactNumber(_ raw: String) -> Int64 {
        let lower = raw.lowercased().replacingOccurrences(of: ",", with: "")
        let pattern = #"(\d+(?:\.\d+)?)\s*([kmb])?"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
              let numRange = Range(match.range(at: 1), in: lower),
              let base = Double(lower[numRange]) else { return 0 }
        var mult = 1.0
        if let suffixRange = Range(match.range(at: 2), in: lower) {
            switch lower[suffixRange] {
            case "k": mult = 1_000
            case "m": mult = 1_000_000
            case "b": mult = 1_000_000_000
            default: break
            }
        }
        return Int64((base * mult).rounded())
    }
}
