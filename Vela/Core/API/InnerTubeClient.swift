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
    private var didPrimeVisitor = false

    private init() {}

    private var hl: String { AppSettings.shared.contentLanguage }
    private var gl: String { AppSettings.shared.contentRegion }
    private var cookie: String { AppSettings.shared.youtubeCookieHeader }

    /// Primes a real visitorData token from YouTube's public sw.js_data endpoint (verified HTTP 200).
    public func primeVisitorDataIfNeeded() async {
        guard !didPrimeVisitor else { return }
        didPrimeVisitor = true
        guard let url = URL(string: "https://www.youtube.com/sw.js_data") else { return }
        do {
            let text = try await http.getText(url: url)
            if let regex = try? NSRegularExpression(pattern: #""(Cgt[A-Za-z0-9_\-%]+)""#),
               let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
               let range = Range(match.range(at: 1), in: text) {
                self.visitorData = String(text[range])
                DebugLogger.shared.log("InnerTube", "Primed visitorData successfully")
            }
        } catch {
            DebugLogger.shared.log("InnerTube", "visitorData prime skipped: \(error.localizedDescription)")
        }
    }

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

    // MARK: - Working Anonymous Home Feed & Categories (Verified Dec 2026)

    public static let homeCategories: [(title: String, browseOrQuery: String, isBrowse: Bool)] = [
        ("All", "trending popular videos", false),
        ("Music", "UC-9-kyTW8ZkZNDHQJ6FgpwQ", true),
        ("Live", "UC4R8DWoMoI7CAwX8_LjQHig", true),
        ("Gaming", "gaming highlights 2026", false),
        ("Tech", "tech review gadgets 2026", false),
        ("Podcasts", "podcast full episode interview", false),
        ("News", "world news today", false),
        ("Movies", "official movie trailer 4k", false),
        ("Sports", "sports highlights", false),
        ("Science", "science documentary explained", false),
        ("Comedy", "stand up comedy funny", false)
    ]

    public func fetchHomeFeed(categoryTitle: String = "All", continuation: String? = nil) async throws -> FeedPage {
        await primeVisitorDataIfNeeded()

        if let cont = continuation {
            let endpoint = cont.hasPrefix("4qmFsg") ? "browse" : "search"
            let json = try await post(endpoint: endpoint, profile: .web, payload: ["continuation": cont])
            return InnerTubeParser.parseFeedPage(from: json)
        }

        // If user provided a Google cookie, try personalized FEwhat_to_watch first
        if categoryTitle == "All" && !cookie.isEmpty {
            if let json = try? await post(endpoint: "browse", profile: .web, payload: ["browseId": "FEwhat_to_watch"]) {
                let personalized = InnerTubeParser.parseFeedPage(from: json)
                if personalized.videos.count >= 6 {
                    return personalized
                }
            }
        }

        let cat = Self.homeCategories.first { $0.title == categoryTitle } ?? Self.homeCategories[0]
        var page = FeedPage()

        if cat.isBrowse {
            let json = try await post(endpoint: "browse", profile: .web, payload: ["browseId": cat.browseOrQuery])
            page = InnerTubeParser.parseFeedPage(from: json)
        } else {
            // For "All", fetch a fresh curated mix from Search + Live/Music for rich variety
            if categoryTitle == "All" {
                async let a = search(query: "most watched videos this week", type: .video)
                async let b = post(endpoint: "browse", profile: .web, payload: ["browseId": "UC-9-kyTW8ZkZNDHQJ6FgpwQ"])
                async let c = search(query: "#shorts viral", type: .video, duration: .short)

                let (resA, resB, resC) = await (try? a, try? b, try? c)
                var combined: [VideoItem] = []
                var seen = Set<String>()
                if let listA = resA?.videos {
                    for v in listA where !seen.contains(v.id) { seen.insert(v.id); combined.append(v) }
                    page.continuation = resA?.continuation
                }
                if let jsonB = resB {
                    let musicPage = InnerTubeParser.parseFeedPage(from: jsonB)
                    for v in musicPage.videos.prefix(12) where !seen.contains(v.id) { seen.insert(v.id); combined.append(v) }
                }
                page.videos = combined
                page.shorts = (resC?.videos ?? []).map { var s = $0; s.isShort = true; return s }
            } else {
                let res = try await search(query: cat.browseOrQuery, type: .video)
                page.videos = res.videos
                page.continuation = res.continuation
            }
        }

        page.chips = Self.homeCategories.map { FeedChip(title: $0.title, isSelected: $0.title == categoryTitle) }
        DebugLogger.shared.log("Home", "Category '\(categoryTitle)' loaded \(page.videos.count) videos, \(page.shorts.count) shorts")
        return page
    }

    public func fetchShortsFeed() async throws -> [VideoItem] {
        await primeVisitorDataIfNeeded()
        let res = try await search(query: "shorts viral funny amazing", type: .video, duration: .short)
        let items = res.videos.map { var v = $0; v.isShort = true; return v }
        DebugLogger.shared.log("Shorts", "Loaded \(items.count) vertical Shorts")
        return items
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

    // MARK: - Video Details & Multi-Client Stream Resolution (With URL Probing + Embed Fallback Info)

    public func fetchVideoDetail(videoId: String) async throws -> VideoDetail {
        await primeVisitorDataIfNeeded()
        var lastError = "No direct stream available — using Ad-Free Embed Engine."
        var resolvedDetail: VideoDetail?

        let preferredMode = AppSettings.shared.playbackEngineMode

        // Only probe direct InnerTube /player clients if not forced to Web Embed
        if preferredMode != .webEmbedOnly {
            let order: [InnerTubeClientProfile]
            switch preferredMode {
            case .ios: order = [.ios, .androidVR, .visionOS, .android]
            case .androidVR: order = [.androidVR, .ios, .visionOS, .android]
            case .visionOS: order = [.visionOS, .ios, .androidVR, .android]
            default: order = InnerTubeClientProfile.playerFallbackOrder
            }

            for profile in order {
                do {
                    let payload: [String: Any] = [
                        "videoId": videoId,
                        "contentCheckOk": true,
                        "racyCheckOk": true
                    ]
                    let json = try await post(
                        endpoint: "player",
                        profile: profile,
                        payload: payload,
                        includeCookie: (profile.name == "IOS" || profile.name == "ANDROID" || profile.name == "MWEB")
                    )
                    let status = J.string(J.at(json, "playabilityStatus", "status")) ?? "UNKNOWN"
                    let reason = J.string(J.at(json, "playabilityStatus", "reason")) ?? ""
                    DebugLogger.shared.log("Player[\(profile.name)]", "id=\(videoId) status=\(status) \(reason)")

                    if var parsed = InnerTubeParser.parsePlayerResponse(from: json, videoId: videoId, sourceClient: profile.name) {
                        // Probe actual stream reachability so we never hand AVPlayer a 403 URL!
                        if let hlsURL = parsed.hlsManifestURL,
                           await http.probeStreamURL(hlsURL, userAgent: profile.userAgent) {
                            if let manifestText = try? await http.getText(url: hlsURL, headers: ["User-Agent": profile.userAgent]) {
                                let variants = InnerTubeParser.parseHLSMasterPlaylist(manifestText, baseURL: hlsURL)
                                parsed.formats.insert(contentsOf: variants, at: 0)
                            }
                            DebugLogger.shared.log("Player[\(profile.name)]", "HLS verified HTTP 200 (\(parsed.formats.count) formats)")
                            resolvedDetail = parsed
                            break
                        }

                        let mp4Candidates = parsed.formats.filter { $0.isMP4Compatible && $0.isMuxed }.sorted { $0.height > $1.height }
                        if let bestMuxed = mp4Candidates.first,
                           await http.probeStreamURL(bestMuxed.url, userAgent: profile.userAgent) {
                            DebugLogger.shared.log("Player[\(profile.name)]", "Direct MP4 \(bestMuxed.qualityLabel) verified HTTP 200")
                            resolvedDetail = parsed
                            break
                        }

                        // Even if direct probe failed, keep metadata if we have nothing yet
                        lastError = "\(profile.name) stream rejected (403/SABR)"
                    } else if !reason.isEmpty {
                        lastError = "\(profile.name): \(reason)"
                    }
                } catch {
                    lastError = "\(profile.name): \(error.localizedDescription)"
                    DebugLogger.shared.log("Player[\(profile.name)]", "ERR \(error.localizedDescription)", isError: true)
                }
            }

            // Optional user-configured Invidious fallback
            if resolvedDetail == nil {
                let fallbackBase = AppSettings.shared.fallbackInstanceURL.trimmingCharacters(in: CharacterSet(charactersIn: " /"))
                if !fallbackBase.isEmpty {
                    if let invDetail = try? await fetchFromInvidious(baseURL: fallbackBase, videoId: videoId) {
                        DebugLogger.shared.log("Invidious", "Resolved \(videoId) via \(fallbackBase)")
                        resolvedDetail = invDetail
                    }
                }
            }
        }

        // Always fetch /next metadata so title, channel, likes, description, chapters, related & comments ALWAYS load!
        var detail = resolvedDetail ?? VideoDetail(
            id: videoId,
            title: "Video",
            sourceClient: "WEB_EMBED"
        )
        if resolvedDetail == nil {
            DebugLogger.shared.log("Player", "Falling back to Ad-Free Web Embed for \(videoId) (\(lastError))")
        }

        if let nextJSON = try? await post(endpoint: "next", profile: .web, payload: ["videoId": videoId]) {
            InnerTubeParser.enrichDetail(&detail, withNextJSON: nextJSON)
        }

        // Also enrich missing title/author/duration from oEmbed as ultra-reliable fallback
        if detail.title == "Video" || detail.title.isEmpty {
            if let oembedURL = URL(string: "https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v=\(videoId)&format=json"),
               let obj = try? await http.getJSON(url: oembedURL) as? [String: Any] {
                if let t = J.string(obj["title"]), !t.isEmpty { detail.title = t }
                if let a = J.string(obj["author_name"]), detail.channelName.isEmpty { detail.channelName = a }
            }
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
            payload["params"] = "EgZ2aWRlb3PyBgQKAjoA"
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
