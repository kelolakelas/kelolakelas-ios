import Foundation

public enum PushPermissionStatus: Sendable, Equatable {
    case notDetermined
    case granted
    case denied
}

public protocol PushTokenAPIProtocol: Sendable {
    func registerPushToken(_ payload: PushTokenUpsertRequest) async throws
    func unregisterPushToken(token: String?) async throws -> PushTokenDeleteResponse
}

extension APIClient: PushTokenAPIProtocol {}

/// Coordinates OS push token registration without blocking login or leaking raw tokens.
public actor PushRegistrationManager {
    private let api: PushTokenAPIProtocol
    private let appVersion: String

    private var permissionStatus: PushPermissionStatus = .notDetermined
    private var latestDeviceToken: String?
    private var registeredToken: String?

    public init(api: PushTokenAPIProtocol, appVersion: String = "1.0.0") {
        self.api = api
        self.appVersion = appVersion
    }

    public func updatePermissionStatus(_ status: PushPermissionStatus, isAuthenticated: Bool) async {
        permissionStatus = status
        if status == .granted, isAuthenticated {
            await syncIfPossible()
        }
    }

    public func onDeviceTokenReceived(_ token: String, isAuthenticated: Bool) async {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        latestDeviceToken = trimmed
        if isAuthenticated {
            await syncIfPossible()
        }
    }

    public func syncIfPossible() async {
        guard permissionStatus == .granted, let token = latestDeviceToken else {
            return
        }
        if registeredToken == token {
            return
        }
        let payload = PushTokenUpsertRequest(
            token: token,
            platform: "ios",
            provider: "apns",
            appVersion: appVersion
        )
        do {
            try await api.registerPushToken(payload)
            registeredToken = token
        } catch {
            // Non-blocking: retry on next foreground/token change.
        }
    }

    /// Best-effort server token revocation before logout. Always resets local tracking.
    public func unregisterBeforeLogout() async {
        guard let tokenToDelete = registeredToken ?? latestDeviceToken else {
            return
        }
        registeredToken = nil
        do {
            _ = try await api.unregisterPushToken(token: tokenToDelete)
        } catch {
            // Best-effort only: offline logout must still succeed.
        }
    }

    public func currentRegisteredTokenForTesting() -> String? {
        registeredToken
    }

    public func pendingDeviceTokenForTesting() -> String? {
        latestDeviceToken
    }
}
