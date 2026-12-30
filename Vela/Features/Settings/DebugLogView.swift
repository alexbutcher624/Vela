import SwiftUI
import UIKit

public struct DebugLogView: View {
    @ObservedObject private var logger = DebugLogger.shared
    @Environment(\.velaTheme) private var theme

    public var body: some View {
        List {
            if logger.entries.isEmpty {
                Text("No logs recorded yet. Open a video or refresh Home to inspect live InnerTube and playback activity.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            } else {
                ForEach(logger.entries) { entry in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(entry.category)
                                .font(.caption2.weight(.bold))
                                .foregroundColor(entry.isError ? .red : theme.accentColor)
                            Spacer()
                            Text(entry.formattedTime)
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                        }
                        Text(entry.message)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(entry.isError ? .red : .primary)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle("Debug Logs")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                HStack(spacing: 12) {
                    Button {
                        UIPasteboard.general.string = logger.exportText
                        PlaybackManager.shared.showToast("Logs copied")
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    Button(role: .destructive) {
                        logger.clear()
                    } label: {
                        Image(systemName: "trash")
                    }
                }
            }
        }
    }
}
