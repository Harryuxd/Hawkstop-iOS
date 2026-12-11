import Foundation
import Observation
import HawkstopKit

/// Organizations this iPhone can post for. Each one's posting code is checked by the Hawkstop worker, then kept
/// only in the Keychain; anyone on the organization's team (execs, social media, marketing) can add the same code.
@MainActor @Observable
final class OrganizerAccess {
    static let shared = OrganizerAccess()
    private static let account = "organizer-posting-codes"

    private(set) var organizerIDs: Set<String>
    @ObservationIgnored private var codes: [String: String]

    private init() {
        let stored = KeychainItem.read(account: Self.account).flatMap { try? JSONDecoder().decode([String: String].self, from: Data($0.utf8)) } ?? [:]
        codes = stored
        organizerIDs = Set(stored.keys)
    }

    func canPost(for organizerID: String) -> Bool { organizerIDs.contains(organizerID) }

    /// The organizations this iPhone can post for, in the order Laurier lists them.
    var programs: [ResidenceProgram] { ResidenceProgramsDirectory.all.filter { organizerIDs.contains($0.id) } }

    func programs(in branch: CampusBranch) -> [ResidenceProgram] { programs.filter { $0.campusBranches.contains(branch) } }

    func credentials(for organizerID: String) -> OrganizerPostsService.Credentials? {
        codes[organizerID].map { OrganizerPostsService.Credentials(organizerID: organizerID, code: $0) }
    }

    /// Throws `OrganizerAccess.Problem` with copy that can be shown as is.
    func add(_ program: ResidenceProgram, code: String) async throws {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw Problem(message: "Enter your organization’s posting code.") }
        do {
            try await OrganizerPostsService.verify(.init(organizerID: program.id, code: trimmed), appKey: PushRegistration.appKey)
        } catch OrganizerPostsService.Failure.wrongCode {
            throw Problem(message: "That code doesn’t match \(program.name). Check with your team and try again.")
        } catch {
            throw Problem(error)
        }
        var next = codes
        next[program.id] = trimmed
        guard store(next) else { throw Problem(message: "Couldn’t save the code on this iPhone. Try again.") }
    }

    func remove(_ organizerID: String) {
        var next = codes
        next[organizerID] = nil
        store(next)
    }

    /// Runs a write as `organizerID`. A rejected code means it was replaced on the server, so it's removed here.
    func authorized<T>(as organizerID: String, _ operation: (OrganizerPostsService.Credentials) async throws -> T) async throws -> T {
        guard let credentials = credentials(for: organizerID) else {
            throw Problem(message: "Add this organization’s posting code in Settings first.")
        }
        do {
            return try await operation(credentials)
        } catch OrganizerPostsService.Failure.wrongCode {
            remove(organizerID)
            let name = ResidenceProgramsDirectory.program(id: organizerID)?.name ?? "this organization"
            throw Problem(message: "The posting code for \(name) has changed. Ask your team for the new one and add it again in Settings.")
        } catch {
            throw Problem(error)
        }
    }

    @discardableResult
    private func store(_ next: [String: String]) -> Bool {
        let saved: Bool
        if next.isEmpty {
            KeychainItem.delete(account: Self.account)
            saved = true
        } else if let data = try? JSONEncoder().encode(next), let text = String(data: data, encoding: .utf8) {
            saved = KeychainItem.save(text, account: Self.account)
        } else {
            saved = false
        }
        if saved {
            codes = next
            organizerIDs = Set(next.keys)
        }
        return saved
    }

    struct Problem: LocalizedError {
        let message: String
        var errorDescription: String? { message }

        init(message: String) { self.message = message }

        init(_ error: Error) {
            if let problem = error as? Problem { self = problem; return }
            switch error as? OrganizerPostsService.Failure {
            case .wrongCode: message = "That posting code isn’t right. Check with your team and try again."
            case .tooManyAttempts: message = "Too many tries. Wait 15 minutes, then try again."
            case .notFound: message = "This event was already deleted."
            case .forbidden(let reason): message = "Hawkstop didn’t allow that (\(reason))."
            case .rejected(let reason): message = "Hawkstop couldn’t publish this event (\(reason)). Check the details and try again."
            case .notConfigured, .server: message = "Hawkstop is having trouble right now. Try again in a moment."
            case nil: message = "Couldn’t reach Hawkstop. Check your connection and try again."
            }
        }
    }
}
