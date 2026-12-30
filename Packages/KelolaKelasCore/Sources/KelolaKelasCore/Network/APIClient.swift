import Foundation

public final class APIClient: Sendable {
    public let configuration: AppConfiguration
    public let tokenStore: TokenStoreProtocol
    public let refreshCoordinator: TokenRefreshCoordinator
    private let transport: HTTPTransport
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    public init(
        configuration: AppConfiguration,
        tokenStore: TokenStoreProtocol,
        transport: HTTPTransport = URLSessionTransport(),
        onSessionExpired: (@Sendable () async -> Void)? = nil
    ) {
        self.configuration = configuration
        self.tokenStore = tokenStore
        self.transport = transport
        self.decoder = JSONDecoder()
        self.encoder = JSONEncoder()

        let baseURL = configuration.apiBaseURL
        let refreshTransport = transport
        self.refreshCoordinator = TokenRefreshCoordinator(
            tokenStore: tokenStore,
            refreshExecutor: { refreshToken in
                var request = Self.buildBaseRequest(
                    baseURL: baseURL,
                    path: "/api/v1/auth/refresh",
                    method: "POST",
                    body: try JSONEncoder().encode(RefreshRequest(refreshToken: refreshToken))
                )
                request.setValue(nil, forHTTPHeaderField: "Origin")
                let response = try await refreshTransport.send(request)
                return try Self.decodeEnvelope(RefreshResponse.self, from: response)
            },
            onSessionExpired: onSessionExpired
        )
    }

    public func setOnSessionExpired(_ handler: (@Sendable () async -> Void)?) async {
        await refreshCoordinator.setOnSessionExpired(handler)
    }

    // MARK: - Public Auth

    public func login(email: String, password: String, deviceLabel: String? = "iOS App") async throws -> LoginResponse {
        let payload = LoginRequest(
            email: email.trimmingCharacters(in: .whitespacesAndNewlines),
            password: password,
            deviceLabel: deviceLabel
        )
        return try await sendPublic(path: "/api/v1/auth/login", method: "POST", body: payload)
    }

    public func register(_ payload: RegisterRequest) async throws -> RegisterResponse {
        try await sendPublic(path: "/api/v1/auth/register", method: "POST", body: payload)
    }

    public func registerTenant(_ payload: RegisterTenantRequest) async throws -> RegisterTenantResponse {
        try await sendPublic(path: "/api/v1/tenants/register", method: "POST", body: payload)
    }

    public func requestPasswordReset(email: String) async throws {
        let payload = PasswordResetRequestPayload(email: email.trimmingCharacters(in: .whitespacesAndNewlines))
        let _: EmptyData? = try await sendPublicOptional(path: "/api/v1/auth/password-reset/request", method: "POST", body: payload)
    }

    public func confirmPasswordReset(token: String, password: String) async throws {
        let payload = PasswordResetConfirmPayload(token: token.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
        let _: EmptyData? = try await sendPublicOptional(path: "/api/v1/auth/password-reset/confirm", method: "POST", body: payload)
    }

    // MARK: - Session & Tenant

    public func logout(allDevices: Bool = false) async throws -> LogoutResponse {
        try await sendAuthenticated(
            path: "/api/v1/auth/logout",
            method: "POST",
            body: LogoutRequest(allDevices: allDevices),
            allowRefreshRetry: false
        )
    }

    public func fetchMe() async throws -> AuthMeResponse {
        try await sendAuthenticated(path: "/api/v1/auth/me", method: "GET")
    }

    public func fetchMemberships() async throws -> [TenantMembershipChoice] {
        try await sendAuthenticated(path: "/api/v1/auth/memberships", method: "GET")
    }

    public func fetchOwnMembership() async throws -> OwnMembershipResponse {
        try await sendAuthenticated(path: "/api/v1/members/me/membership", method: "GET")
    }

    public func switchTenant(tenantId: String) async throws -> SwitchTenantResponse {
        try await sendAuthenticated(
            path: "/api/v1/auth/tenant",
            method: "POST",
            body: SwitchTenantRequest(tenantId: tenantId)
        )
    }

    // MARK: - Device Push Tokens

    public func registerPushToken(_ payload: PushTokenUpsertRequest) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptional(
            path: "/api/v1/devices/push-token",
            method: "PUT",
            body: payload
        )
    }

    public func unregisterPushToken(token: String? = nil) async throws -> PushTokenDeleteResponse {
        try await sendAuthenticated(
            path: "/api/v1/devices/push-token",
            method: "DELETE",
            body: PushTokenDeleteRequest(token: token),
            allowRefreshRetry: false
        )
    }

    // MARK: - Request Execution Helpers

    public func makeRequest(
        path: String,
        method: String,
        queryItems: [URLQueryItem] = [],
        body: Data? = nil,
        bearerToken: String? = nil
    ) -> URLRequest {
        var request = Self.buildBaseRequest(
            baseURL: configuration.apiBaseURL,
            path: path,
            method: method,
            queryItems: queryItems,
            body: body
        )
        // Mobile clients must never send a browser Origin header to the Rust Gateway.
        request.setValue(nil, forHTTPHeaderField: "Origin")
        if let bearerToken, !bearerToken.isEmpty {
            request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    public func sendAuthenticated<T: Decodable & Sendable>(
        path: String,
        method: String,
        queryItems: [URLQueryItem] = [],
        allowRefreshRetry: Bool = true
    ) async throws -> T {
        let response = try await executeAuthenticated(
            path: path,
            method: method,
            queryItems: queryItems,
            body: nil,
            allowRefreshRetry: allowRefreshRetry
        )
        return try Self.decodeEnvelope(T.self, from: response)
    }

    public func sendAuthenticated<Body: Encodable, T: Decodable & Sendable>(
        path: String,
        method: String,
        queryItems: [URLQueryItem] = [],
        body: Body,
        allowRefreshRetry: Bool = true
    ) async throws -> T {
        let data = try encoder.encode(body)
        let response = try await executeAuthenticated(
            path: path,
            method: method,
            queryItems: queryItems,
            body: data,
            allowRefreshRetry: allowRefreshRetry
        )
        return try Self.decodeEnvelope(T.self, from: response)
    }

    private func sendAuthenticatedOptional<Body: Encodable, T: Decodable & Sendable>(
        path: String,
        method: String,
        body: Body
    ) async throws -> T? {
        let data = try encoder.encode(body)
        let response = try await executeAuthenticated(
            path: path,
            method: method,
            queryItems: [],
            body: data,
            allowRefreshRetry: true
        )
        return try Self.decodeOptionalEnvelope(T.self, from: response)
    }

    private func sendPublic<Body: Encodable, T: Decodable & Sendable>(
        path: String,
        method: String,
        body: Body
    ) async throws -> T {
        let data = try encoder.encode(body)
        let request = makeRequest(path: path, method: method, body: data)
        let response = try await transport.send(request)
        return try Self.decodeEnvelope(T.self, from: response)
    }

    private func sendPublicOptional<Body: Encodable, T: Decodable & Sendable>(
        path: String,
        method: String,
        body: Body
    ) async throws -> T? {
        let data = try encoder.encode(body)
        let request = makeRequest(path: path, method: method, body: data)
        let response = try await transport.send(request)
        return try Self.decodeOptionalEnvelope(T.self, from: response)
    }

    private func executeAuthenticated(
        path: String,
        method: String,
        queryItems: [URLQueryItem],
        body: Data?,
        allowRefreshRetry: Bool
    ) async throws -> HTTPResponseData {
        guard let initialTokens = tokenStore.load() else {
            throw APIError.sessionExpired
        }

        let request = makeRequest(
            path: path,
            method: method,
            queryItems: queryItems,
            body: body,
            bearerToken: initialTokens.accessToken
        )
        let response = try await transport.send(request)
        guard response.statusCode == 401, allowRefreshRetry else {
            return response
        }

        let refreshedTokens = try await refreshCoordinator.refreshIfNeeded(
            failedAccessToken: initialTokens.accessToken
        )
        let retryRequest = makeRequest(
            path: path,
            method: method,
            queryItems: queryItems,
            body: body,
            bearerToken: refreshedTokens.accessToken
        )
        return try await transport.send(retryRequest)
    }

    private static func buildBaseRequest(
        baseURL: URL,
        path: String,
        method: String,
        queryItems: [URLQueryItem] = [],
        body: Data? = nil
    ) -> URLRequest {
        let trimmedPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        var url = baseURL.appendingPathComponent(trimmedPath)
        if !queryItems.isEmpty, var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            components.queryItems = queryItems
            if let composed = components.url {
                url = composed
            }
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(nil, forHTTPHeaderField: "Origin")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private static func decodeEnvelope<T: Decodable & Sendable>(
        _ type: T.Type,
        from response: HTTPResponseData
    ) throws -> T {
        guard (200...299).contains(response.statusCode) else {
            let message = extractMessage(from: response.body)
            throw ErrorMapper.fromHTTPStatus(response.statusCode, serverMessage: message)
        }
        do {
            let envelope = try JSONDecoder().decode(APIEnvelope<T>.self, from: response.body)
            guard let data = envelope.data else {
                throw APIError.decoding
            }
            return data
        } catch let apiError as APIError {
            throw apiError
        } catch {
            throw APIError.decoding
        }
    }

    private static func decodeOptionalEnvelope<T: Decodable & Sendable>(
        _ type: T.Type,
        from response: HTTPResponseData
    ) throws -> T? {
        guard (200...299).contains(response.statusCode) else {
            let message = extractMessage(from: response.body)
            throw ErrorMapper.fromHTTPStatus(response.statusCode, serverMessage: message)
        }
        if response.body.isEmpty {
            return nil
        }
        if let envelope = try? JSONDecoder().decode(APIEnvelope<T>.self, from: response.body) {
            return envelope.data
        }
        return nil
    }

    private static func extractMessage(from data: Data) -> String? {
        guard !data.isEmpty,
              let envelope = try? JSONDecoder().decode(APIEnvelope<EmptyData>.self, from: data)
        else {
            return nil
        }
        return envelope.message
    }
}
