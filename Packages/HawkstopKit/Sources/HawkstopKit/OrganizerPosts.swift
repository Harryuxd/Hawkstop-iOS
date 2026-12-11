import Foundation

/// An event a campus organization published through the Hawkstop worker. `draft` is the same EventDraft JSON the
/// Android app writes, so its dates use the default reference-date encoding; the post's own dates are ISO strings
/// the worker indexes and checks.
public struct OrganizerPost: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var organizerID: String
    public var branches: [String]
    public var startsAt: String
    public var endsAt: String?
    public var posterURL: URL?
    public var draft: EventDraft
    public var createdAt: String?
    public var updatedAt: String?

    /// `branches` are every branch the lead host belongs to, so followers of either branch hear about it.
    public init(draft: EventDraft, branches: [CampusBranch], posterURL: URL?) {
        id = draft.id.lowercased()
        organizerID = draft.organizerID ?? ""
        self.branches = branches.map(\.rawValue)
        startsAt = Self.iso(draft.start)
        endsAt = draft.end > draft.start ? Self.iso(draft.end) : nil
        self.posterURL = posterURL
        self.draft = draft
    }

    public var event: CampusEvent { draft.event(posterURL: posterURL) }
    public var eventID: String { "created-" + draft.id }
    public var coHostIDs: [String] { (draft.coHosts ?? []).map(\.id) }
    public func isHosted(by organizerID: String) -> Bool { self.organizerID == organizerID || coHostIDs.contains(organizerID) }

    static func iso(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}

/// Reads and writes organization posts on the Hawkstop worker. Writes carry the organization's ID and posting code.
public enum OrganizerPostsService {
    public static let base = URL(string: "https://api.wluhawkstop.ca/v1/organizers/")!

    public enum Failure: Error, Equatable {
        case wrongCode, tooManyAttempts, notFound, forbidden(String), rejected(String), notConfigured, server(Int)
    }

    public struct Credentials: Sendable, Equatable {
        public let organizerID: String
        public let code: String
        public init(organizerID: String, code: String) { self.organizerID = organizerID; self.code = code }
    }

    public static func fetch(appKey: String, session: URLSession = .shared) async throws -> [OrganizerPost] {
        let data = try await send(request("posts", method: "GET", appKey: appKey), session: session)
        return try JSONDecoder().decode(PostsResponse.self, from: data).posts
    }

    public static func verify(_ credentials: Credentials, appKey: String, session: URLSession = .shared) async throws {
        _ = try await send(request("verify", method: "POST", appKey: appKey, credentials: credentials), session: session)
    }

    /// Returns the poster's public URL.
    public static func uploadPoster(_ data: Data, contentType: String, credentials: Credentials, appKey: String, session: URLSession = .shared) async throws -> URL {
        var request = request("posters", method: "POST", appKey: appKey, credentials: credentials)
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        return try JSONDecoder().decode(PosterResponse.self, from: try await send(request, session: session)).url
    }

    public static func save(_ post: OrganizerPost, notify: Bool, credentials: Credentials, appKey: String, session: URLSession = .shared) async throws -> OrganizerPost {
        var request = request("posts", method: "POST", appKey: appKey, credentials: credentials)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(SaveRequest(post: post, notify: notify))
        return try JSONDecoder().decode(SaveResponse.self, from: try await send(request, session: session)).post
    }

    /// The lead host deletes the post and gets `nil`; a co-host is taken off and gets the updated post.
    public static func delete(id: String, credentials: Credentials, appKey: String, session: URLSession = .shared) async throws -> OrganizerPost? {
        let escaped = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-"))) ?? id
        let data = try await send(request("posts/" + escaped, method: "DELETE", appKey: appKey, credentials: credentials), session: session)
        return try JSONDecoder().decode(DeleteResponse.self, from: data).post
    }

    private static func request(_ path: String, method: String, appKey: String, credentials: Credentials? = nil) -> URLRequest {
        var request = URLRequest(url: URL(string: path, relativeTo: base)!, timeoutInterval: 30)
        request.httpMethod = method
        request.setValue(appKey, forHTTPHeaderField: "X-Hawkstop-App")
        if let credentials {
            request.setValue(credentials.organizerID, forHTTPHeaderField: "X-Organizer-ID")
            request.setValue(credentials.code, forHTTPHeaderField: "X-Organizer-Code")
        }
        return request
    }

    private static func send(_ request: URLRequest, session: URLSession) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let reason = (try? JSONDecoder().decode(ErrorResponse.self, from: data))?.error
        switch status {
        case 200: return data
        case 401: throw Failure.wrongCode
        case 403: throw Failure.forbidden(reason ?? "not allowed")
        case 404: throw Failure.notFound
        case 429: throw Failure.tooManyAttempts
        case 503: throw Failure.notConfigured
        case 400: throw Failure.rejected(reason ?? "invalid post")
        default: throw Failure.server(status)
        }
    }

    public static func decodePosts(_ data: Data) throws -> [OrganizerPost] { try JSONDecoder().decode([OrganizerPost].self, from: data) }
    public static func encodePosts(_ posts: [OrganizerPost]) throws -> Data { try JSONEncoder().encode(posts) }

    private struct PostsResponse: Decodable { let posts: [OrganizerPost] }
    private struct PosterResponse: Decodable { let url: URL }
    private struct SaveRequest: Encodable { let post: OrganizerPost; let notify: Bool }
    private struct SaveResponse: Decodable { let post: OrganizerPost }
    private struct DeleteResponse: Decodable { let post: OrganizerPost? }
    private struct ErrorResponse: Decodable { let error: String }
}
