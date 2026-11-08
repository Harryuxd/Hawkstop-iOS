import Foundation
import SwiftUI
import HawkstopKit

public enum BucketYear: Int, CaseIterable, Identifiable, Codable, Sendable {
    case year1 = 1
    case year2 = 2
    case year3 = 3
    case year4 = 4

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .year1: "Year 1: Rookie Hawk"
        case .year2: "Year 2: Finding Wings"
        case .year3: "Year 3: Upper-Year Leader"
        case .year4: "Year 4+: Golden Legacy"
        }
    }

    public var shortTitle: String {
        switch self {
        case .year1: "Year 1"
        case .year2: "Year 2"
        case .year3: "Year 3"
        case .year4: "Year 4+"
        }
    }

    public var subtitle: String {
        switch self {
        case .year1: "Find your people and get to know campus"
        case .year2: "Try more of campus and the surrounding city"
        case .year3: "Give back, explore your options and build confidence"
        case .year4: "Celebrate your time here and plan what comes next"
        }
    }

    public var badgeName: String {
        switch self {
        case .year1: "Rookie Hawk"
        case .year2: "Wing Builder"
        case .year3: "Campus Champion"
        case .year4: "Immortal Hawk"
        }
    }

    public var icon: String {
        switch self {
        case .year1: "sparkles"
        case .year2: "feather"
        case .year3: "flame.fill"
        case .year4: "crown.fill"
        }
    }
}

public enum BucketCampus: String, CaseIterable, Identifiable, Codable, Sendable {
    case all = "All Campuses"
    case waterloo = "Waterloo"
    case brantford = "Brantford"

    public var id: String { rawValue }

    public var shortName: String {
        switch self {
        case .all: "All"
        case .waterloo: "Waterloo"
        case .brantford: "Brantford"
        }
    }

    public var badgeColor: Color {
        switch self {
        case .all: Color(hex: 0x4B5563)
        case .waterloo: Color(hex: 0x330072) // Laurier Purple
        case .brantford: Color(hex: 0xF2A900) // Laurier Gold
        }
    }
}

public enum BucketCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case tradition = "Tradition"
    case athletics = "Athletics"
    case social = "Social & Fun"
    case academics = "Academics"
    case food = "Food & Drink"
    case milestone = "Milestone"

    public var id: String { rawValue }

    public var icon: String {
        switch self {
        case .tradition: "star.fill"
        case .athletics: "figure.run"
        case .social: "person.2.fill"
        case .academics: "book.closed.fill"
        case .food: "fork.knife"
        case .milestone: "trophy.fill"
        }
    }

    public var color: Color {
        switch self {
        case .tradition: Color(hex: 0xF2A900)
        case .athletics: Color(hex: 0xEE2737)
        case .social: Color(hex: 0x00A3E0)
        case .academics: Color(hex: 0x330072)
        case .food: Color(hex: 0xE87722)
        case .milestone: Color(hex: 0x10B981)
        }
    }
}

public struct BucketItem: Identifiable, Codable, Sendable, Hashable {
    public let id: Int
    public let title: String
    public let description: String
    public let year: BucketYear
    public let campus: BucketCampus
    public let category: BucketCategory
    public let points: Int
    public let sfIcon: String
    public let tips: String
    public let sourceURL: URL?
    public let photoKey: String

    public init(
        id: Int,
        title: String,
        description: String,
        year: BucketYear,
        campus: BucketCampus,
        category: BucketCategory,
        points: Int = 10,
        sfIcon: String = "checkmark.seal.fill",
        tips: String = "",
        sourceURL: URL? = nil,
        photoKey: String = "campus"
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.year = year
        self.campus = campus
        self.category = category
        self.points = points
        self.sfIcon = sfIcon
        self.tips = tips
        self.sourceURL = sourceURL
        self.photoKey = photoKey
    }
}

public struct BucketItemProgress: Identifiable, Codable, Sendable {
    public var id: Int // bucket item id
    public var isCompleted: Bool
    public var completedDate: Date?
    public var proofImagePath: String?
    public var reflection: String?

    public init(
        id: Int,
        isCompleted: Bool = false,
        completedDate: Date? = nil,
        proofImagePath: String? = nil,
        reflection: String? = nil
    ) {
        self.id = id
        self.isCompleted = isCompleted
        self.completedDate = completedDate
        self.proofImagePath = proofImagePath
        self.reflection = reflection
    }
}

