import Foundation

public enum InnerTubeError: LocalizedError {
    case streamUnavailable(String)
    case invalidEndpoint

    public var errorDescription: String? {
        switch self {
        case .streamUnavailable(let msg): return msg
        case .invalidEndpoint: return "Invalid API endpoint."
        }
    }
}

public final class InnerTubeClient {
    public static let shared = InnerTubeClient()
    private let baseURL = "https://www.youtube.com/youtubei/v1"
    private let http = HTTPClient.shared
    private var visitorData: String?

    private init() {}

    private var hl: String { AppSettings.shared.contentLanguage }
    private var gl: String { AppSettings.shared.contentRegion }
    private var cookie: String { AppSettings.shared.youtubeCookieHeader }

    // MARK: - Core Request

    private func post(
        endpoint: String,
        profile: InnerTubeClientProfile = .web,
        payload: [String: Any],
        includeCookie: Bool = true
    ) async throws -> [String: Any] {
        guard let url = URL(string: "\(baseURL)/\(endpoint)?prettyPrint=false") else {
            throw InnerTubeError.invalidEndpoint
        }
        var body = payload
        body["context"] = profile.context(hl: hl, gl: gl, visitorData: visitorData)
        let headers = profile.headers(
            visitorData: visitorData,
            cookieHeader: includeCookie && !cookie.isEmpty ? cookie : nil
        )
        let json = try await http.postJSON(url: url, body: body, headers: headers)
        if let vd = J.string(J.at(json, "responseContext", "visitorData")), !vd.isEmpty {
            self.visitorData = vd
        }
        return json
    }

    // MARK: - Home / Trending / Shorts

    public func fetchHomeFeed(continuation: String? = nil) async throws -> FeedPage {
        var payload: [String: Any] = [:]
        if let continuation = continuation {
            payload["continuation"] = continuation
        } else {
            payload["browseId"] = "FEwhat_to_watch"
        }
        let json = try await post(endpoint: "browse", profile: .web, payload: payload)
        var page = InnerTubeParser.parseFeedPage(from: json)
        // If anonymous home is sparse (common on fresh IPs), augment with trending
        if continuation == nil && page.videos.count < 4 {
            if let trending = try? await fetchTrendingFeed() {
                let existing = Set(page.videos.map(\.id))
                page.videos.append(contentsOf: trending.videos.filter { !existing.contains($0.id) })
                if page.shorts.isEmpty { page.shorts = trending.shorts }
            }
        }
        return page
    }

    public func fetchTrendingFeed(categoryParams: String? = nil) async throws -> FeedPage {
        var payload: [String: Any] = ["browseId": "FEtrending"]
        if let params = categoryParams { payload["params"] = params }
        let json = try await post(endpoint: "browse", profile: .web, payload: payload)
        return InnerTubeParser.parseFeedPage(from: json)
    }

    public func fetchShortsFeed() async throws -> [VideoItem] {
        // Fetch via browse/search targeting #shorts for reliable account-free Shorts feed
        if let home = try? await fetchHomeFeed(), home.shorts.count >= 5 {
            return home.shorts
        }
        let res = try await search(query: "#shorts", type: .video, sort: .viewCount, duration: .short)
        return res.videos.map { var v = $0; v.isShort = true; return v }
    }

    // MARK: - Search & Suggestions

    public func search(
        query: String,
        type: SearchFilterType = .all,
        sort: SearchSortOrder = .relevance,
        duration: SearchDurationFilter = .any,
        continuation: String? = nil
    ) async throws -> SearchResultsPage {
        var payload: [String: Any] = [:]
        if let continuation = continuation {
            payload["continuation"] = continuation
        } else {
            payload["query"] = query
            if let sp = duration.spParam ?? sort.spParam ?? type.spParam {
                payload["params"] = sp
            }
        }
        let json = try await post(endpoint: "search", profile: .web, payload: payload)
        return InnerTubeParser.parseSearchResults(from: json)
    }

    public func searchSuggestions(query: String) async throws -> [String] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty,
              let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://suggestqueries-clients6.youtube.com/complete/search?client=youtube&ds=yt&hl=\(hl)&gl=\(gl)&q=\(encoded)") else {
            return []
        }
        let text = try await http.getText(url: url)
        // Response is JSONP: window.google.ac.h([...])
        guard let start = text.firstIndex(of: "("),
              let end = text.lastIndex(of: ")"),
              start < end else { return [] }
        let jsonString = String(text[text.index(after: start)..<end])
        guard let data = jsonString.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [Any],
              arr.count > 1,
              let suggestions = arr[1] as? [[Any]] else {
            return []
        }
        return suggestions.compactMap { $0.first as? String }.prefix(10).map { $0 }
    }

    // MARK: - Video Details & Multi-Client Stream Extraction

    public func fetchVideoDetail(videoId: String) async throws -> VideoDetail {
        var lastError = "No playable non-DRM stream returned by YouTube."
        var resolvedDetail: VideoDetail?

        // 1. Try verified InnerTube client fallback chain
        for profile in InnerTubeClientProfile.playerFallbackOrder {
            do {
                let payload: [String: Any] = [
                    "videoId": videoId,
                    "contentCheckOk": true,
                    "racyCheckOk": true
                ]
                let json = try await post(endpoint: "player", profile: profile, payload: payload, includeCookie: profile.name == "IOS" || profile.name == "ANDROID")
                if var parsed = InnerTubeParser.parsePlayerResponse(from: json, videoId: videoId, sourceClient: profile.name) {
                    let hasPlayable = parsed.hlsManifestURL != nil || parsed.formats.contains { $0.isMP4Compatible }
                    if hasPlayable {
                        // Parse HLS master playlist variants if available
                        if let hlsURL = parsed.hlsManifestURL,
                           let manifestText = try? await http.getText(url: hlsURL) {
                            let variants = InnerTubeParser.parseHLSMasterPlaylist(manifestText, baseURL: hlsURL)
                            parsed.formats.insert(contentsOf: variants, at: 0)
                        }
                        resolvedDetail = parsed
                        break
                    }
                } else if let reason = J.string(J.at(json, "playabilityStatus", "reason")) {
                    lastError = reason
                }
            } catch {
                lastError = error.localizedDescription
            }
        }

        // 2. Optional user-configured Invidious / Piped fallback instance
        if resolvedDetail == nil {
            let fallbackBase = AppSettings.shared.fallbackInstanceURL.trimmingCharacters(in: CharacterSet(charactersIn: " /"))
            if !fallbackBase.isEmpty {
                if let invDetail = try? await fetchFromInvidious(baseURL: fallbackBase, videoId: videoId) {
                    resolvedDetail = invDetail
                }
            }
        }

        guard var detail = resolvedDetail else {
            throw InnerTubeError.streamUnavailable(lastError)
        }

        // 3. Enrich with /next metadata (full description, avatar, likes, chapters, related, comments token)
        if let nextJSON = try? await post(endpoint: "next", profile: .web, payload: ["videoId": videoId]) {
            InnerTubeParser.enrichDetail(&detail, withNextJSON: nextJSON)
        }

        return detail
    }

    private func fetchFromInvidious(baseURL: String, videoId: String) async throws -> VideoDetail {
        guard let url = URL(string: "\(baseURL)/api/v1/videos/\(videoId)") else {
            throw InnerTubeError.invalidEndpoint
        }
        guard let json = try await http.getJSON(url: url) as? [String: Any] else {
            throw VelaHTTPError.invalidJSON
        }
        let title = J.string(json["title"]) ?? "Video"
        let author = J.string(json["author"]) ?? ""
        let authorId = J.string(json["authorId"]) ?? ""
        let desc = J.string(json["description"]) ?? ""
        let views = J.int64(json["viewCount"]) ?? 0
        let likes = J.int64(json["likeCount"]) ?? 0
        let length = J.double(json["lengthSeconds"]) ?? 0
        let hls = J.string(json["hlsUrl"]).flatMap(URL.init(string:))
        var formats: [StreamFormat] = []
        if let fs = J.array(json["formatStreams"]) as? [[String: Any]] {
            for f in fs {
                if let uStr = J.string(f["url"]), let u = URL(string: uStr) {
                    let q = J.string(f["qualityLabel"]) ?? ""
                    let h = Int(q.filter(\.isNumber)) ?? 0
                    formats.append(StreamFormat(itag: J.int(f["itag"]) ?? 0, url: u, mimeType: J.string(f["type"]) ?? "video/mp4", qualityLabel: q, height: h, hasVideo: true, hasAudio: true))
                }
            }
        }
        if let af = J.array(json["adaptiveFormats"]) as? [[String: Any]] {
            for f in af {
                if let uStr = J.string(f["url"]), let u = URL(string: uStr) {
                    let type = J.string(f["type"]) ?? ""
                    let isAudio = type.hasPrefix("audio/")
                    let q = J.string(f["qualityLabel"]) ?? ""
                    let h = Int(q.filter(\.isNumber)) ?? 0
                    formats.append(StreamFormat(itag: J.int(f["itag"]) ?? 0, url: u, mimeType: type, qualityLabel: q, height: h, bitrate: J.int(f["bitrate"]) ?? 0, hasVideo: !isAudio, hasAudio: isAudio))
                }
            }
        }
        return VideoDetail(
            id: videoId,
            title: title,
            channelName: author,
            channelId: authorId,
            description: desc,
            viewCount: views,
            viewCountText: "\(Formatters.compactCount(views)) views",
            likeCount: likes,
            durationSeconds: length,
            hlsManifestURL: hls,
            formats: formats,
            chapters: InnerTubeParser.parseChaptersFromDescription(desc),
            sourceClient: "INVIDIOUS"
        )
    }

    // MARK: - Comments

    public func fetchComments(continuation: String) async throws -> (comments: [CommentItem], nextContinuation: String?) {
        let json = try await post(endpoint: "next", profile: .web, payload: ["continuation": continuation])
        let parsed = InnerTubeParser.parseComments(from: json)
        return (comments: parsed.comments, nextContinuation: parsed.continuation)
    }

    // MARK: - Channel & Playlist

    public func fetchChannel(channelId: String, continuation: String? = nil) async throws -> ChannelDetail {
        var payload: [String: Any] = [:]
        if let continuation = continuation {
            payload["continuation"] = continuation
        } else {
            payload["browseId"] = channelId
            payload["params"] = "EgZ2aWRlb3PyBgQKAjoA" // Videos tab
        }
        let json = try await post(endpoint: "browse", profile: .web, payload: payload)
        return InnerTubeParser.parseChannel(from: json, channelId: channelId)
    }

    public func fetchChannelLatestVideosRSS(channelId: String) async throws -> [VideoItem] {
        guard let url = URL(string: "https://www.youtube.com/feeds/videos.xml?channel_id=\(channelId)") else {
            return []
        }
        let xml = try await http.getText(url: url)
        return parseYouTubeRSS(xml: xml, channelId: channelId)
    }

    private func parseYouTubeRSS(xml: String, channelId: String) -> [VideoItem] {
        var items: [VideoItem] = []
        let entries = xml.components(separatedBy: "<entry>").dropFirst()
        for entry in entries {
            func extract(_ tag: String) -> String? {
                guard let start = entry.range(of: "<\(tag)>"),
                      let end = entry.range(of: "</\(tag)>", range: start.upperBound..<entry.endIndex) else { return nil }
                return String(entry[start.upperBound..<end.lowerBound])
                    .replacingOccurrences(of: "&amp;", with: "&")
                    .replacingOccurrences(of: "&quot;", with: "\"")
                    .replacingOccurrences(of: "&#39;", with: "'")
                    .replacingOccurrences(of: "&lt;", with: "<")
                    .replacingOccurrences(of: "&gt;", with: ">")
            }
            guard let id = extract("yt:videoId"), let title = extract("title") else { continue }
            let author = extract("name") ?? ""
            let publishedRaw = extract("published") ?? ""
            let pubShort = String(publishedRaw.prefix(10))
            items.append(VideoItem(
                id: id,
                title: title,
                channelName: author,
                channelId: channelId,
                publishedText: pubShort
            ))
        }
        return items
    }

    public func fetchPlaylist(playlistId: String) async throws -> PlaylistDetail {
        let browseId = playlistId.hasPrefix("VL") ? playlistId : "VL\(playlistId)"
        let json = try await post(endpoint: "browse", profile: .web, payload: ["browseId": browseId])
        return InnerTubeParser.parsePlaylist(from: json, playlistId: playlistId)
    }
}
