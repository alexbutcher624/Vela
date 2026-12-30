import Foundation
import Combine

public struct DebugLogEntry: Identifiable, Hashable {
    public let id = UUID()
    public let timestamp: Date
    public let category: String
    public let message: String
    public let isError: Bool

    public var formattedTime: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: timestamp)
    }
}

public final class DebugLogger: ObservableObject {
    public static let shared = DebugLogger()
    @Published public private(set) var entries: [DebugLogEntry] = []

    private init() {}

    public func log(_ category: String, _ message: String, isError: Bool = false) {
        let entry = DebugLogEntry(timestamp: Date(), category: category, message: message, isError: isError)
        DispatchQueue.main.async {
            self.entries.insert(entry, at: 0)
            if self.entries.count > 250 {
                self.entries = Array(self.entries.prefix(250))
            }
        }
    }

    public func clear() {
        DispatchQueue.main.async { self.entries.removeAll() }
    }

    public var exportText: String {
        entries.reversed().map { "[\($0.formattedTime)] [\($0.category)] \($0.isError ? "ERR " : "")\($0.message)" }.joined(separator: "\n")
    }
}
