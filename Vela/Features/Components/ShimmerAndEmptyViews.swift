import SwiftUI

public struct ToastOverlay: View {
    public let message: String
    public var actionTitle: String? = nil
    public var action: (() -> Void)? = nil
    @Environment(\.velaTheme) private var theme

    public var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.caption.weight(.semibold))
                .foregroundColor(theme.accentColor)
            Text(message)
                .font(.subheadline.weight(.medium))
                .foregroundColor(theme.textPrimary)
                .lineLimit(2)
            if let actionTitle = actionTitle, let action = action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(theme.accentColor)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .background(theme.surface.opacity(0.75))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(theme.subtleBorder, lineWidth: 1))
        .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
    }
}

public struct VideoCardSkeleton: View {
    @Environment(\.velaTheme) private var theme
    @State private var shimmer = false

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(theme.elevatedSurface)
                .aspectRatio(16 / 9, contentMode: .fit)
            HStack(alignment: .top, spacing: 10) {
                Circle()
                    .fill(theme.elevatedSurface)
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 6) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(theme.elevatedSurface)
                        .frame(height: 14)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(theme.elevatedSurface)
                        .frame(width: 180, height: 11)
                }
            }
        }
        .opacity(shimmer ? 0.55 : 0.95)
        .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: shimmer)
        .onAppear { shimmer = true }
    }
}

public struct EmptyStateCard: View {
    @Environment(\.velaTheme) private var theme
    public let icon: String
    public let title: String
    public let message: String
    public var buttonTitle: String? = nil
    public var action: (() -> Void)? = nil

    public var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(theme.accentColor.opacity(0.14))
                    .frame(width: 68, height: 68)
                Image(systemName: icon)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(theme.accentGradient)
            }
            Text(title)
                .font(.headline.weight(.semibold))
                .foregroundColor(theme.textPrimary)
            Text(message)
                .font(.subheadline)
                .foregroundColor(theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
            if let buttonTitle = buttonTitle, let action = action {
                Button(action: action) {
                    Text(buttonTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(theme.accentGradient)
                        .clipShape(Capsule())
                }
                .padding(.top, 4)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}

public struct BrandWordmark: View {
    @Environment(\.velaTheme) private var theme

    public var body: some View {
        HStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(theme.accentColor)
                    .frame(width: 28, height: 20)
                Image(systemName: "play.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .offset(x: 0.8)
            }
            Text("Vela")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .tracking(-0.5)
                .foregroundColor(theme.textPrimary)
        }
    }
}
