import Foundation
import UIKit
import HawkstopKit

/// The profile photo is a single JPEG kept beside authored events, in the app's Application Support folder, so it
/// never ships to another device and survives feed refreshes. Only the filename is stored in `@AppStorage`.
enum ProfilePhotoStorage {
    private static var directory: URL { CreatedEventsStorage.directory.appendingPathComponent("profile") }

    static func url(_ filename: String?) -> URL? {
        guard let filename, !filename.isEmpty else { return nil }
        return directory.appendingPathComponent(filename)
    }

    /// Writes a new JPEG and returns its filename. The caller removes any previous file after storing the new name.
    static func save(_ data: Data) throws -> String {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = UUID().uuidString + ".jpg"
        try data.write(to: directory.appendingPathComponent(name), options: .atomic)
        return name
    }

    static func remove(_ filename: String?) {
        guard let url = url(filename), FileManager.default.fileExists(atPath: url.path) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// Loads the stored photo, or `nil` when there is none or the file has gone missing (so callers fall back to initials).
    static func loadImage(filename: String?) -> UIImage? {
        guard let url = url(filename) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
}

/// A pickable interest: a stable stored key, a display label, and a Font Awesome glyph for its chip.
struct ProfileInterestOption: Identifiable, Hashable {
    let id: String
    let label: String
    let icon: FontAwesomeIcon
}

/// Interests chosen from a fixed catalog, persisted as a JSON array of option keys in `@AppStorage`.
enum ProfileInterests {
    static let maxCount = 12

    /// The options a student can pick, led by the five from the reference profile.
    static let catalog: [ProfileInterestOption] = [
        .init(id: "movies", label: "Movies", icon: .film),
        .init(id: "cooking", label: "Cooking", icon: .utensils),
        .init(id: "reading", label: "Reading", icon: .book),
        .init(id: "fitness", label: "Fitness", icon: .heartPulse),
        .init(id: "travel", label: "Travel", icon: .map),
        .init(id: "music", label: "Music", icon: .music),
        .init(id: "gaming", label: "Gaming", icon: .gamepad),
        .init(id: "art", label: "Art", icon: .palette),
        .init(id: "technology", label: "Technology", icon: .laptopCode),
        .init(id: "sports", label: "Sports", icon: .personRunning),
        .init(id: "academics", label: "Academics", icon: .graduationCap),
        .init(id: "volunteering", label: "Volunteering", icon: .handHoldingHeart),
        .init(id: "networking", label: "Networking", icon: .users),
        .init(id: "science", label: "Science", icon: .flask),
        .init(id: "nature", label: "Nature", icon: .seedling),
    ]

    static func option(for key: String) -> ProfileInterestOption? {
        catalog.first { $0.id == key }
    }

    static func decode(_ raw: String) -> [String] {
        guard let data = raw.data(using: .utf8),
              let items = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return items
    }

    static func encode(_ items: [String]) -> String {
        guard let data = try? JSONEncoder().encode(items), let raw = String(data: data, encoding: .utf8) else { return "" }
        return raw
    }

    /// Adds or removes an option key, keeping catalog order and honouring the count cap.
    static func toggling(_ key: String, in keys: [String]) -> [String] {
        if keys.contains(key) {
            return keys.filter { $0 != key }
        }
        guard keys.count < maxCount else { return keys }
        let updated = keys + [key]
        return catalog.map(\.id).filter(updated.contains)
    }
}
