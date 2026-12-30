import Foundation
import Security

public struct StoredTokens: Codable, Sendable, Equatable {
    public let accessToken: String
    public let refreshToken: String
    public let sessionId: String?
    public let accessExpiresAt: String?
    public let refreshExpiresAt: String?

    public init(
        accessToken: String,
        refreshToken: String,
        sessionId: String? = nil,
        accessExpiresAt: String? = nil,
        refreshExpiresAt: String? = nil
    ) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.sessionId = sessionId
        self.accessExpiresAt = accessExpiresAt
        self.refreshExpiresAt = refreshExpiresAt
    }

    public func updatingAccessToken(
        _ newAccessToken: String,
        sessionId: String? = nil,
        accessExpiresAt: String? = nil
    ) -> StoredTokens {
        StoredTokens(
            accessToken: newAccessToken,
            refreshToken: refreshToken,
            sessionId: sessionId ?? self.sessionId,
            accessExpiresAt: accessExpiresAt ?? self.accessExpiresAt,
            refreshExpiresAt: refreshExpiresAt
        )
    }
}

public protocol TokenStoreProtocol: Sendable {
    func load() -> StoredTokens?
    func save(_ tokens: StoredTokens) throws
    func clear()
}

public enum TokenStoreError: Error, Sendable {
    case keychainFailure(OSStatus)
    case encodingFailure
}

/// Persists session tokens exclusively in the iOS Keychain (never UserDefaults).
public final class KeychainTokenStore: TokenStoreProtocol, @unchecked Sendable {
    private let service: String
    private let account: String
    private let lock = NSLock()

    public init(service: String = "com.kelolakelas.app.auth", account: String = "session_tokens") {
        self.service = service
        self.account = account
    }

    public func load() -> StoredTokens? {
        lock.lock()
        defer { lock.unlock() }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return try? JSONDecoder().decode(StoredTokens.self, from: data)
    }

    public func save(_ tokens: StoredTokens) throws {
        lock.lock()
        defer { lock.unlock() }

        guard let data = try? JSONEncoder().encode(tokens) else {
            throw TokenStoreError.encodingFailure
        }

        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(deleteQuery as CFDictionary)

        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: data,
        ]
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw TokenStoreError.keychainFailure(status)
        }
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

public final class InMemoryTokenStore: TokenStoreProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: StoredTokens?

    public init(initial: StoredTokens? = nil) {
        self.stored = initial
    }

    public func load() -> StoredTokens? {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    public func save(_ tokens: StoredTokens) throws {
        lock.lock()
        defer { lock.unlock() }
        stored = tokens
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        stored = nil
    }
}
