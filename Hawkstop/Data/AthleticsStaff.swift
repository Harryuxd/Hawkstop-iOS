import Foundation
import Observation
import Security
import HawkstopKit

/// Laurier Athletics staff unlock posting with the shared access code. The code lives only in the Keychain
/// and is sent only to the Hawkstop worker.
@MainActor @Observable
final class AthleticsStaff {
    static let shared = AthleticsStaff()
    private static let account = "athletics-staff-code"

    private(set) var isSignedIn: Bool
    @ObservationIgnored private var code: String?

    private init() {
        code = KeychainItem.read(account: Self.account)
        isSignedIn = code != nil
    }

    /// Throws `AthleticsStaff.Problem` with copy that can be shown as is.
    func signIn(code: String) async throws {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw Problem(message: "Enter the staff access code.") }
        do {
            try await AthleticsPostsService.verify(code: trimmed, appKey: PushRegistration.appKey)
        } catch AthleticsPostsService.Failure.notFound {
            throw Problem(AthleticsPostsService.Failure.notConfigured)
        } catch {
            throw Problem(error)
        }
        guard KeychainItem.save(trimmed, account: Self.account) else { throw Problem(message: "Couldn’t save the code on this iPhone. Try again.") }
        self.code = trimmed
        isSignedIn = true
    }

    func signOut() {
        KeychainItem.delete(account: Self.account)
        code = nil
        isSignedIn = false
    }

    func save(_ post: AthleticsPost, notify: Bool) async throws -> (post: AthleticsPost, notified: Int) {
        try await authorized { try await AthleticsPostsService.save(post, notify: notify, code: $0, appKey: PushRegistration.appKey) }
    }

    func delete(_ post: AthleticsPost) async throws {
        try await authorized { code in
            do { try await AthleticsPostsService.delete(id: post.id, code: code, appKey: PushRegistration.appKey) }
            catch AthleticsPostsService.Failure.notFound {}
        }
    }

    /// A rejected code means it was changed on the server, so this iPhone signs out.
    private func authorized<T>(_ operation: (String) async throws -> T) async throws -> T {
        guard let code else { throw Problem(message: "Sign in as Athletics staff in Settings first.") }
        do {
            return try await operation(code)
        } catch AthleticsPostsService.Failure.wrongCode {
            signOut()
            throw Problem(message: "The staff access code has changed. Sign in again in Settings.")
        } catch {
            throw Problem(error)
        }
    }

    struct Problem: LocalizedError {
        let message: String
        var errorDescription: String? { message }

        init(message: String) { self.message = message }

        init(_ error: Error) {
            if let problem = error as? Problem { self = problem; return }
            switch error as? AthleticsPostsService.Failure {
            case .wrongCode: message = "That code isn’t right. Check with Laurier Athletics and try again."
            case .notConfigured: message = "Staff posting isn’t set up yet. Try again later."
            case .tooManyAttempts: message = "Too many tries. Wait 15 minutes, then try again."
            case .notFound: message = "This post was already deleted."
            case .rejected(let reason): message = "Hawkstop couldn’t save this post (\(reason)). Check the details and try again."
            case .server: message = "Hawkstop is having trouble right now. Try again in a moment."
            case nil: message = "Couldn’t reach Hawkstop. Check your connection and try again."
            }
        }
    }
}

/// A generic password stored for this device only, never synced or backed up to other devices.
enum KeychainItem {
    private static let service = "ca.hawkstop.wlu"

    static func read(account: String) -> String? {
        var query = base(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func save(_ value: String, account: String) -> Bool {
        delete(account: account)
        var query = base(account)
        query[kSecValueData as String] = Data(value.utf8)
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func delete(account: String) {
        SecItemDelete(base(account) as CFDictionary)
    }

    private static func base(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
}
