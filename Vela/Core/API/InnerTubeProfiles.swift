import Foundation

/// Verified YouTube InnerTube client profiles (aligned with 2026 yt-dlp / youtubei.js research).
public struct InnerTubeClientProfile {
    public let name: String
    public let clientID: String
    public let version: String
    public let userAgent: String
    public let deviceMake: String?
    public let deviceModel: String?
    public let osName: String?
    public let osVersion: String?
    public let androidSdkVersion: Int?

    public func context(hl: String, gl: String, visitorData: String? = nil) -> [String: Any] {
        var client: [String: Any] = [
            "clientName": name,
            "clientVersion": version,
            "hl": hl,
            "gl": gl
        ]
        if let deviceMake = deviceMake { client["deviceMake"] = deviceMake }
        if let deviceModel = deviceModel { client["deviceModel"] = deviceModel }
        if let osName = osName { client["osName"] = osName }
        if let osVersion = osVersion { client["osVersion"] = osVersion }
        if let sdk = androidSdkVersion { client["androidSdkVersion"] = sdk }
        if let visitorData = visitorData, !visitorData.isEmpty {
            client["visitorData"] = visitorData
        }
        return ["client": client]
    }

    public func headers(visitorData: String? = nil, cookieHeader: String? = nil) -> [String: String] {
        var h: [String: String] = [
            "User-Agent": userAgent,
            "X-YouTube-Client-Name": clientID,
            "X-YouTube-Client-Version": version,
            "Origin": "https://www.youtube.com",
            "Accept-Language": "en-US,en;q=0.9"
        ]
        if let visitorData = visitorData, !visitorData.isEmpty {
            h["X-Goog-Visitor-Id"] = visitorData
        }
        if let cookieHeader = cookieHeader, !cookieHeader.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            h["Cookie"] = cookieHeader.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return h
    }

    // Primary public web client for browse/search/comments/channels/playlists
    public static let web = InnerTubeClientProfile(
        name: "WEB",
        clientID: "1",
        version: "2.20260623.01.00",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
        deviceMake: nil,
        deviceModel: nil,
        osName: nil,
        osVersion: nil,
        androidSdkVersion: nil
    )

    // iOS client — often provides direct adaptive HLS manifest (up to 4K) + captions
    public static let ios = InnerTubeClientProfile(
        name: "IOS",
        clientID: "5",
        version: "20.11.6",
        userAgent: "com.google.ios.youtube/20.11.6 (iPhone10,4; U; CPU iOS 16_7_7 like Mac OS X)",
        deviceMake: "Apple",
        deviceModel: "iPhone10,4",
        osName: "iOS",
        osVersion: "16.7.7.20H330",
        androidSdkVersion: nil
    )

    // visionOS client — Safari/AVPlayer friendly HLS & modern unencrypted streams
    public static let visionOS = InnerTubeClientProfile(
        name: "VISIONOS",
        clientID: "101",
        version: "1.02",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
        deviceMake: "Apple",
        deviceModel: "RealityDevice17,1",
        osName: "visionOS",
        osVersion: "26.5.23O471",
        androidSdkVersion: nil
    )

    // Android VR (Quest 3) — widely reliable direct non-ciphered HTTPS stream URLs
    public static let androidVR = InnerTubeClientProfile(
        name: "ANDROID_VR",
        clientID: "28",
        version: "1.65.10",
        userAgent: "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
        deviceMake: "Oculus",
        deviceModel: "Quest 3",
        osName: "Android",
        osVersion: "12L",
        androidSdkVersion: 32
    )

    // Android standard fallback
    public static let android = InnerTubeClientProfile(
        name: "ANDROID",
        clientID: "3",
        version: "21.03.36",
        userAgent: "com.google.android.youtube/21.03.36(Linux; U; Android 16; en_US; SM-S908E Build/TP1A.220624.014) gzip",
        deviceMake: nil,
        deviceModel: nil,
        osName: "Android",
        osVersion: "16",
        androidSdkVersion: 36
    )

    // TV Embedded fallback
    public static let tvEmbedded = InnerTubeClientProfile(
        name: "TVHTML5_SIMPLY_EMBEDDED_PLAYER",
        clientID: "85",
        version: "2.0",
        userAgent: "Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version",
        deviceMake: nil,
        deviceModel: nil,
        osName: nil,
        osVersion: nil,
        androidSdkVersion: nil
    )

    /// Ordered fallback chain for resolving directly playable, non-encrypted streams on iOS.
    public static let playerFallbackOrder: [InnerTubeClientProfile] = [
        .ios,
        .visionOS,
        .androidVR,
        .android,
        .tvEmbedded
    ]
}
