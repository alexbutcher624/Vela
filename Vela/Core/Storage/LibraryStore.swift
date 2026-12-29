import Foundation
import Combine
import SwiftUI

/// Local-first persistence for subscriptions, groups, watch history, playlists, and search history.
/// Works 100% offline with no Google account required.
public final class LibraryStore: ObservableObject {
    public static let shared = LibraryStore()

    @Published public private(set) var subscriptions: [LocalSubscription] = []
    @Published public private(set) var groups: [SubscriptionGroup] = []
    @Published public private(set) var history: [WatchHistoryEntry] = []
    @Published public private(set) var playlists: [LocalPlaylist] = []
    @Published public private(set) var searchHistory: [String] = []

    private let baseURL: URL
    private let fm = FileManager.default
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted]
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private init() {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.baseURL = docs.appendingPathComponent("VelaLibrary", isDirectory: true)
        try? fm.createDirectory(at: baseURL, withIntermediateDirectories: true)
        loadAll()
        ensureSystemPlaylists()
    }

    // MARK: - Subscriptions

    public func isSubscribed(channelId: String) -> Bool {
        guard !channelId.isEmpty else { return false }
        return subscriptions.contains { $0.id == channelId }
    }

    public func toggleSubscription(channelId: String, name: String, handle: String = "", avatarURL: URL? = nil, subscriberCountText: String = "") {
        guard !channelId.isEmpty else { return }
        if let idx = subscriptions.firstIndex(where: { $0.id == channelId }) {
            subscriptions.remove(at: idx)
        } else {
            let sub = LocalSubscription(id: channelId, name: name, handle: handle, avatarURL: avatarURL, subscriberCountText: subscriberCountText)
            subscriptions.insert(sub, at: 0)
        }
        save(subscriptions, to: "subscriptions.json")
    }

    public func assignGroup(_ groupId: String?, for channelId: String) {
        guard let idx = subscriptions.firstIndex(where: { $0.id == channelId }) else { return }
        subscriptions[idx].groupId = groupId
        save(subscriptions, to: "subscriptions.json")
    }

    public func addGroup(name: String, colorHex: String = "#FF5E5B") {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        groups.append(SubscriptionGroup(name: clean, colorHex: colorHex))
        save(groups, to: "groups.json")
    }

    public func deleteGroup(id: String) {
        groups.removeAll { $0.id == id }
        for idx in subscriptions.indices where subscriptions[idx].groupId == id {
            subscriptions[idx].groupId = nil
        }
        save(groups, to: "groups.json")
        save(subscriptions, to: "subscriptions.json")
    }

    // MARK: - History & Resume Position

    public func recordWatch(video: VideoItem, progressSeconds: Double = 0, durationSeconds: Double = 0) {
        let dur = durationSeconds > 0 ? durationSeconds : video.durationSeconds
        if let idx = history.firstIndex(where: { $0.video.id == video.id }) {
            history.remove(at: idx)
        }
        let entry = WatchHistoryEntry(video: video, watchedAt: Date(), progressSeconds: progressSeconds, durationSeconds: dur)
        history.insert(entry, at: 0)
        if history.count > 500 { history = Array(history.prefix(500)) }
        save(history, to: "history.json")
    }

    public func updateProgress(videoId: String, progressSeconds: Double, durationSeconds: Double) {
        guard let idx = history.firstIndex(where: { $0.video.id == videoId }) else { return }
        history[idx].progressSeconds = progressSeconds
        if durationSeconds > 0 { history[idx].durationSeconds = durationSeconds }
        history[idx].watchedAt = Date()
        save(history, to: "history.json")
    }

    public func resumePosition(for videoId: String) -> Double {
        guard AppSettings.shared.rememberPlaybackPosition,
              let entry = history.first(where: { $0.video.id == videoId }) else { return 0 }
        // Don't resume if already >95% finished or <5 seconds in
        if entry.durationSeconds > 0 && entry.progressSeconds / entry.durationSeconds > 0.95 { return 0 }
        return entry.progressSeconds > 5 ? entry.progressSeconds : 0
    }

    public func progressRatio(for videoId: String) -> Double {
        history.first(where: { $0.video.id == videoId })?.progressRatio ?? 0
    }

    public func removeHistoryItem(videoId: String) {
        history.removeAll { $0.video.id == videoId }
        save(history, to: "history.json")
    }

    public func clearHistory() {
        history.removeAll()
        save(history, to: "history.json")
    }

    // MARK: - Playlists (Watch Later, Favorites, Custom)

    public var watchLaterPlaylist: LocalPlaylist {
        playlists.first(where: { $0.id == LocalPlaylist.watchLaterID }) ?? LocalPlaylist(id: LocalPlaylist.watchLaterID, name: "Watch Later", isSystem: true)
    }

    public var favoritesPlaylist: LocalPlaylist {
        playlists.first(where: { $0.id == LocalPlaylist.favoritesID }) ?? LocalPlaylist(id: LocalPlaylist.favoritesID, name: "Favorites", isSystem: true)
    }

    public func isInPlaylist(_ playlistId: String, videoId: String) -> Bool {
        playlists.first(where: { $0.id == playlistId })?.videos.contains(where: { $0.id == videoId }) ?? false
    }

    public func toggleVideo(_ video: VideoItem, inPlaylist playlistId: String) {
        guard let idx = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        if let vIdx = playlists[idx].videos.firstIndex(where: { $0.id == video.id }) {
            playlists[idx].videos.remove(at: vIdx)
        } else {
            playlists[idx].videos.insert(video, at: 0)
        }
        playlists[idx].updatedAt = Date()
        save(playlists, to: "playlists.json")
    }

    public func createPlaylist(name: String, description: String = "") {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        playlists.append(LocalPlaylist(name: clean, description: description))
        save(playlists, to: "playlists.json")
    }

    public func deletePlaylist(id: String) {
        playlists.removeAll { $0.id == id && !$0.isSystem }
        save(playlists, to: "playlists.json")
    }

    public func removeVideo(videoId: String, fromPlaylist playlistId: String) {
        guard let idx = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        playlists[idx].videos.removeAll { $0.id == videoId }
        playlists[idx].updatedAt = Date()
        save(playlists, to: "playlists.json")
    }

    public func moveVideo(inPlaylist playlistId: String, fromOffsets: IndexSet, toOffset: Int) {
        guard let idx = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        playlists[idx].videos.move(fromOffsets: fromOffsets, toOffset: toOffset)
        playlists[idx].updatedAt = Date()
        save(playlists, to: "playlists.json")
    }

    // MARK: - Search History

    public func addSearchQuery(_ query: String) {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        searchHistory.removeAll { $0.caseInsensitiveCompare(clean) == .orderedSame }
        searchHistory.insert(clean, at: 0)
        if searchHistory.count > 30 { searchHistory = Array(searchHistory.prefix(30)) }
        save(searchHistory, to: "search_history.json")
    }

    public func removeSearchQuery(_ query: String) {
        searchHistory.removeAll { $0 == query }
        save(searchHistory, to: "search_history.json")
    }

    public func clearSearchHistory() {
        searchHistory.removeAll()
        save(searchHistory, to: "search_history.json")
    }

    // MARK: - Import / Export Subscriptions (JSON & OPML)

    public func exportSubscriptionsJSON() throws -> Data {
        let payload = SubscriptionExportPayload(subscriptions: subscriptions, groups: groups)
        return try encoder.encode(payload)
    }

    public func importSubscriptions(from data: Data) -> Int {
        var added = 0
        // Try Vela JSON format first
        if let payload = try? decoder.decode(SubscriptionExportPayload.self, from: data) {
            for g in payload.groups where !groups.contains(where: { $0.id == g.id }) {
                groups.append(g)
            }
            for sub in payload.subscriptions where !subscriptions.contains(where: { $0.id == sub.id }) {
                subscriptions.append(sub)
                added += 1
            }
            save(groups, to: "groups.json")
            save(subscriptions, to: "subscriptions.json")
            return added
        }

        // Try NewPipe JSON format ({"subscriptions": [{"url": ".../channel/UC...", "name": "..."}]})
        if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let arr = obj["subscriptions"] as? [[String: Any]] {
            for item in arr {
                guard let name = item["name"] as? String,
                      let urlStr = item["url"] as? String else { continue }
                let id = extractChannelID(from: urlStr)
                if !id.isEmpty && !subscriptions.contains(where: { $0.id == id }) {
                    subscriptions.append(LocalSubscription(id: id, name: name))
                    added += 1
                }
            }
            save(subscriptions, to: "subscriptions.json")
            return added
        }

        // Try OPML XML format (standard YouTube Takeout / FreeTube export)
        if let text = String(data: data, encoding: .utf8) {
            let pattern = #"title="([^"]+)"[^>]*xmlUrl="[^"]*channel_id=([A-Za-z0-9_-]+)"#
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let nsRange = NSRange(text.startIndex..., in: text)
                for match in regex.matches(in: text, range: nsRange) {
                    if let nameRange = Range(match.range(at: 1), in: text),
                       let idRange = Range(match.range(at: 2), in: text) {
                        let name = String(text[nameRange])
                        let id = String(text[idRange])
                        if !subscriptions.contains(where: { $0.id == id }) {
                            subscriptions.append(LocalSubscription(id: id, name: name))
                            added += 1
                        }
                    }
                }
                if added > 0 {
                    save(subscriptions, to: "subscriptions.json")
                }
            }
        }
        return added
    }

    private func extractChannelID(from urlString: String) -> String {
        if let range = urlString.range(of: "/channel/") {
            let rest = urlString[range.upperBound...]
            return String(rest.prefix { $0 != "/" && $0 != "?" })
        }
        return ""
    }

    // MARK: - Persistence Helpers

    private func loadAll() {
        subscriptions = load([LocalSubscription].self, from: "subscriptions.json") ?? []
        groups = load([SubscriptionGroup].self, from: "groups.json") ?? []
        history = load([WatchHistoryEntry].self, from: "history.json") ?? []
        playlists = load([LocalPlaylist].self, from: "playlists.json") ?? []
        searchHistory = load([String].self, from: "search_history.json") ?? []
    }

    private func ensureSystemPlaylists() {
        var changed = false
        if !playlists.contains(where: { $0.id == LocalPlaylist.watchLaterID }) {
            playlists.insert(LocalPlaylist(id: LocalPlaylist.watchLaterID, name: "Watch Later", description: "Saved to watch later", isSystem: true), at: 0)
            changed = true
        }
        if !playlists.contains(where: { $0.id == LocalPlaylist.favoritesID }) {
            playlists.insert(LocalPlaylist(id: LocalPlaylist.favoritesID, name: "Favorites", description: "Your favorite videos", isSystem: true), at: 1)
            changed = true
        }
        if changed { save(playlists, to: "playlists.json") }
    }

    private func load<T: Decodable>(_ type: T.Type, from filename: String) -> T? {
        let url = baseURL.appendingPathComponent(filename)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(type, from: data)
    }

    private func save<T: Encodable>(_ value: T, to filename: String) {
        let url = baseURL.appendingPathComponent(filename)
        guard let data = try? encoder.encode(value) else { return }
        try? fm.createDirectory(at: baseURL, withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
