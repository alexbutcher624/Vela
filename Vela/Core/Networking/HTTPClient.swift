import Foundation

public enum VelaHTTPError: LocalizedError {
    case invalidURL
    case badStatus(Int, String)
    case invalidJSON
    case network(Error)

    public var errorDescription: String? {
        switch self {
        case .invalidURL: return "Invalid URL."
        case .badStatus(let code, let hint): return "HTTP \(code): \(hint)"
        case .invalidJSON: return "Unable to decode server response."
        case .network(let err): return err.localizedDescription
        }
    }
}

public final class HTTPClient {
    public static let shared = HTTPClient()
    public static let defaultBrowserUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
    public let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 16
        config.timeoutIntervalForResource = 45
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        config.urlCache = URLCache(memoryCapacity: 16 * 1024 * 1024, diskCapacity: 64 * 1024 * 1024, diskPath: "vela_http_cache")
        self.session = URLSession(configuration: config)
    }

    public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var req = request
        if req.value(forHTTPHeaderField: "User-Agent") == nil {
            req.setValue(Self.defaultBrowserUA, forHTTPHeaderField: "User-Agent")
        }
        do {
            let (data, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse else {
                throw VelaHTTPError.invalidJSON
            }
            guard (200...299).contains(http.statusCode) else {
                throw VelaHTTPError.badStatus(http.statusCode, HTTPURLResponse.localizedString(forStatusCode: http.statusCode))
            }
            return (data, http)
        } catch let error as VelaHTTPError {
            throw error
        } catch {
            throw VelaHTTPError.network(error)
        }
    }

    public func getJSON(url: URL, headers: [String: String] = [:]) async throws -> Any {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue(Self.defaultBrowserUA, forHTTPHeaderField: "User-Agent")
        headers.forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        let (data, _) = try await self.data(for: req)
        return try JSONSerialization.jsonObject(with: data, options: [])
    }

    public func postJSON(url: URL, body: [String: Any], headers: [String: String] = [:]) async throws -> [String: Any] {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(Self.defaultBrowserUA, forHTTPHeaderField: "User-Agent")
        headers.forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])
        let (data, _) = try await self.data(for: req)
        guard let dict = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            throw VelaHTTPError.invalidJSON
        }
        return dict
    }

    public func getText(url: URL, headers: [String: String] = [:]) async throws -> String {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue(Self.defaultBrowserUA, forHTTPHeaderField: "User-Agent")
        headers.forEach { req.setValue($0.value, forHTTPHeaderField: $0.key) }
        let (data, _) = try await self.data(for: req)
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }

    /// Probes a resolved media stream URL with a tiny byte-range request to detect HTTP 403/410 before sending to AVPlayer.
    public func probeStreamURL(_ url: URL, userAgent: String) async -> Bool {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 7
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        if !url.pathExtension.lowercased().contains("m3u8") {
            req.setValue("bytes=0-1023", forHTTPHeaderField: "Range")
        }
        do {
            let (_, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse else { return false }
            return (200...299).contains(http.statusCode) || http.statusCode == 206
        } catch {
            return false
        }
    }

    public func clearURLCache() {
        session.configuration.urlCache?.removeAllCachedResponses()
        URLCache.shared.removeAllCachedResponses()
    }
}
