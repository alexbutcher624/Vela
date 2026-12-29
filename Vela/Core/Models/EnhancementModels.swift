import Foundation
import SwiftUI

// MARK: - SponsorBlock

public enum SponsorCategory: String, CaseIterable, Identifiable, Codable {
    case sponsor
    case selfpromo
    case interaction
    case intro
    case outro
    case preview
    case music_offtopic
    case filler

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sponsor: return "Sponsor"
        case .selfpromo: return "Self-Promotion"
        case .interaction: return "Interaction Reminder"
        case .intro: return "Intro / Intermission"
        case .outro: return "Endcards / Outro"
        case .preview: return "Preview / Recap"
        case .music_offtopic: return "Non-Music Section"
        case .filler: return "Filler / Tangent"
        }
    }

    public var color: Color {
        switch self {
        case .sponsor: return Color(red: 0.00, green: 0.83, blue: 0.35)
        case .selfpromo: return Color(red: 1.00, green: 0.84, blue: 0.04)
        case .interaction: return Color(red: 0.80, green: 0.00, blue: 0.80)
        case .intro: return Color(red: 0.00, green: 0.90, blue: 0.90)
        case .outro: return Color(red: 0.01, green: 0.45, blue: 1.00)
        case .preview: return Color(red: 0.00, green: 0.56, blue: 0.84)
        case .music_offtopic: return Color(red: 1.00, green: 0.60, blue: 0.00)
        case .filler: return Color(red: 0.45, green: 0.00, blue: 1.00)
        }
    }
}

public enum SponsorAction: String, CaseIterable, Identifiable, Codable {
    case autoSkip = "Auto-Skip"
    case showButton = "Skip Button"
    case showOnly = "Show on Bar"
    case off = "Off"

    public var id: String { rawValue }
}

public struct SponsorSegment: Identifiable, Hashable, Codable {
    public let id: String
    public let category: SponsorCategory
    public let startTime: Double
    public let endTime: Double
    public let actionType: String

    public init(id: String, category: SponsorCategory, startTime: Double, endTime: Double, actionType: String = "skip") {
        self.id = id
        self.category = category
        self.startTime = startTime
        self.endTime = endTime
        self.actionType = actionType
    }

    public var duration: Double { max(0, endTime - startTime) }
}

// MARK: - Return YouTube Dislike

public struct DislikeInfo: Codable, Hashable {
    public let id: String
    public let likes: Int64
    public let dislikes: Int64
    public let rating: Double
    public let viewCount: Int64
    public let fetchedAt: Date

    public var likeRatio: Double {
        let total = Double(likes + dislikes)
        guard total > 0 else { return 0.5 }
        return Double(likes) / total
    }

    public var isExpired: Bool {
        Date().timeIntervalSince(fetchedAt) > 86_400 // 24 hours
    }
}

// MARK: - DeArrow

public struct DeArrowBranding: Codable, Hashable {
    public let videoID: String
    public let title: String?
    public let thumbnailTimestamp: Double?
    public let fetchedAt: Date

    public var isExpired: Bool {
        Date().timeIntervalSince(fetchedAt) > 86_400
    }
}

// MARK: - AI Summary

public struct AISummaryResult: Identifiable, Hashable, Codable {
    public let id: String
    public let videoId: String
    public let summary: String
    public let keyPoints: [String]
    public let chapters: [String]
    public let generatedAt: Date
    public let modelName: String

    public init(videoId: String, summary: String, keyPoints: [String], chapters: [String] = [], modelName: String) {
        self.id = videoId
        self.videoId = videoId
        self.summary = summary
        self.keyPoints = keyPoints
        self.chapters = chapters
        self.generatedAt = Date()
        self.modelName = modelName
    }
}
