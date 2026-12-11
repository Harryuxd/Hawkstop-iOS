import Foundation
import os

/// A Laurier building the event location text can name by abbreviation or full title.
public struct LaurierPlace: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let code: String?
    public let campus: String
    public let venue: CampusVenue
    /// Codes that read as letters or ordinary words count only with a room number, as in `P327` or `BA 201`.
    public let codeNeedsRoom: Bool

    public init(id: String, name: String, code: String?, campus: String, streetAddress: String, city: String, latitude: Double? = nil, longitude: Double? = nil, codeNeedsRoom: Bool = false) {
        self.id = id
        self.name = name
        self.code = code
        self.campus = campus
        self.codeNeedsRoom = codeNeedsRoom
        self.venue = CampusVenue(id: "laurier-place-\(id)", name: name, streetAddress: streetAddress, city: city, latitude: latitude, longitude: longitude)
    }
}

/// A building found in a location line, with the room written next to its code when there is one.
public struct LaurierPlaceMatch: Hashable, Sendable {
    public let place: LaurierPlace
    public let room: String?
}

/// Brantford and Waterloo buildings students write as OM, MDC, LH2062, and other short codes.
public enum LaurierPlaces {
    public static let all: [LaurierPlace] = brantford + conceptPlaces(excluding: brantford)

    private static let brantford: [LaurierPlace] = [
        place(id: "wellington-50", name: "50 Wellington Street", code: nil, streetAddress: "50 Wellington Street", conceptID: 68061),
        place(id: "dal", name: "97 Dalhousie Street", code: "DAL", streetAddress: "97 Dalhousie Street", conceptID: 68134),
        place(id: "cb", name: "Carnegie Building", code: "CB", streetAddress: "Carnegie Building", conceptID: 58639),
        place(id: "grh", name: "Grand River Hall", code: "GRH", streetAddress: LaurierVenues.grandRiverHall.streetAddress, conceptID: 58640),
        place(id: "mdc", name: "Market Darling Centre", code: "MDC", streetAddress: "Market Darling Centre", conceptID: 58647),
        place(id: "om", name: "One Market", code: "OM", streetAddress: LaurierVenues.oneMarket.streetAddress, conceptID: 432031),
        place(id: "rcw", name: "Research and Academic Centre - West", code: "RCW", streetAddress: "Research and Academic Centre West", conceptID: 58651),
        place(id: "rce", name: "Research and Academic Centre - East", code: "RCE", streetAddress: "Research and Academic Centre East", conceptID: 432475),
        place(id: "scj", name: "SC Johnson Building", code: "SCJ", streetAddress: "SC Johnson Building", conceptID: 58654)
    ]

    private static let wordLikeCodes: Set<String> = ["BA", "TA", "US", "ML"]
    /// Titles too common to mean one building on their own.
    private static let genericNames: Set<String> = ["library", "science building", "dining hall", "student centre", "theatre auditorium"]

    /// Coordinates are the Concept3D pin for that building. A missing pin leaves the address for geocoding.
    private static func place(id: String, name: String, code: String?, streetAddress: String, conceptID: Int) -> LaurierPlace {
        let pin = ConceptMapCatalog.pins.first { $0.id == conceptID && $0.mapID == 573 }
        return LaurierPlace(id: id, name: name, code: code, campus: "Brantford", streetAddress: streetAddress, city: "Brantford", latitude: pin?.latitude, longitude: pin?.longitude)
    }

    /// Every other Concept3D pin titled like `Lazaridis Hall (LH)` becomes a coded building.
    private static func conceptPlaces(excluding listed: [LaurierPlace]) -> [LaurierPlace] {
        var seen = Set(listed.compactMap { $0.code.map { "\($0)|Brantford" } })
        return ConceptMapCatalog.pins.compactMap { pin in
            guard let open = pin.name.lastIndex(of: "("), pin.name.hasSuffix(")") else { return nil }
            let code = String(pin.name[pin.name.index(after: open)..<pin.name.index(before: pin.name.endIndex)])
            guard code.range(of: "^[A-Z]{1,5}$", options: .regularExpression) != nil, seen.insert("\(code)|\(pin.campus)").inserted else { return nil }
            let name = pin.name[..<open].trimmingCharacters(in: .whitespaces)
            return LaurierPlace(
                id: "\(pin.campus.lowercased())-\(code.lowercased())", name: name, code: code, campus: pin.campus,
                streetAddress: name, city: pin.campus, latitude: pin.latitude, longitude: pin.longitude,
                codeNeedsRoom: code.count == 1 || wordLikeCodes.contains(code)
            )
        }
    }

    /// A bare room number beside a known building, such as `105` at Grand River Hall, becomes `GRH 105`.
    public static func roomLabel(for name: String, context: String, campus: String? = nil) -> String? {
        let room = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard room.range(of: #"^\d{2,4}[A-Za-z]?$"#, options: .regularExpression) != nil else { return nil }
        let campusFilter = campus.flatMap { ["Waterloo", "Brantford", "Milton"].contains($0) ? $0 : nil }
        guard let code = find(in: [context], campus: campusFilter)?.place.code else { return nil }
        return "\(code) \(room)"
    }

    public static func match(in texts: [String]) -> LaurierPlace? { find(in: texts)?.place }

    /// Picks the building named in a location line. Longer titles win over a code that also appears,
    /// and a known campus keeps the other campus's buildings out.
    public static func find(in texts: [String], campus: String? = nil) -> LaurierPlaceMatch? {
        let blob = texts.joined(separator: "\n")
        guard !blob.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let key = (campus ?? "") + "\u{1}" + blob
        if let cached = memo.withLock({ $0[key] }) { return cached }
        let found = search(blob, campus: campus)
        memo.withLock { cache in
            if cache.count > 4000 { cache.removeAll(keepingCapacity: true) }
            cache[key] = .some(found)
        }
        return found
    }

    /// Feeds and views re-ask about the same location lines constantly, and every lookup scans every building.
    private static let memo = OSAllocatedUnfairLock<[String: LaurierPlaceMatch?]>(initialState: [:])

    private struct Matcher: @unchecked Sendable {
        let place: LaurierPlace
        let names: [(text: String, regex: NSRegularExpression)]
        let code: (text: String, regex: NSRegularExpression)?
    }

    private static let matchers: [Matcher] = all.map { place in
        var names = [place.name, place.venue.streetAddress].filter { !genericNames.contains($0.lowercased()) }
        if place.id == "rcw" { names.append("Research and Academic Centre – West") }
        if place.id == "rce" { names.append("Research and Academic Centre – East") }
        // The Concourse is the Fred Nichols Campus Centre's main hall; listings name it on its own.
        if place.id == "waterloo-fn" { names.append("Concourse") }
        return Matcher(
            place: place,
            names: names.compactMap { name in nameRegex(name).map { (name, $0) } },
            code: place.code.flatMap { code in codeRegex(code).map { (code, $0) } }
        )
    }

    private static func search(_ blob: String, campus: String?) -> LaurierPlaceMatch? {
        let candidates = campus.flatMap { campus in
            let local = matchers.filter { $0.place.campus.caseInsensitiveCompare(campus) == .orderedSame }
            return local.isEmpty ? nil : local
        } ?? matchers
        var best: (match: LaurierPlaceMatch, score: Int)?
        for matcher in candidates {
            for name in matcher.names where name.text.count > (best?.score ?? 0) && containsName(blob, name) {
                best = (LaurierPlaceMatch(place: matcher.place, room: nil), name.text.count)
            }
            if let code = matcher.code, let found = codeMatch(blob, code, needsRoom: matcher.place.codeNeedsRoom) {
                let score = code.text.count + (found.room == nil ? 0 : 1)
                if score > (best?.score ?? 0) { best = (LaurierPlaceMatch(place: matcher.place, room: found.room), score) }
            }
        }
        return best?.match
    }

    /// Replaces an abbreviated location with the building's map destination when one matches.
    public static func resolve(_ venue: CampusVenue, hints: [String] = []) -> CampusVenue {
        // A pin that already has a map coordinate is that building, even when its name contains another building's title.
        guard venue.latitude == nil, venue.longitude == nil else { return venue }
        guard let place = find(in: hints + [venue.name, venue.streetAddress], campus: venue.city)?.place else { return venue }
        var resolved = place.venue
        if resolved.latitude == nil {
            resolved.latitude = venue.latitude
            resolved.longitude = venue.longitude
        }
        return resolved
    }

    /// The room written beside a building code, such as `2062` in `LH2062`.
    public static func room(in venue: CampusVenue, hints: [String] = []) -> String? {
        find(in: hints + [venue.name, venue.streetAddress], campus: venue.city)?.room
    }

    private static func nameRegex(_ name: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: "(?<![A-Za-z0-9])\(NSRegularExpression.escapedPattern(for: name))(?![A-Za-z0-9])", options: .caseInsensitive)
    }

    private static func containsName(_ text: String, _ name: (text: String, regex: NSRegularExpression)) -> Bool {
        guard text.range(of: name.text, options: .caseInsensitive) != nil else { return false }
        return name.regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// Codes are matched in capitals only, so `om` or `ac` inside ordinary text stay plain words.
    private struct CodeHit { let room: String? }

    private static func codeRegex(_ code: String) -> NSRegularExpression? {
        let escaped = NSRegularExpression.escapedPattern(for: code)
        return try? NSRegularExpression(pattern: "(?<![A-Za-z0-9])\(escaped)(?:[ -]?(\\d{2,4}[A-Za-z]?))?(?![A-Za-z0-9])")
    }

    private static func codeMatch(_ text: String, _ code: (text: String, regex: NSRegularExpression), needsRoom: Bool) -> CodeHit? {
        guard text.contains(code.text) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        for result in code.regex.matches(in: text, range: range) {
            let room = Range(result.range(at: 1), in: text).map { String(text[$0]) }
            if needsRoom && room == nil { continue }
            return CodeHit(room: room)
        }
        return nil
    }
}
