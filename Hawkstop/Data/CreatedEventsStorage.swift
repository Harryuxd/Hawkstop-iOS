import Foundation
import UIKit
import HawkstopKit

/// Separate files keep public feed refreshes from replacing authored events or unfinished drafts.
enum CreatedEventsStorage {
    static var directory: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Hawkstop") }
    static var posters: URL { directory.appendingPathComponent("created-posters") }
    static func read<T: Decodable>(_ type: T.Type, name: String) -> T? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
    static func write<T: Encodable>(_ value: T, name: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: directory.appendingPathComponent(name), options: .atomic)
    }
    static func savePoster(_ data: Data, fileExtension: String = "jpg") throws -> String {
        try FileManager.default.createDirectory(at: posters, withIntermediateDirectories: true)
        let name = UUID().uuidString + "." + fileExtension
        try data.write(to: posters.appendingPathComponent(name), options: .atomic)
        return name
    }
    static func posterURL(_ filename: String?) -> URL? { filename.map { posters.appendingPathComponent($0) } }
    static func removeDraft(name: String = "event-draft.json") throws {
        let url = directory.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}
