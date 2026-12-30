import SwiftUI

public struct CommentsView: View {
    public let initialContinuation: String?
    @Environment(\.velaTheme) private var theme
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var playback: PlaybackManager

    @State private var comments: [CommentItem] = []
    @State private var continuation: String?
    @State private var isLoading = false
    @State private var loadedToken: String?

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if comments.isEmpty && isLoading {
                HStack {
                    ProgressView()
                    Text("Loading comments…").font(.subheadline).foregroundColor(theme.textSecondary)
                }
                .padding(.vertical, 12)
            } else if comments.isEmpty {
                Text("No comments available for this video.")
                    .font(.subheadline)
                    .foregroundColor(theme.textSecondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(filteredComments) { c in
                    commentRow(c)
                    Divider().overlay(theme.subtleBorder)
                }
                if continuation != nil {
                    Button {
                        Task { await loadMore() }
                    } label: {
                        HStack {
                            if isLoading { ProgressView().scaleEffect(0.85) }
                            Text("Load more comments")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(theme.textPrimary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(theme.elevatedSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .disabled(isLoading)
                }
            }
        }
        .task(id: initialContinuation) {
            if comments.isEmpty && !playback.cachedComments.isEmpty {
                comments = playback.cachedComments
            }
            guard let token = initialContinuation, token != loadedToken else { return }
            loadedToken = token
            continuation = token
            await loadMore()
        }
    }

    private var filteredComments: [CommentItem] {
        guard !settings.blockedKeywords.isEmpty else { return comments }
        return comments.filter { c in
            let lower = c.text.lowercased()
            return !settings.blockedKeywords.contains { kw in
                let clean = kw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                return !clean.isEmpty && lower.contains(clean)
            }
        }
    }

    private func commentRow(_ c: CommentItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            CachedAsyncImage(url: c.authorAvatarURL)
                .frame(width: 32, height: 32)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(c.authorName)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(c.isAuthorChannelOwner ? theme.accentColor : theme.textPrimary)
                    if c.isPinned {
                        Label("Pinned", systemImage: "pin.fill")
                            .font(.caption2)
                            .foregroundColor(theme.textSecondary)
                    }
                    Text(c.publishedText)
                        .font(.caption2)
                        .foregroundColor(theme.textTertiary)
                }
                Text(c.text)
                    .font(.subheadline)
                    .foregroundColor(theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 14) {
                    if !c.likeCountText.isEmpty {
                        Label(c.likeCountText, systemImage: "hand.thumbsup")
                            .font(.caption2)
                            .foregroundColor(theme.textSecondary)
                    }
                    if c.isHearted {
                        Image(systemName: "heart.fill")
                            .font(.caption2)
                            .foregroundColor(.pink)
                    }
                    if c.replyCount > 0 {
                        Label("\(c.replyCount) replies", systemImage: "bubble.right")
                            .font(.caption2)
                            .foregroundColor(theme.accentColor)
                    }
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    private func loadMore() async {
        guard let token = continuation, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if let res = try? await InnerTubeClient.shared.fetchComments(continuation: token) {
            let existing = Set(comments.map(\.id))
            comments.append(contentsOf: res.comments.filter { !existing.contains($0.id) })
            continuation = res.nextContinuation
        }
    }
}
