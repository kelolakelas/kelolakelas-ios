import Foundation

public typealias RefreshExecutor = @Sendable (_ refreshToken: String) async throws -> RefreshResponse

/// Serializes token refreshes so concurrent 401 responses share exactly one
/// `/api/v1/auth/refresh` call and logout always wins over an in-flight refresh.
public actor TokenRefreshCoordinator {
    private let tokenStore: TokenStoreProtocol
    private let refreshExecutor: RefreshExecutor
    private var onSessionExpired: (@Sendable () async -> Void)?

    private var generation: UInt64 = 0
    private var inFlightTask: Task<StoredTokens, Error>?

    public init(
        tokenStore: TokenStoreProtocol,
        refreshExecutor: @escaping RefreshExecutor,
        onSessionExpired: (@Sendable () async -> Void)? = nil
    ) {
        self.tokenStore = tokenStore
        self.refreshExecutor = refreshExecutor
        self.onSessionExpired = onSessionExpired
    }

    public func setOnSessionExpired(_ handler: (@Sendable () async -> Void)?) {
        self.onSessionExpired = handler
    }

    public func invalidateForLogout() {
        generation &+= 1
        inFlightTask?.cancel()
        inFlightTask = nil
        tokenStore.clear()
    }

    public func currentGeneration() -> UInt64 {
        generation
    }

    public func refreshIfNeeded(failedAccessToken: String) async throws -> StoredTokens {
        let requestGeneration = generation

        guard let stored = tokenStore.load() else {
            throw APIError.sessionExpired
        }

        // Another request already rotated the token since this request started.
        if stored.accessToken != failedAccessToken {
            return stored
        }

        if let existing = inFlightTask {
            return try await existing.value
        }

        let startGeneration = requestGeneration
        let refreshToken = stored.refreshToken
        let executor = refreshExecutor
        let store = tokenStore

        let task = Task<StoredTokens, Error> {
            let refreshed = try await executor(refreshToken)
            return StoredTokens(
                accessToken: refreshed.token,
                refreshToken: refreshed.refreshToken,
                sessionId: refreshed.sessionId ?? stored.sessionId,
                accessExpiresAt: refreshed.accessExpiresAt,
                refreshExpiresAt: refreshed.refreshExpiresAt
            )
        }
        inFlightTask = task

        do {
            let updated = try await task.value
            inFlightTask = nil

            // If logout (or another invalidation) occurred while refreshing,
            // discard the rotated token so it is never resurrected into Keychain.
            guard startGeneration == generation else {
                throw APIError.cancelled
            }
            try store.save(updated)
            return updated
        } catch {
            inFlightTask = nil
            guard startGeneration == generation else {
                throw APIError.cancelled
            }
            if let apiError = error as? APIError, apiError.isAuthFailure {
                store.clear()
                if let handler = onSessionExpired {
                    await handler()
                }
                throw APIError.sessionExpired
            }
            throw error
        }
    }
}
