import Foundation

public enum SessionState: Equatable, Sendable {
    case booting
    case unauthenticated(message: String?)
    case bootstrapError(message: String)
    case parent(user: AuthMeResponse)
    case tenantOps(
        user: AuthMeResponse,
        memberships: [TenantMembershipChoice],
        activeMembership: OwnMembershipResponse?,
        membershipError: String?
    )
    case noActiveMemberships(user: AuthMeResponse)
}

@MainActor
public final class SessionManager: ObservableObject {
    @Published public private(set) var state: SessionState = .booting
    @Published public private(set) var isBusy = false
    @Published public var bannerMessage: String?

    public let apiClient: APIClient
    public let tokenStore: TokenStoreProtocol
    public let pushManager: PushRegistrationManager
    public let deepLinkRouter: DeepLinkRouter

    private var tenantTeardownHandlers: [@MainActor () -> Void] = []

    public init(
        apiClient: APIClient,
        pushManager: PushRegistrationManager? = nil,
        deepLinkRouter: DeepLinkRouter? = nil
    ) {
        self.apiClient = apiClient
        self.tokenStore = apiClient.tokenStore
        self.pushManager = pushManager ?? PushRegistrationManager(
            api: apiClient,
            appVersion: apiClient.configuration.appVersion
        )
        self.deepLinkRouter = deepLinkRouter ?? DeepLinkRouter()
    }

    public func wireExpirationHandler() async {
        await apiClient.setOnSessionExpired { [weak self] in
            await self?.handleSessionExpired()
        }
    }

    public func registerTenantTeardown(_ handler: @escaping @MainActor () -> Void) {
        tenantTeardownHandlers.append(handler)
    }

    public func bootstrap() async {
        await wireExpirationHandler()
        guard tokenStore.load() != nil else {
            state = .unauthenticated(message: nil)
            return
        }

        state = .booting
        do {
            let me = try await apiClient.fetchMe()
            await finishBootstrap(for: me)
        } catch let error as APIError where error.isAuthFailure {
            await handleSessionExpired()
        } catch {
            // Network/5xx must NOT wipe Keychain — let user retry cleanly.
            state = .bootstrapError(message: ErrorMapper.userMessage(for: error))
        }
    }

    public func login(email: String, password: String) async {
        isBusy = true
        bannerMessage = nil
        defer { isBusy = false }

        do {
            let response = try await apiClient.login(email: email, password: password)
            let tokens = StoredTokens(
                accessToken: response.token,
                refreshToken: response.refreshToken,
                sessionId: response.sessionId,
                accessExpiresAt: response.accessExpiresAt,
                refreshExpiresAt: response.refreshExpiresAt
            )
            try tokenStore.save(tokens)
            let me = try await apiClient.fetchMe()
            await finishBootstrap(for: me)
        } catch {
            bannerMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func registerParent(
        email: String,
        password: String,
        firstName: String,
        lastName: String,
        phone: String?
    ) async -> Bool {
        isBusy = true
        bannerMessage = nil
        defer { isBusy = false }

        do {
            _ = try await apiClient.register(
                RegisterRequest(
                    email: email,
                    password: password,
                    firstName: firstName,
                    lastName: lastName,
                    phone: phone,
                    isParent: true
                )
            )
            bannerMessage = "Akun berhasil dibuat. Silakan masuk."
            return true
        } catch {
            bannerMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func registerTenant(_ payload: RegisterTenantRequest) async -> Bool {
        isBusy = true
        bannerMessage = nil
        defer { isBusy = false }

        do {
            let response = try await apiClient.registerTenant(payload)
            if let refresh = response.refreshToken, !refresh.isEmpty {
                try tokenStore.save(
                    StoredTokens(
                        accessToken: response.token,
                        refreshToken: refresh,
                        sessionId: response.sessionId,
                        accessExpiresAt: response.accessExpiresAt,
                        refreshExpiresAt: response.refreshExpiresAt
                    )
                )
                let me = try await apiClient.fetchMe()
                await finishBootstrap(for: me)
            } else {
                bannerMessage = "Organisasi berhasil dibuat. Silakan masuk."
            }
            return true
        } catch {
            bannerMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func requestPasswordReset(email: String) async -> Bool {
        isBusy = true
        bannerMessage = nil
        defer { isBusy = false }

        do {
            try await apiClient.requestPasswordReset(email: email)
            bannerMessage = "Jika email terdaftar, tautan reset kata sandi telah dikirim."
            return true
        } catch {
            bannerMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func confirmPasswordReset(token: String, password: String) async -> Bool {
        isBusy = true
        bannerMessage = nil
        defer { isBusy = false }

        do {
            try await apiClient.confirmPasswordReset(token: token, password: password)
            await apiClient.refreshCoordinator.invalidateForLogout()
            runTenantTeardown()
            deepLinkRouter.clearActiveRoute()
            state = .unauthenticated(message: "Kata sandi berhasil diperbarui. Silakan masuk kembali.")
            return true
        } catch {
            bannerMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func switchTenant(to tenantId: String) async {
        isBusy = true
        bannerMessage = nil
        defer { isBusy = false }

        do {
            let switched = try await apiClient.switchTenant(tenantId: tenantId)
            guard let existing = tokenStore.load() else {
                await handleSessionExpired()
                return
            }
            // Clear all old tenant state/caches/sockets BEFORE exposing the new tenant context.
            runTenantTeardown()
            let updated = existing.updatingAccessToken(
                switched.token,
                sessionId: switched.sessionId,
                accessExpiresAt: switched.accessExpiresAt
            )
            try tokenStore.save(updated)
            let me = try await apiClient.fetchMe()
            await finishBootstrap(for: me)
        } catch {
            bannerMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func retryMembershipLoad() async {
        guard case .tenantOps(let user, _, _, _) = state else {
            await bootstrap()
            return
        }
        await loadTenantShell(for: user)
    }

    public func logout(allDevices: Bool = false) async {
        isBusy = true
        defer { isBusy = false }

        await pushManager.unregisterBeforeLogout()
        do {
            _ = try await apiClient.logout(allDevices: allDevices)
        } catch {
            // Best-effort server revocation: always clear local session even offline.
        }
        await apiClient.refreshCoordinator.invalidateForLogout()
        runTenantTeardown()
        deepLinkRouter.clearAll()
        state = .unauthenticated(message: nil)
    }

    private func handleSessionExpired() async {
        await apiClient.refreshCoordinator.invalidateForLogout()
        runTenantTeardown()
        deepLinkRouter.clearAll()
        state = .unauthenticated(message: ErrorMapper.userMessage(for: APIError.sessionExpired))
    }

    private func finishBootstrap(for me: AuthMeResponse) async {
        if me.isParent {
            // Parents never call /auth/memberships or /members/me/membership (those return 403).
            state = .parent(user: me)
        } else {
            await loadTenantShell(for: me)
        }
        deepLinkRouter.consumePendingRouteIfAuthenticated()
        await pushManager.syncIfPossible()
    }

    private func loadTenantShell(for me: AuthMeResponse) async {
        var memberships: [TenantMembershipChoice] = []
        var activeMembership: OwnMembershipResponse?
        var membershipError: String?

        do {
            memberships = try await apiClient.fetchMemberships()
        } catch let error as APIError where error.isAuthFailure {
            await handleSessionExpired()
            return
        } catch {
            membershipError = ErrorMapper.userMessage(for: error)
        }

        if memberships.isEmpty && membershipError == nil {
            state = .noActiveMemberships(user: me)
            return
        }

        do {
            activeMembership = try await apiClient.fetchOwnMembership()
        } catch let error as APIError where error.isAuthFailure {
            await handleSessionExpired()
            return
        } catch {
            // Fail-closed: navigation hides permission-gated items until verified.
            activeMembership = nil
            membershipError = ErrorMapper.userMessage(for: error)
        }

        state = .tenantOps(
            user: me,
            memberships: memberships,
            activeMembership: activeMembership,
            membershipError: membershipError
        )
    }

    private func runTenantTeardown() {
        for handler in tenantTeardownHandlers {
            handler()
        }
    }
}
