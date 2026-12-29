import SwiftUI
import UIKit
import UniformTypeIdentifiers

public struct SubscriptionsView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var playback: PlaybackManager
    @Environment(\.velaTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var feedVideos: [VideoItem] = []
    @State private var selectedGroupID: String?
    @State private var isLoading = false
    @State private var selectedChannelID: String?
    @State private var showImporter = false
    @State private var showGroupSheet = false
    @State private var newGroupName = ""

    private var columns: [GridItem] {
        if sizeClass == .regular {
            return [GridItem(.adaptive(minimum: 290, maximum: 420), spacing: 18)]
        }
        return [GridItem(.flexible())]
    }

    private var filteredSubs: [LocalSubscription] {
        guard let gid = selectedGroupID else { return library.subscriptions }
        return library.subscriptions.filter { $0.groupId == gid }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if library.subscriptions.isEmpty {
                    EmptyStateCard(
                        icon: "rectangle.stack.badge.plus",
                        title: "No Local Subscriptions Yet",
                        message: "Subscribe to any channel without a Google account, or import from YouTube Takeout / NewPipe / Vela JSON.",
                        buttonTitle: "Import Subscriptions",
                        action: { showImporter = true }
                    )
                    .padding(.top, 40)
                } else {
                    // Channel Avatars Strip
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(filteredSubs) { sub in
                                Button {
                                    selectedChannelID = sub.id
                                } label: {
                                    VStack(spacing: 6) {
                                        CachedAsyncImage(url: sub.avatarURL)
                                            .frame(width: 56, height: 56)
                                            .clipShape(Circle())
                                            .overlay(Circle().stroke(theme.accentColor.opacity(0.45), lineWidth: 1.5))
                                        Text(sub.name)
                                            .font(.caption2.weight(.medium))
                                            .foregroundColor(theme.textPrimary)
                                            .lineLimit(1)
                                            .frame(width: 64)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
                    }

                    // Group Filter Chips
                    if !library.groups.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                groupChip(title: "All", id: nil)
                                ForEach(library.groups) { g in
                                    groupChip(title: g.name, id: g.id)
                                }
                            }
                            .padding(.horizontal, 14)
                        }
                    }

                    // Latest Videos via Account-Free RSS Feeds
                    if isLoading && feedVideos.isEmpty {
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(0..<4, id: \.self) { _ in VideoCardSkeleton() }
                        }
                        .padding(.horizontal, 14)
                    } else if feedVideos.isEmpty {
                        EmptyStateCard(
                            icon: "arrow.clockwise",
                            title: "Ready to Refresh",
                            message: "Pull down to fetch the latest uploads from your \(filteredSubs.count) subscribed channels.",
                            buttonTitle: "Refresh Feed",
                            action: { Task { await refreshFeed() } }
                        )
                    } else {
                        let visibleIds = Set(filteredSubs.map(\.id))
                        let filtered = feedVideos
                            .filter { visibleIds.contains($0.channelId) && !settings.shouldFilter(video: $0) }
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(filtered) { video in
                                VideoCardView(
                                    video: video,
                                    onSelect: { playback.play(video: video, expand: true) },
                                    onChannelTap: { cid, _ in selectedChannelID = cid }
                                )
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 100)
        }
        .background(theme.background.ignoresSafeArea())
        .navigationTitle("Subscriptions")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button { showGroupSheet = true } label: {
                        Label("New Group", systemImage: "folder.badge.plus")
                    }
                    Button { showImporter = true } label: {
                        Label("Import Subscriptions", systemImage: "square.and.arrow.down")
                    }
                    if !library.subscriptions.isEmpty {
                        Button {
                            if let data = try? library.exportSubscriptionsJSON(),
                               let str = String(data: data, encoding: .utf8) {
                                UIPasteboard.general.string = str
                                playback.showToast("Exported \(library.subscriptions.count) subs JSON to clipboard")
                            }
                        } label: {
                            Label("Export JSON to Clipboard", systemImage: "square.and.arrow.up")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .refreshable { await refreshFeed() }
        .task {
            if feedVideos.isEmpty && !library.subscriptions.isEmpty {
                await refreshFeed()
            }
        }
        .navigationDestination(isPresented: Binding(
            get: { selectedChannelID != nil },
            set: { if !$0 { selectedChannelID = nil } }
        )) {
            if let cid = selectedChannelID {
                ChannelView(channelId: cid)
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json, .xml, .data, .plainText],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) {
                let count = library.importSubscriptions(from: data)
                playback.showToast("Imported \(count) channels")
                Task { await refreshFeed() }
            }
        }
        .alert("New Subscription Group", isPresented: $showGroupSheet) {
            TextField("Group name (e.g. Tech)", text: $newGroupName)
            Button("Create") {
                library.addGroup(name: newGroupName)
                newGroupName = ""
            }
            Button("Cancel", role: .cancel) { newGroupName = "" }
        }
    }

    private func groupChip(title: String, id: String?) -> some View {
        let selected = selectedGroupID == id
        return Button {
            selectedGroupID = id
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundColor(selected ? .white : theme.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(selected ? AnyShapeStyle(theme.accentGradient) : AnyShapeStyle(theme.elevatedSurface))
                .clipShape(Capsule())
        }
    }

    private func refreshFeed() async {
        guard !isLoading, !library.subscriptions.isEmpty else { return }
        isLoading = true
        defer { isLoading = false }
        var collected: [VideoItem] = []
        await withTaskGroup(of: [VideoItem].self) { group in
            for sub in library.subscriptions.prefix(35) {
                group.addTask {
                    (try? await InnerTubeClient.shared.fetchChannelLatestVideosRSS(channelId: sub.id)) ?? []
                }
            }
            for await batch in group {
                collected.append(contentsOf: batch)
            }
        }
        feedVideos = collected.sorted { $0.publishedText > $1.publishedText }
    }
}
