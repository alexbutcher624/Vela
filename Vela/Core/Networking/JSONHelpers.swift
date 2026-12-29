import Foundation

/// Resilient dictionary traversal helpers for InnerTube JSON responses.
public enum J {
    public static func dict(_ value: Any?) -> [String: Any]? {
        value as? [String: Any]
    }

    public static func array(_ value: Any?) -> [Any]? {
        value as? [Any]
    }

    public static func string(_ value: Any?) -> String? {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return nil
    }

    public static func int(_ value: Any?) -> Int? {
        if let i = value as? Int { return i }
        if let s = value as? String { return Int(s.replacingOccurrences(of: ",", with: "")) }
        if let n = value as? NSNumber { return n.intValue }
        return nil
    }

    public static func int64(_ value: Any?) -> Int64? {
        if let i = value as? Int64 { return i }
        if let i = value as? Int { return Int64(i) }
        if let s = value as? String { return Int64(s.replacingOccurrences(of: ",", with: "")) }
        if let n = value as? NSNumber { return n.int64Value }
        return nil
    }

    public static func double(_ value: Any?) -> Double? {
        if let d = value as? Double { return d }
        if let s = value as? String { return Double(s) }
        if let n = value as? NSNumber { return n.doubleValue }
        return nil
    }

    public static func bool(_ value: Any?) -> Bool? {
        value as? Bool
    }

    public static func at(_ root: Any?, _ path: String...) -> Any? {
        var current: Any? = root
        for key in path {
            if let d = current as? [String: Any] {
                current = d[key]
            } else if let a = current as? [Any], let idx = Int(key), a.indices.contains(idx) {
                current = a[idx]
            } else {
                return nil
            }
        }
        return current
    }

    /// Extracts plain text from YouTube simpleText or runs[] objects.
    public static func text(_ obj: Any?) -> String? {
        if let s = obj as? String { return s }
        guard let d = obj as? [String: Any] else { return nil }
        if let simple = d["simpleText"] as? String { return simple }
        if let runs = d["runs"] as? [[String: Any]] {
            let joined = runs.compactMap { $0["text"] as? String }.joined()
            return joined.isEmpty ? nil : joined
        }
        if let content = d["content"] as? String { return content }
        return nil
    }

    /// Picks the highest-resolution thumbnail URL from a YouTube thumbnails array.
    public static func bestThumbnailURL(_ obj: Any?) -> URL? {
        let thumbnails: [[String: Any]]?
        if let dict = obj as? [String: Any] {
            thumbnails = dict["thumbnails"] as? [[String: Any]]
        } else {
            thumbnails = obj as? [[String: Any]]
        }
        guard let list = thumbnails, !list.isEmpty else { return nil }
        let sorted = list.sorted { (int($0["width"]) ?? 0) > (int($1["width"]) ?? 0) }
        for item in sorted {
            if var raw = item["url"] as? String, !raw.isEmpty {
                if raw.hasPrefix("//") { raw = "https:" + raw }
                if let url = URL(string: raw) { return url }
            }
        }
        return nil
    }

    /// Recursively collects all dictionaries matching a given key anywhere in a JSON tree.
    public static func collectAll(named targetKey: String, in node: Any?, maxDepth: Int = 18) -> [[String: Any]] {
        var results: [[String: Any]] = []
        collectRecursive(targetKey: targetKey, node: node, depth: 0, maxDepth: maxDepth, results: &results)
        return results
    }

    private static func collectRecursive(targetKey: String, node: Any?, depth: Int, maxDepth: Int, results: inout [[String: Any]]) {
        guard depth <= maxDepth, let node = node else { return }
        if let dict = node as? [String: Any] {
            for (k, v) in dict {
                // Skip known ad containers completely at parse layer
                if isAdKey(k) { continue }
                if k == targetKey, let matched = v as? [String: Any] {
                    results.append(matched)
                } else {
                    collectRecursive(targetKey: targetKey, node: v, depth: depth + 1, maxDepth: maxDepth, results: &results)
                }
            }
        } else if let arr = node as? [Any] {
            for item in arr {
                collectRecursive(targetKey: targetKey, node: item, depth: depth + 1, maxDepth: maxDepth, results: &results)
            }
        }
    }

    public static func isAdKey(_ key: String) -> Bool {
        let lower = key.lowercased()
        return lower.contains("adslotrenderer")
            || lower.contains("promotedsparkles")
            || lower.contains("infeedad")
            || lower.contains("displayad")
            || lower.contains("compactpromoted")
            || lower.contains("bannerpromo")
            || lower.contains("statementbanner")
            || lower.contains("brandvideo")
    }
}
