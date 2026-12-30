import Foundation

/// Verified YouTube InnerTube client profiles (Dec 2026).
/// Mobile clients intentionally omit browser Origin header to avoid 403/bot-check rejections.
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
    public let sendOriginHeader: Bool
    public let isEmbedded: Bool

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
        var ctx: [String: Any] = ["client": client]
        if isEmbedded {
            ctx["thirdParty"] = ["embedUrl": "https://www.youtube.com/"]
        }
        return ctx
    }

    public func headers(visitorData: String? = nil, cookieHeader: String? = nil) -> [String: String] {
        var h: [String: String] = [
            "User-Agent": userAgent,
            "X-YouTube-Client-Name": clientID,
            "X-YouTube-Client-Version": version,
            "Accept-Language": "en-US,en;q=0.9"
        ]
        if sendOriginHeader {
            h["Origin"] = "https://www.youtube.com"
            h["Referer"] = "https://www.youtube.com/"
        }
        if let visitorData = visitorData, !visitorData.isEmpty {
            h["X-Goog-Visitor-Id"] = visitorData
        }
        if let cookieHeader = cookieHeader, !cookieHeader.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            h["Cookie"] = cookieHeader.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return h
    }

    public static let web = InnerTubeClientProfile(
        name: "WEB",
        clientID: "1",
        version: "2.20260623.01.00",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
        deviceMake: nil, deviceModel: nil, osName: nil, osVersion: nil, androidSdkVersion: nil,
        sendOriginHeader: true, isEmbedded: false
    )

    public static let ios = InnerTubeClientProfile(
        name: "IOS",
        clientID: "5",
        version: "20.51.39",
        userAgent: "com.google.ios.youtube/20.51.39 (iPhone16,2; U; CPU iOS 18_7_2 like Mac OS X;)",
        deviceMake: "Apple", deviceModel: "iPhone16,2", osName: "iPhone", osVersion: "18.7.2.22H124", androidSdkVersion: nil,
        sendOriginHeader: false, isEmbedded: false
    )

    public static let androidVR = InnerTubeClientProfile(
        name: "ANDROID_VR",
        clientID: "28",
        version: "1.65.10",
        userAgent: "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
        deviceMake: "Oculus", deviceModel: "Quest 3", osName: "Android", osVersion: "12L", androidSdkVersion: 32,
        sendOriginHeader: false, isEmbedded: false
    )

    public static let visionOS = InnerTubeClientProfile(
        name: "VISIONOS",
        clientID: "101",
        version: "1.02",
        userAgent: "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15",
        deviceMake: "Apple", deviceModel: "RealityDevice17,1", osName: "visionOS", osVersion: "26.5.23O471", androidSdkVersion: nil,
        sendOriginHeader: false, isEmbedded: false
    )

    public static let android = InnerTubeClientProfile(
        name: "ANDROID",
        clientID: "3",
        version: "21.03.36",
        userAgent: "com.google.android.youtube/21.03.36(Linux; U; Android 16; en_US; SM-S908E Build/TP1A.220624.014) gzip",
        deviceMake: nil, deviceModel: nil, osName: "Android", osVersion: "16", androidSdkVersion: 36,
        sendOriginHeader: false, isEmbedded: false
    )

    public static let tv = InnerTubeClientProfile(
        name: "TVHTML5",
        clientID: "7",
        version: "7.20260311.12.00",
        userAgent: "Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version",
        deviceMake: nil, deviceModel: nil, osName: nil, osVersion: nil, androidSdkVersion: nil,
        sendOriginHeader: true, isEmbedded: false
    )

    public static let mweb = InnerTubeClientProfile(
        name: "MWEB",
        clientID: "2",
        version: "2.20260205.04.01",
        userAgent: "Mozilla/5.0 (iPhone; CPU iPhone OS 18_3 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Mobile/15E148 Safari/604.1",
        deviceMake: nil, deviceModel: nil, osName: nil, osVersion: nil, androidSdkVersion: nil,
        sendOriginHeader: true, isEmbedded: false
    )

    public static let playerFallbackOrder: [InnerTubeClientProfile] = [
        .ios,
        .androidVR,
        .visionOS,
        .android,
        .tv,
        .mweb
    ]

    public static func profile(named name: String) -> InnerTubeClientProfile {
        switch name.uppercased() {
        case "IOS": return .ios
        case "ANDROID_VR": return .androidVR
        case "VISIONOS": return .visionOS
        case "ANDROID": return .android
        case "TVHTML5", "TV": return .tv
        case "MWEB": return .mweb
        default: return .ios
        }
    }
}
