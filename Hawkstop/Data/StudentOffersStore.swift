import Foundation
import Observation

public struct StudentOfferItem: Identifiable, Codable, Sendable, Equatable {
    public let id: Int
    public let name: String
    public let offer: String
    public let description: String
    public let claimURL: String?
    public let slug: String?
    public let logo: String?
    public let location: String
    public let featuredOrder: Int?
    public let hiddenGemOrder: Int?
    public let categoryMain: String?
    public let categorySub: String?
    public let longDescription: String?
    public let extraInfo: String?
    public let tags: [String]?
    public let verificationStatus: String?

    enum CodingKeys: String, CodingKey {
        case id, name, offer, description, logo, location, tags, slug
        case verificationStatus = "verification_status"
        case claimURL = "claim_url"
        case featuredOrder = "featured_order"
        case hiddenGemOrder = "hidden_gem_order"
        case categoryMain = "category_main"
        case categorySub = "category_sub"
        case longDescription = "long_description"
        case extraInfo = "extra_info"
    }

    public var isCanadaSpecific: Bool {
        location == "Canada" || location.components(separatedBy: ", ").contains("CA")
    }

    public var isEligibleForCanada: Bool {
        if verificationStatus == "manual_verification_needed" { return false }
        let text = [extraInfo, longDescription, description, offer].compactMap { $0 }.joined(separator: " ")
        if Self.matches(Self.excludesCanada, text) { return false }
        if isCanadaSpecific { return true }
        let isListedRegion = location == "Global" || location == "Limited Countries" || location == "Limited Universities"
        if isListedRegion, text.range(of: "canad", options: .caseInsensitive) != nil { return true }
        if Self.matches(Self.restrictedElsewhere, text) { return false }
        return location == "Global"
    }

    private static let excludesCanada = try! NSRegularExpression(
        pattern: #"(not (be )?available in canada|not in canada|excluding canada|except canada)"#,
        options: .caseInsensitive
    )
    private static let restrictedElsewhere = try! NSRegularExpression(
        pattern: #"((available|valid|open) (to|in|for) (the )?(US|U\.S\.|United States|UK|India)( students| residents)? only|(US|U\.S\.|UK|India) (students|residents) only|\.edu (email )?(address )?(is )?required|requires? an? \.edu|must have an? \.edu)"#,
        options: .caseInsensitive
    )

    private static func matches(_ regex: NSRegularExpression, _ text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    public var logoURL: URL? {
        guard let logo, !logo.isEmpty else { return nil }
        if logo.hasPrefix("http") { return URL(string: logo) }
        return URL(string: "https://www.studentoffers.co" + (logo.hasPrefix("/") ? logo : "/" + logo))
    }

    public var destinationURL: URL? {
        if let claimURL, !claimURL.isEmpty, let url = URL(string: claimURL) { return url }
        guard let slug, !slug.isEmpty else { return nil }
        return URL(string: "https://www.studentoffers.co/offer/" + slug)
    }
}

private struct LossyOfferList: Decodable {
    let items: [StudentOfferItem]

    private struct Skip: Decodable {}

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var items: [StudentOfferItem] = []
        while !container.isAtEnd {
            if let item = try? container.decode(StudentOfferItem.self) {
                items.append(item)
            } else {
                _ = try? container.decode(Skip.self)
            }
        }
        self.items = items
    }
}

@MainActor @Observable
public final class StudentOffersStore {
    public static let shared = StudentOffersStore()
    private static let endpoint = URL(string: "https://www.studentoffers.co/api/offers")!

    public private(set) var offers: [StudentOfferItem] = []
    public private(set) var isLoading = false
    public private(set) var errorMessage: String?
    private var loadedAt: Date?

    private var cacheURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Hawkstop/student-offers-cache.json")
    }

    public init() {
        Task { await loadCached() }
    }

    public var categories: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in offers {
            if let cat = item.categoryMain, !cat.isEmpty, seen.insert(cat).inserted {
                result.append(cat)
            }
        }
        return result.sorted { a, b in
            let ai = Self.categoryPriority.firstIndex(of: a) ?? Int.max
            let bi = Self.categoryPriority.firstIndex(of: b) ?? Int.max
            if ai != bi { return ai < bi }
            return a < b
        }
    }

    private static let categoryPriority = [
        "Food & Dining",
        "Shopping & Lifestyle",
        "Media & Entertainment",
        "Student Memberships",
        "Learning & Education",
        "Productivity",
        "AI & Machine Learning",
        "Health & Wellness",
        "Travel & Finance",
        "Design & Creative",
        "Security & Privacy",
        "Science & Research",
        "Development Tools",
        "Cloud & Hosting",
        "Marketing & Growth",
    ]

    public func loadIfNeeded(force: Bool = false) async {
        if !force, !offers.isEmpty, let loadedAt, Date.now.timeIntervalSince(loadedAt) < 3600 {
            return
        }
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        do {
            var request = URLRequest(url: Self.endpoint, timeoutInterval: 15)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                if offers.isEmpty { errorMessage = "Couldn’t load student offers right now." }
                return
            }
            let filtered = try await Task.detached(priority: .userInitiated) {
                let decoded = try JSONDecoder().decode(LossyOfferList.self, from: data).items
                return Self.prioritize(decoded.filter(\.isEligibleForCanada))
            }.value
            self.offers = filtered
            self.loadedAt = .now
            self.errorMessage = nil
            saveCache(filtered)
        } catch {
            if offers.isEmpty {
                errorMessage = "Couldn’t load student offers right now."
            }
        }
    }

    nonisolated private static func prioritize(_ items: [StudentOfferItem]) -> [StudentOfferItem] {
        items.sorted { a, b in
            if a.isCanadaSpecific != b.isCanadaSpecific {
                return a.isCanadaSpecific
            }
            let aFeat = a.featuredOrder ?? Int.max
            let bFeat = b.featuredOrder ?? Int.max
            if aFeat != bFeat { return aFeat < bFeat }

            let aGem = a.hiddenGemOrder ?? Int.max
            let bGem = b.hiddenGemOrder ?? Int.max
            if aGem != bGem { return aGem < bGem }

            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    private func loadCached() async {
        let url = cacheURL
        let cached = await Task.detached(priority: .userInitiated) { () -> [StudentOfferItem] in
            guard let data = try? Data(contentsOf: url),
                  let cached = try? JSONDecoder().decode([StudentOfferItem].self, from: data) else { return [] }
            return cached.filter(\.isEligibleForCanada)
        }.value
        guard !cached.isEmpty, offers.isEmpty else { return }
        self.offers = cached
    }

    private func saveCache(_ items: [StudentOfferItem]) {
        let url = cacheURL
        Task.detached {
            guard let data = try? JSONEncoder().encode(items) else { return }
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
    }
}
