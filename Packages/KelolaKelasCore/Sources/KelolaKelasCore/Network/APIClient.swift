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

    // MARK: - Parent: Students

    public func listStudents(page: Int = 1, pageSize: Int = 50) async throws -> PaginatedResponse<StudentDTO> {
        try await sendAuthenticated(
            path: "/api/v1/students",
            method: "GET",
            queryItems: [
                URLQueryItem(name: "page", value: String(page)),
                URLQueryItem(name: "page_size", value: String(pageSize)),
            ]
        )
    }

    public func createStudent(_ payload: StudentUpsertRequest) async throws -> StudentDTO {
        try await sendAuthenticated(path: "/api/v1/students", method: "POST", body: payload)
    }

    public func updateStudent(id: String, payload: StudentUpsertRequest) async throws -> StudentDTO {
        try await sendAuthenticated(path: "/api/v1/students/\(id)", method: "PATCH", body: payload)
    }

    public func deleteStudent(id: String) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptionalNoBody(path: "/api/v1/students/\(id)", method: "DELETE")
    }

    // MARK: - Progress (Parent & Teacher)

    public func listSessions(
        from: String? = nil,
        to: String? = nil,
        studentId: String? = nil,
        mine: Bool = false,
        page: Int = 1,
        pageSize: Int = 50
    ) async throws -> PaginatedResponse<SessionDTO> {
        var items = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "page_size", value: String(pageSize)),
        ]
        if let from, !from.isEmpty { items.append(URLQueryItem(name: "from", value: from)) }
        if let to, !to.isEmpty { items.append(URLQueryItem(name: "to", value: to)) }
        if let studentId, !studentId.isEmpty { items.append(URLQueryItem(name: "student_id", value: studentId)) }
        if mine { items.append(URLQueryItem(name: "mine", value: "true")) }
        return try await sendAuthenticated(path: "/api/v1/sessions", method: "GET", queryItems: items)
    }

    public func listAttendance(
        studentId: String? = nil,
        enrollmentId: String? = nil,
        page: Int = 1,
        pageSize: Int = 100
    ) async throws -> PaginatedResponse<AttendanceDTO> {
        var items = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "page_size", value: String(pageSize)),
        ]
        if let studentId, !studentId.isEmpty { items.append(URLQueryItem(name: "student_id", value: studentId)) }
        if let enrollmentId, !enrollmentId.isEmpty { items.append(URLQueryItem(name: "enrollment_id", value: enrollmentId)) }
        return try await sendAuthenticated(path: "/api/v1/attendance", method: "GET", queryItems: items)
    }

    public func listReports(
        studentId: String? = nil,
        enrollmentId: String? = nil,
        page: Int = 1,
        pageSize: Int = 50
    ) async throws -> PaginatedResponse<ReportDTO> {
        var items = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "page_size", value: String(pageSize)),
        ]
        if let studentId, !studentId.isEmpty { items.append(URLQueryItem(name: "student_id", value: studentId)) }
        if let enrollmentId, !enrollmentId.isEmpty { items.append(URLQueryItem(name: "enrollment_id", value: enrollmentId)) }
        return try await sendAuthenticated(path: "/api/v1/reports", method: "GET", queryItems: items)
    }

    public func getReport(id: String) async throws -> ReportDTO {
        try await sendAuthenticated(path: "/api/v1/reports/\(id)", method: "GET")
    }

    // MARK: - Enrollments & Billing

    public func listEnrollments(studentId: String? = nil, page: Int = 1, pageSize: Int = 50) async throws -> PaginatedResponse<EnrollmentDTO> {
        var items = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "page_size", value: String(pageSize)),
        ]
        if let studentId, !studentId.isEmpty { items.append(URLQueryItem(name: "student_id", value: studentId)) }
        return try await sendAuthenticated(path: "/api/v1/enrollments", method: "GET", queryItems: items)
    }

    public func cancelEnrollment(id: String) async throws -> EnrollmentDTO {
        try await sendAuthenticated(path: "/api/v1/enrollments/\(id)/cancel", method: "POST", body: [String: String]())
    }

    public func listTransactions(
        enrollmentId: String? = nil,
        studentId: String? = nil,
        page: Int = 1,
        pageSize: Int = 100
    ) async throws -> PaginatedResponse<BillingTransactionDTO> {
        var items = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "page_size", value: String(pageSize)),
        ]
        if let enrollmentId, !enrollmentId.isEmpty { items.append(URLQueryItem(name: "enrollment_id", value: enrollmentId)) }
        if let studentId, !studentId.isEmpty { items.append(URLQueryItem(name: "student_id", value: studentId)) }
        return try await sendAuthenticated(path: "/api/v1/billing/transactions", method: "GET", queryItems: items)
    }

    public func getTransaction(id: String) async throws -> BillingTransactionDTO {
        try await sendAuthenticated(path: "/api/v1/billing/transactions/\(id)", method: "GET")
    }

    // MARK: - Chat

    public func listConversations(page: Int = 1, pageSize: Int = 50) async throws -> [ConversationDTO] {
        try await sendAuthenticated(
            path: "/api/v1/chat/conversations",
            method: "GET",
            queryItems: [
                URLQueryItem(name: "page", value: String(page)),
                URLQueryItem(name: "page_size", value: String(pageSize)),
            ]
        )
    }

    public func getConversation(id: String) async throws -> ConversationDTO {
        try await sendAuthenticated(path: "/api/v1/chat/conversations/\(id)", method: "GET")
    }

    public func listMessages(conversationId: String, limit: Int = 50, before: String? = nil) async throws -> [ChatMessageDTO] {
        var items = [URLQueryItem(name: "limit", value: String(limit))]
        if let before, !before.isEmpty { items.append(URLQueryItem(name: "before", value: before)) }
        return try await sendAuthenticated(path: "/api/v1/chat/conversations/\(conversationId)/messages", method: "GET", queryItems: items)
    }

    public func sendMessage(conversationId: String, body: String, clientMessageId: String) async throws -> ChatMessageDTO {
        try await sendAuthenticated(
            path: "/api/v1/chat/conversations/\(conversationId)/messages",
            method: "POST",
            body: SendMessageRequest(body: body, clientMessageId: clientMessageId)
        )
    }

    public func markConversationRead(conversationId: String) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptional(
            path: "/api/v1/chat/conversations/\(conversationId)/read",
            method: "POST",
            body: [String: String]()
        )
    }

    public func mintChatWsTicket() async throws -> WsTicketResponse {
        try await sendAuthenticated(path: "/api/v1/chat/ws-tickets", method: "POST", body: [String: String]())
    }

    // MARK: - Teacher & Tenant Ops

    public func listSessionAttendees(sessionId: String) async throws -> [SessionAttendeeDTO] {
        try await sendAuthenticated(path: "/api/v1/sessions/\(sessionId)/attendees", method: "GET")
    }

    public func submitBulkAttendance(_ request: BulkAttendanceRequest) async throws -> BulkAttendanceResponse {
        try await sendAuthenticated(path: "/api/v1/attendance/bulk", method: "POST", body: request)
    }

    public func rescheduleSession(sessionId: String, request: RescheduleSessionRequest) async throws -> SessionDTO {
        try await sendAuthenticated(path: "/api/v1/sessions/\(sessionId)/reschedule", method: "POST", body: request)
    }

    public func assignSubstituteTutor(sessionId: String, tutorId: String) async throws -> SessionDTO {
        try await sendAuthenticated(
            path: "/api/v1/sessions/\(sessionId)/substitute-tutor",
            method: "PATCH",
            body: SubstituteTutorRequest(tutorId: tutorId)
        )
    }

    public func listTutors() async throws -> PaginatedResponse<TutorOptionDTO> {
        try await sendAuthenticated(
            path: "/api/v1/tutors",
            method: "GET",
            queryItems: [
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "page_size", value: "100"),
            ]
        )
    }

    public func createReport(_ request: CreateReportRequest) async throws -> ReportDTO {
        try await sendAuthenticated(path: "/api/v1/reports", method: "POST", body: request)
    }

    public func updateReport(id: String, request: UpdateReportRequest) async throws -> ReportDTO {
        try await sendAuthenticated(path: "/api/v1/reports/\(id)", method: "PATCH", body: request)
    }

    public func deleteReport(id: String) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptionalNoBody(path: "/api/v1/reports/\(id)", method: "DELETE")
    }

    public func listScheduleRequests(status: String? = nil) async throws -> [ScheduleRequestDTO] {
        var items: [URLQueryItem] = []
        if let status, !status.isEmpty {
            items.append(URLQueryItem(name: "status", value: status))
        }
        return try await sendAuthenticated(path: "/api/v1/schedule-requests", method: "GET", queryItems: items)
    }

    public func getScheduleRequest(id: String) async throws -> ScheduleRequestDTO {
        try await sendAuthenticated(path: "/api/v1/schedule-requests/\(id)", method: "GET")
    }

    public func approveScheduleRequest(id: String, payload: ApproveScheduleRequestPayload) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptional(
            path: "/api/v1/schedule-requests/\(id)/approve",
            method: "POST",
            body: payload
        )
    }

    public func rejectScheduleRequest(id: String, payload: RejectScheduleRequestPayload) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptional(
            path: "/api/v1/schedule-requests/\(id)/reject",
            method: "POST",
            body: payload
        )
    }

    public func sendScheduleRequestPaymentLink(id: String) async throws -> ChatMessageDTO {
        try await sendAuthenticated(
            path: "/api/v1/schedule-requests/\(id)/send-payment-link",
            method: "POST",
            body: [String: String]()
        )
    }

    func sendAuthenticatedOptionalNoBody<T: Decodable & Sendable>(
        path: String,
        method: String
    ) async throws -> T? {
        let response = try await executeAuthenticated(
            path: path,
            method: method,
            queryItems: [],
            body: nil,
            allowRefreshRetry: true
        )
        return try Self.decodeOptionalEnvelope(T.self, from: response)
    }

    func sendAuthenticatedOptional<Body: Encodable, T: Decodable & Sendable>(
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
