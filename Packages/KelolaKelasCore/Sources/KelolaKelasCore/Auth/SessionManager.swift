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
    case platformAdminWebOnly(user: AuthMeResponse)
    case noActiveMemberships(user: AuthMeResponse)
}

@MainActor
public final class SessionManager: ObservableObject {
    @Published public private(set) var state: SessionState = .booting
    @Published public private(set) var isBusy = false
    @Published public var bannerMessage: String?
    @Published public var bannerIsError = true
    @Published public private(set) var pendingPushTarget: PushDeepLinkTarget?
    @Published public private(set) var pendingCrossTenantSwitch: (tenantId: String, target: PushDeepLinkTarget)?

    public let apiClient: APIClient
    public let tokenStore: TokenStoreProtocol
    public let pushManager: PushRegistrationManager
    public let deepLinkRouter: DeepLinkRouter
    public let cacheStore: LocalCacheStoreProtocol

    private var tenantTeardownHandlers: [UUID: @MainActor () -> Void] = [:]

    public init(
        apiClient: APIClient,
        pushManager: PushRegistrationManager? = nil,
        deepLinkRouter: DeepLinkRouter? = nil,
        cacheStore: LocalCacheStoreProtocol = InMemoryLocalCacheStore()
    ) {
        self.apiClient = apiClient
        self.tokenStore = apiClient.tokenStore
        self.pushManager = pushManager ?? PushRegistrationManager(
            api: apiClient,
            appVersion: apiClient.configuration.appVersion
        )
        self.deepLinkRouter = deepLinkRouter ?? DeepLinkRouter()
        self.cacheStore = cacheStore
    }

    public func wireExpirationHandler() async {
        await apiClient.setOnSessionExpired { [weak self] in
            await self?.handleSessionExpired()
        }
    }

    @discardableResult
    public func registerTenantTeardown(_ handler: @escaping @MainActor () -> Void) -> UUID {
        let id = UUID()
        tenantTeardownHandlers[id] = handler
        return id
    }

    public func unregisterTenantTeardown(_ id: UUID) {
        tenantTeardownHandlers.removeValue(forKey: id)
    }

    public var isAuthenticated: Bool {
        switch state {
        case .parent, .tenantOps, .platformAdminWebOnly, .noActiveMemberships: return true
        default: return false
        }
    }

    public var activeTenantId: String? {
        if case .tenantOps(let user, _, _, _) = state { return user.tenantId }
        return nil
    }

    public func clearBanner() {
        bannerMessage = nil
    }

    public func setInfoBanner(_ message: String) {
        bannerIsError = false
        bannerMessage = message
    }

    public func setErrorBanner(_ message: String) {
        bannerIsError = true
        bannerMessage = message
    }

    public func handlePushPayload(_ data: [String: String]) {
        guard let target = ChatController.routeFromPushPayload(data) else { return }
        switch CrossTenantPushHandler.evaluate(target: target, activeTenantId: activeTenantId) {
        case .openDirectly:
            pendingCrossTenantSwitch = nil
            pendingPushTarget = target
        case .requireTenantSwitch(let targetTenantId, let routed):
            pendingCrossTenantSwitch = (targetTenantId, routed)
        }
    }

    public func consumePendingPushTarget() -> PushDeepLinkTarget? {
        let value = pendingPushTarget
        pendingPushTarget = nil
        return value
    }

    public func dismissCrossTenantSwitch() {
        pendingCrossTenantSwitch = nil
    }

    public func confirmCrossTenantSwitch() async {
        guard let pending = pendingCrossTenantSwitch else { return }
        pendingCrossTenantSwitch = nil
        await switchTenant(to: pending.tenantId)
        if activeTenantId == pending.tenantId {
            pendingPushTarget = pending.target
        }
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
            state = .bootstrapError(message: ErrorMapper.userMessage(for: error))
        }
    }

    public func login(email: String, password: String) async {
        isBusy = true
        clearBanner()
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
            setErrorBanner(ErrorMapper.userMessage(for: error))
        }
    }

    public func registerParent(email: String, password: String, firstName: String, lastName: String, phone: String?) async -> Bool {
        isBusy = true
        clearBanner()
        defer { isBusy = false }

        do {
            _ = try await apiClient.register(
                RegisterRequest(email: email, password: password, firstName: firstName, lastName: lastName, phone: phone, isParent: true)
            )
            setInfoBanner("Akun berhasil dibuat. Silakan masuk.")
            return true
        } catch {
            setErrorBanner(ErrorMapper.userMessage(for: error))
            return false
        }
    }

    public func registerTenant(_ payload: RegisterTenantRequest) async -> Bool {
        isBusy = true
        clearBanner()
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
                setInfoBanner("Organisasi berhasil dibuat. Silakan masuk.")
            }
            return true
        } catch {
            setErrorBanner(ErrorMapper.userMessage(for: error))
            return false
        }
    }

    public func requestPasswordReset(email: String) async -> Bool {
        isBusy = true
        clearBanner()
        defer { isBusy = false }

        do {
            try await apiClient.requestPasswordReset(email: email)
            setInfoBanner("Jika email terdaftar, tautan reset kata sandi telah dikirim.")
            return true
        } catch {
            setErrorBanner(ErrorMapper.userMessage(for: error))
            return false
        }
    }

    public func confirmPasswordReset(token: String, password: String) async -> Bool {
        isBusy = true
        clearBanner()
        defer { isBusy = false }

        do {
            try await apiClient.confirmPasswordReset(token: token, password: password)
            await pushManager.unregisterBeforeLogout()
            await apiClient.refreshCoordinator.invalidateForLogout()
            runTenantTeardown()
            await cacheStore.clearAll()
            deepLinkRouter.clearAll()
            state = .unauthenticated(message: "Kata sandi berhasil diperbarui. Silakan masuk kembali.")
            return true
        } catch {
            setErrorBanner(ErrorMapper.userMessage(for: error))
            return false
        }
    }

    public func switchTenant(to tenantId: String) async {
        isBusy = true
        clearBanner()
        defer { isBusy = false }
        var tokenSwapped = false

        do {
            let switched = try await apiClient.switchTenant(tenantId: tenantId)
            guard let existing = tokenStore.load() else {
                await handleSessionExpired()
                return
            }
            runTenantTeardown()
            await cacheStore.clearAll()
            let updated = existing.updatingAccessToken(
                switched.token,
                sessionId: switched.sessionId,
                accessExpiresAt: switched.accessExpiresAt
            )
            try tokenStore.save(updated)
            tokenSwapped = true
            let me = try await apiClient.fetchMe()
            await finishBootstrap(for: me)
        } catch let error as APIError where error.isAuthFailure {
            await handleSessionExpired()
        } catch {
            if tokenSwapped {
                state = .bootstrapError(message: ErrorMapper.userMessage(for: error))
            } else {
                setErrorBanner(ErrorMapper.userMessage(for: error))
            }
        }
    }

    public func refreshAfterInvitationAccepted(tenantId: String? = nil) async {
        if let tenantId, !tenantId.isEmpty {
            await switchTenant(to: tenantId)
        } else {
            await bootstrap()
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
        await cacheStore.clearAll()
        deepLinkRouter.clearAll()
        pendingPushTarget = nil
        pendingCrossTenantSwitch = nil
        clearBanner()
        state = .unauthenticated(message: nil)
    }

    private func handleSessionExpired() async {
        await apiClient.refreshCoordinator.invalidateForLogout()
        runTenantTeardown()
        await cacheStore.clearAll()
        deepLinkRouter.clearAll()
        pendingPushTarget = nil
        pendingCrossTenantSwitch = nil
        state = .unauthenticated(message: ErrorMapper.userMessage(for: APIError.sessionExpired))
    }

    private func finishBootstrap(for me: AuthMeResponse) async {
        if me.isParent {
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
            if me.isPlatformAdmin {
                state = .platformAdminWebOnly(user: me)
            } else {
                state = .noActiveMemberships(user: me)
            }
            return
        }

        // Do not overwrite membershipError from fetchMemberships() with a second call.
        if membershipError == nil {
            do {
                activeMembership = try await apiClient.fetchOwnMembership()
            } catch let error as APIError where error.isAuthFailure {
                await handleSessionExpired()
                return
            } catch {
                activeMembership = nil
                membershipError = ErrorMapper.userMessage(for: error)
            }
        }

        state = .tenantOps(
            user: me,
            memberships: memberships,
            activeMembership: activeMembership,
            membershipError: membershipError
        )
    }

    private func runTenantTeardown() {
        let handlers = Array(tenantTeardownHandlers.values)
        for handler in handlers {
            handler()
        }
    }
}
