import Foundation

public final class APIClient: Sendable {
    public let configuration: AppConfiguration
    public let tokenStore: TokenStoreProtocol
    public let refreshCoordinator: TokenRefreshCoordinator
    private let transport: HTTPTransport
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
        let payload = LoginRequest(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password, deviceLabel: deviceLabel)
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
        try await sendAuthenticated(path: "/api/v1/auth/logout", method: "POST", body: LogoutRequest(allDevices: allDevices), allowRefreshRetry: false)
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
        try await sendAuthenticated(path: "/api/v1/auth/tenant", method: "POST", body: SwitchTenantRequest(tenantId: tenantId))
    }

    // MARK: - Device Push Tokens

    public func registerPushToken(_ payload: PushTokenUpsertRequest) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptional(path: "/api/v1/devices/push-token", method: "PUT", body: payload)
    }

    public func unregisterPushToken(token: String? = nil) async throws -> PushTokenDeleteResponse {
        try await sendAuthenticated(path: "/api/v1/devices/push-token", method: "DELETE", body: PushTokenDeleteRequest(token: token), allowRefreshRetry: false)
    }

    // MARK: - Public Catalog, Reviews & Tenant

    public func listCatalogClasses(
        page: Int = 1,
        pageSize: Int = 12,
        search: String? = nil,
        categoryId: String? = nil,
        tenantId: String? = nil,
        type: String? = nil,
        minPrice: Int64? = nil,
        maxPrice: Int64? = nil,
        sort: String? = nil
    ) async throws -> CatalogListDataDTO {
        var items = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "page_size", value: String(pageSize)),
        ]
        if let search, !search.isEmpty { items.append(URLQueryItem(name: "search", value: search)) }
        if let categoryId, !categoryId.isEmpty { items.append(URLQueryItem(name: "category_id", value: categoryId)) }
        if let tenantId, !tenantId.isEmpty { items.append(URLQueryItem(name: "tenant_id", value: tenantId)) }
        if let type, !type.isEmpty { items.append(URLQueryItem(name: "type", value: type)) }
        if let minPrice { items.append(URLQueryItem(name: "min_price", value: String(minPrice))) }
        if let maxPrice { items.append(URLQueryItem(name: "max_price", value: String(maxPrice))) }
        if let sort, !sort.isEmpty { items.append(URLQueryItem(name: "sort", value: sort)) }
        return try await sendPublicNoBody(path: "/api/v1/catalog/classes", method: "GET", queryItems: items)
    }

    public func getCatalogClass(id: String) async throws -> CatalogItemDTO {
        try await sendPublicNoBody(path: "/api/v1/catalog/classes/\(id)", method: "GET")
    }

    public func listClassReviews(classId: String, page: Int = 1, pageSize: Int = 10) async throws -> PaginatedResponse<ClassReviewDTO> {
        try await sendPublicNoBody(
            path: "/api/v1/catalog/classes/\(classId)/reviews",
            method: "GET",
            queryItems: [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))]
        )
    }

    public func getPublicTenant(id: String) async throws -> PublicTenantDTO {
        try await sendPublicNoBody(path: "/api/v1/tenants/\(id)/public", method: "GET")
    }

    // MARK: - Parent Checkout, Voucher Preview, Schedule Requests & Reviews

    public func previewVoucher(classId: String, voucherCode: String) async throws -> VoucherPreviewResponse {
        try await sendAuthenticated(
            path: "/api/v1/catalog/classes/\(classId)/voucher-preview",
            method: "POST",
            body: VoucherPreviewRequest(voucherCode: voucherCode)
        )
    }

    public func createGroupEnrollment(
        classId: String,
        payload: EnrollmentCheckoutRequest,
        idempotencyKey: String
    ) async throws -> EnrollmentCheckoutResponse {
        try await sendAuthenticated(
            path: "/api/v1/catalog/classes/\(classId)/enrollments",
            method: "POST",
            body: payload,
            extraHeaders: ["Idempotency-Key": idempotencyKey]
        )
    }

    public func createScheduleRequest(classId: String, payload: CreateScheduleRequestPayload) async throws -> ScheduleRequestDTO {
        try await sendAuthenticated(path: "/api/v1/catalog/classes/\(classId)/schedule-requests", method: "POST", body: payload)
    }

    public func cancelScheduleRequest(id: String) async throws -> ScheduleRequestDTO {
        try await sendAuthenticated(path: "/api/v1/schedule-requests/\(id)/cancel", method: "POST", body: [String: String]())
    }

    public func acceptScheduleRecommendation(id: String) async throws -> EnrollmentCheckoutResponse {
        try await sendAuthenticated(path: "/api/v1/schedule-requests/\(id)/recommendation/accept", method: "POST", body: [String: String]())
    }

    public func declineScheduleRecommendation(id: String) async throws -> ScheduleRequestDTO {
        try await sendAuthenticated(path: "/api/v1/schedule-requests/\(id)/recommendation/decline", method: "POST", body: [String: String]())
    }

    public func getEnrollment(id: String) async throws -> EnrollmentDTO {
        try await sendAuthenticated(path: "/api/v1/enrollments/\(id)", method: "GET")
    }

    public func submitEnrollmentReview(enrollmentId: String, rating: Int, comment: String) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptional(
            path: "/api/v1/enrollments/\(enrollmentId)/review",
            method: "PUT",
            body: SubmitReviewRequest(rating: rating, comment: comment)
        )
    }

    // MARK: - Invitations

    public func verifyInvitation(token: String) async throws -> InvitationVerifyDTO {
        try await sendPublicNoBody(
            path: "/api/v1/invitations/verify",
            method: "GET",
            queryItems: [URLQueryItem(name: "token", value: token.trimmingCharacters(in: .whitespacesAndNewlines))]
        )
    }

    public func registerWithInvitation(_ payload: InvitationRegisterRequest) async throws -> AuthUserDTO {
        try await sendPublic(path: "/api/v1/invitations/register", method: "POST", body: payload)
    }

    public func acceptInvitation(token: String) async throws -> InvitationAcceptResponse {
        try await sendAuthenticated(
            path: "/api/v1/invitations/accept",
            method: "POST",
            body: InvitationAcceptRequest(token: token.trimmingCharacters(in: .whitespacesAndNewlines))
        )
    }

    public func listInvitations() async throws -> [TenantInvitationDTO] {
        try await sendAuthenticated(path: "/api/v1/invitations", method: "GET")
    }

    public func createInvitation(email: String, roleId: String) async throws -> TenantInvitationDTO {
        try await sendAuthenticated(path: "/api/v1/invitations", method: "POST", body: CreateInvitationRequest(email: email, roleId: roleId))
    }

    public func revokeInvitation(id: String) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptionalNoBody(path: "/api/v1/invitations/\(id)", method: "DELETE")
    }

    // MARK: - Parent: Students

    public func listStudents(page: Int = 1, pageSize: Int = 50) async throws -> PaginatedResponse<StudentDTO> {
        try await sendAuthenticated(
            path: "/api/v1/students",
            method: "GET",
            queryItems: [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))]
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
        var items = [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))]
        if let from, !from.isEmpty { items.append(URLQueryItem(name: "from", value: from)) }
        if let to, !to.isEmpty { items.append(URLQueryItem(name: "to", value: to)) }
        if let studentId, !studentId.isEmpty { items.append(URLQueryItem(name: "student_id", value: studentId)) }
        if mine { items.append(URLQueryItem(name: "mine", value: "true")) }
        return try await sendAuthenticated(path: "/api/v1/sessions", method: "GET", queryItems: items)
    }

    public func listAttendance(studentId: String? = nil, enrollmentId: String? = nil, page: Int = 1, pageSize: Int = 100) async throws -> PaginatedResponse<AttendanceDTO> {
        var items = [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))]
        if let studentId, !studentId.isEmpty { items.append(URLQueryItem(name: "student_id", value: studentId)) }
        if let enrollmentId, !enrollmentId.isEmpty { items.append(URLQueryItem(name: "enrollment_id", value: enrollmentId)) }
        return try await sendAuthenticated(path: "/api/v1/attendance", method: "GET", queryItems: items)
    }

    public func listReports(
        studentId: String? = nil,
        enrollmentId: String? = nil,
        search: String? = nil,
        dateFrom: String? = nil,
        dateTo: String? = nil,
        page: Int = 1,
        pageSize: Int = 50
    ) async throws -> PaginatedResponse<ReportDTO> {
        var items = [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))]
        if let studentId, !studentId.isEmpty { items.append(URLQueryItem(name: "student_id", value: studentId)) }
        if let enrollmentId, !enrollmentId.isEmpty { items.append(URLQueryItem(name: "enrollment_id", value: enrollmentId)) }
        if let search, !search.isEmpty { items.append(URLQueryItem(name: "search", value: search)) }
        if let dateFrom, !dateFrom.isEmpty { items.append(URLQueryItem(name: "date_from", value: dateFrom)) }
        if let dateTo, !dateTo.isEmpty { items.append(URLQueryItem(name: "date_to", value: dateTo)) }
        return try await sendAuthenticated(path: "/api/v1/reports", method: "GET", queryItems: items)
    }

    public func getReport(id: String) async throws -> ReportDTO {
        try await sendAuthenticated(path: "/api/v1/reports/\(id)", method: "GET")
    }

    // MARK: - Enrollments & Billing

    public func listEnrollments(studentId: String? = nil, status: String? = nil, page: Int = 1, pageSize: Int = 50) async throws -> PaginatedResponse<EnrollmentDTO> {
        var items = [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))]
        if let studentId, !studentId.isEmpty { items.append(URLQueryItem(name: "student_id", value: studentId)) }
        if let status, !status.isEmpty { items.append(URLQueryItem(name: "status", value: status)) }
        return try await sendAuthenticated(path: "/api/v1/enrollments", method: "GET", queryItems: items)
    }

    public func cancelEnrollment(id: String) async throws -> EnrollmentDTO {
        try await sendAuthenticated(path: "/api/v1/enrollments/\(id)/cancel", method: "POST", body: [String: String]())
    }

    public func listTransactions(
        enrollmentId: String? = nil,
        studentId: String? = nil,
        status: String? = nil,
        search: String? = nil,
        dateBy: String? = nil,
        dateFrom: String? = nil,
        dateTo: String? = nil,
        page: Int = 1,
        pageSize: Int = 100
    ) async throws -> PaginatedResponse<BillingTransactionDTO> {
        var items = [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))]
        if let enrollmentId, !enrollmentId.isEmpty { items.append(URLQueryItem(name: "enrollment_id", value: enrollmentId)) }
        if let studentId, !studentId.isEmpty { items.append(URLQueryItem(name: "student_id", value: studentId)) }
        if let status, !status.isEmpty { items.append(URLQueryItem(name: "status", value: status)) }
        if let search, !search.isEmpty { items.append(URLQueryItem(name: "search", value: search)) }
        if let dateBy, !dateBy.isEmpty { items.append(URLQueryItem(name: "date_by", value: dateBy)) }
        if let dateFrom, !dateFrom.isEmpty { items.append(URLQueryItem(name: "date_from", value: dateFrom)) }
        if let dateTo, !dateTo.isEmpty { items.append(URLQueryItem(name: "date_to", value: dateTo)) }
        return try await sendAuthenticated(path: "/api/v1/billing/transactions", method: "GET", queryItems: items)
    }

    public func getTransaction(id: String) async throws -> BillingTransactionDTO {
        try await sendAuthenticated(path: "/api/v1/billing/transactions/\(id)", method: "GET")
    }

    public func getSalesSummary(from: String? = nil, to: String? = nil) async throws -> SalesSummaryDTO {
        var items: [URLQueryItem] = []
        if let from, !from.isEmpty { items.append(URLQueryItem(name: "from", value: from)) }
        if let to, !to.isEmpty { items.append(URLQueryItem(name: "to", value: to)) }
        return try await sendAuthenticated(path: "/api/v1/billing/transactions/summary", method: "GET", queryItems: items)
    }

    public func refundTransaction(id: String, reason: String, transferReference: String) async throws -> TransactionRefundDTO {
        try await sendAuthenticated(
            path: "/api/v1/billing/transactions/\(id)/refund",
            method: "POST",
            body: RefundTransactionRequest(reason: reason, transferReference: transferReference)
        )
    }

    public func exportTransactionsCSV(
        status: String? = "paid",
        search: String? = nil,
        dateBy: String? = "paid_at",
        dateFrom: String? = nil,
        dateTo: String? = nil
    ) async throws -> String {
        var items: [URLQueryItem] = []
        if let status, !status.isEmpty { items.append(URLQueryItem(name: "status", value: status)) }
        if let search, !search.isEmpty { items.append(URLQueryItem(name: "search", value: search)) }
        if let dateBy, !dateBy.isEmpty { items.append(URLQueryItem(name: "date_by", value: dateBy)) }
        if let dateFrom, !dateFrom.isEmpty { items.append(URLQueryItem(name: "date_from", value: dateFrom)) }
        if let dateTo, !dateTo.isEmpty { items.append(URLQueryItem(name: "date_to", value: dateTo)) }
        let response = try await executeAuthenticated(
            path: "/api/v1/billing/transactions/export",
            method: "GET",
            queryItems: items,
            body: nil,
            extraHeaders: ["Accept": "text/csv, application/json"],
            allowRefreshRetry: true
        )
        guard (200...299).contains(response.statusCode) else {
            throw ErrorMapper.fromHTTPStatus(response.statusCode, serverMessage: Self.extractMessage(from: response.body), code: Self.extractCode(from: response.body))
        }
        return String(data: response.body, encoding: .utf8) ?? ""
    }

    // MARK: - Chat

    public func listConversations(page: Int = 1, pageSize: Int = 50) async throws -> [ConversationDTO] {
        try await sendAuthenticated(
            path: "/api/v1/chat/conversations",
            method: "GET",
            queryItems: [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))]
        )
    }

    public func getConversation(id: String) async throws -> ConversationDTO {
        try await sendAuthenticated(path: "/api/v1/chat/conversations/\(id)", method: "GET")
    }

    public func createConversation(kind: String, subjectId: String? = nil) async throws -> ConversationDTO {
        try await sendAuthenticated(
            path: "/api/v1/chat/conversations",
            method: "POST",
            body: CreateConversationRequest(kind: kind, subjectId: subjectId)
        )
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
        let _: EmptyData? = try await sendAuthenticatedOptional(path: "/api/v1/chat/conversations/\(conversationId)/read", method: "POST", body: [String: String]())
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
        try await sendAuthenticated(path: "/api/v1/sessions/\(sessionId)/substitute-tutor", method: "PATCH", body: SubstituteTutorRequest(tutorId: tutorId))
    }

    public func listTutors() async throws -> PaginatedResponse<TutorOptionDTO> {
        try await sendAuthenticated(path: "/api/v1/tutors", method: "GET", queryItems: [URLQueryItem(name: "page", value: "1"), URLQueryItem(name: "page_size", value: "100")])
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
        if let status, !status.isEmpty { items.append(URLQueryItem(name: "status", value: status)) }
        return try await sendAuthenticated(path: "/api/v1/schedule-requests", method: "GET", queryItems: items)
    }

    public func getScheduleRequest(id: String) async throws -> ScheduleRequestDTO {
        try await sendAuthenticated(path: "/api/v1/schedule-requests/\(id)", method: "GET")
    }

    public func approveScheduleRequest(id: String, payload: ApproveScheduleRequestPayload) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptional(path: "/api/v1/schedule-requests/\(id)/approve", method: "POST", body: payload)
    }

    public func rejectScheduleRequest(id: String, payload: RejectScheduleRequestPayload) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptional(path: "/api/v1/schedule-requests/\(id)/reject", method: "POST", body: payload)
    }

    public func sendScheduleRequestPaymentLink(id: String) async throws -> ChatMessageDTO {
        try await sendAuthenticated(path: "/api/v1/schedule-requests/\(id)/send-payment-link", method: "POST", body: [String: String]())
    }

    // MARK: - Tenant Categories, Classes & Schedules

    public func listCategories(page: Int = 1, pageSize: Int = 100) async throws -> PaginatedResponse<CategoryDTO> {
        try await sendAuthenticated(path: "/api/v1/categories", method: "GET", queryItems: [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))])
    }

    public func createCategory(_ payload: CreateCategoryRequest) async throws -> CategoryDTO {
        try await sendAuthenticated(path: "/api/v1/categories", method: "POST", body: payload)
    }

    public func updateCategory(id: String, payload: UpdateCategoryRequest) async throws -> CategoryDTO {
        try await sendAuthenticated(path: "/api/v1/categories/\(id)", method: "PATCH", body: payload)
    }

    public func deleteCategory(id: String) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptionalNoBody(path: "/api/v1/categories/\(id)", method: "DELETE")
    }

    public func listClasses(page: Int = 1, pageSize: Int = 100) async throws -> PaginatedResponse<ClassEntityDTO> {
        try await sendAuthenticated(path: "/api/v1/classes", method: "GET", queryItems: [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))])
    }

    public func getClassDetail(id: String) async throws -> ClassEntityDTO {
        try await sendAuthenticated(path: "/api/v1/classes/\(id)", method: "GET")
    }

    public func createClassWithCategory(_ payload: CreateClassWithCategoryRequest, idempotencyKey: String) async throws -> ClassWithCategoryResponse {
        try await sendAuthenticated(
            path: "/api/v1/classes/with-category",
            method: "POST",
            body: payload,
            extraHeaders: ["Idempotency-Key": idempotencyKey]
        )
    }

    public func updateClass(id: String, payload: UpdateClassRequest) async throws -> ClassEntityDTO {
        try await sendAuthenticated(path: "/api/v1/classes/\(id)", method: "PATCH", body: payload)
    }

    public func setClassPublished(id: String, isPublished: Bool) async throws -> ClassEntityDTO {
        try await sendAuthenticated(path: "/api/v1/classes/\(id)/published", method: "PATCH", body: PublishClassRequest(isPublished: isPublished))
    }

    public func deleteClass(id: String) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptionalNoBody(path: "/api/v1/classes/\(id)", method: "DELETE")
    }

    public func listClassSchedules(classId: String, page: Int = 1, pageSize: Int = 100) async throws -> PaginatedResponse<ClassScheduleDTO> {
        try await sendAuthenticated(path: "/api/v1/classes/\(classId)/schedules", method: "GET", queryItems: [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))])
    }

    public func createSchedules(_ payload: CreateSchedulesRequest) async throws -> CreateSchedulesResponse {
        try await sendAuthenticated(path: "/api/v1/schedules", method: "POST", body: payload)
    }

    public func updateSchedulePermanent(_ payload: PermanentScheduleUpdateRequest) async throws -> PermanentScheduleUpdateResponse {
        try await sendAuthenticated(path: "/api/v1/schedules/permanent", method: "PUT", body: payload)
    }

    public func updateScheduleTutorPermanent(_ payload: PermanentTutorUpdateRequest) async throws -> PermanentTutorUpdateResponse {
        try await sendAuthenticated(path: "/api/v1/schedules/tutor-permanent", method: "PATCH", body: payload)
    }

    public func deleteSchedule(id: String) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptionalNoBody(path: "/api/v1/schedules/\(id)", method: "DELETE")
    }

    // MARK: - Tenant Vouchers & Finance

    public func listVouchers(page: Int = 1, pageSize: Int = 20) async throws -> PaginatedResponse<VoucherDTO> {
        try await sendAuthenticated(path: "/api/v1/billing/vouchers", method: "GET", queryItems: [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))])
    }

    public func createVoucher(_ payload: CreateVoucherRequest) async throws -> VoucherDTO {
        try await sendAuthenticated(path: "/api/v1/billing/vouchers", method: "POST", body: payload)
    }

    public func updateVoucher(id: String, payload: UpdateVoucherRequest) async throws -> VoucherDTO {
        try await sendAuthenticated(path: "/api/v1/billing/vouchers/\(id)", method: "PATCH", body: payload)
    }

    public func deleteVoucher(id: String) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptionalNoBody(path: "/api/v1/billing/vouchers/\(id)", method: "DELETE")
    }

    public func getWallet() async throws -> WalletDTO {
        try await sendAuthenticated(path: "/api/v1/billing/wallet", method: "GET")
    }

    public func listLedger(page: Int = 1, pageSize: Int = 20) async throws -> PaginatedResponse<LedgerEntryDTO> {
        try await sendAuthenticated(path: "/api/v1/billing/ledger", method: "GET", queryItems: [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))])
    }

    public func listBankAccounts() async throws -> [BankAccountDTO] {
        let wrapper: BankAccountListDataDTO = try await sendAuthenticated(path: "/api/v1/billing/bank-accounts", method: "GET")
        return wrapper.items
    }

    public func createBankAccount(_ payload: CreateBankAccountRequest) async throws -> BankAccountDTO {
        try await sendAuthenticated(path: "/api/v1/billing/bank-accounts", method: "POST", body: payload)
    }

    public func setPrimaryBankAccount(id: String) async throws -> BankAccountDTO {
        try await sendAuthenticated(path: "/api/v1/billing/bank-accounts/\(id)/set-primary", method: "POST", body: [String: String]())
    }

    public func deleteBankAccount(id: String) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptionalNoBody(path: "/api/v1/billing/bank-accounts/\(id)", method: "DELETE")
    }

    public func listWithdrawals(page: Int = 1, pageSize: Int = 20) async throws -> PaginatedResponse<WithdrawalDTO> {
        try await sendAuthenticated(path: "/api/v1/billing/withdrawals", method: "GET", queryItems: [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "page_size", value: String(pageSize))])
    }

    public func createWithdrawal(_ payload: CreateWithdrawalRequest) async throws -> WithdrawalDTO {
        try await sendAuthenticated(path: "/api/v1/billing/withdrawals", method: "POST", body: payload)
    }

    public func cancelWithdrawal(id: String) async throws -> WithdrawalDTO {
        try await sendAuthenticated(path: "/api/v1/billing/withdrawals/\(id)", method: "DELETE")
    }

    // MARK: - Tenant Members, Creator Requests, Roles & Settings

    public func listMembers(page: Int = 1, pageSize: Int = 50, search: String? = nil, status: String? = nil) async throws -> PaginatedResponse<MemberDTO> {
        var items = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "page_size", value: String(pageSize)),
            URLQueryItem(name: "sort", value: "joined_at"),
        ]
        if let search, !search.isEmpty { items.append(URLQueryItem(name: "search", value: search)) }
        if let status, !status.isEmpty { items.append(URLQueryItem(name: "status", value: status)) }
        return try await sendAuthenticated(path: "/api/v1/members", method: "GET", queryItems: items)
    }

    public func updateMemberRole(memberId: String, roleId: String) async throws -> MemberDTO {
        try await sendAuthenticated(path: "/api/v1/members/\(memberId)/role", method: "PUT", body: UpdateMemberRoleRequest(roleId: roleId))
    }

    public func removeMember(memberId: String) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptionalNoBody(path: "/api/v1/members/\(memberId)", method: "DELETE")
    }

    public func listCreatorRequests() async throws -> [CreatorRequestDTO] {
        try await sendAuthenticated(path: "/api/v1/creator-requests", method: "GET")
    }

    public func createCreatorRequest(_ payload: CreateCreatorRequestPayload) async throws -> CreatorRequestDTO {
        try await sendAuthenticated(path: "/api/v1/creator-requests", method: "POST", body: payload)
    }

    public func listPermissions() async throws -> [PermissionDTO] {
        try await sendAuthenticated(path: "/api/v1/permissions", method: "GET")
    }

    public func listRoles() async throws -> [RoleDTO] {
        try await sendAuthenticated(path: "/api/v1/roles", method: "GET")
    }

    public func createRole(_ payload: CreateRoleRequest) async throws -> RoleDTO {
        try await sendAuthenticated(path: "/api/v1/roles", method: "POST", body: payload)
    }

    public func updateRole(id: String, payload: UpdateRoleRequest) async throws -> RoleDTO {
        try await sendAuthenticated(path: "/api/v1/roles/\(id)", method: "PUT", body: payload)
    }

    public func deleteRole(id: String) async throws {
        let _: EmptyData? = try await sendAuthenticatedOptionalNoBody(path: "/api/v1/roles/\(id)", method: "DELETE")
    }

    public func getTenantSettings() async throws -> TenantSettingsDTO {
        try await sendAuthenticated(path: "/api/v1/tenant/settings", method: "GET")
    }

    public func updateTenantSettings(_ payload: UpdateTenantSettingsRequest) async throws -> TenantSettingsDTO {
        try await sendAuthenticated(path: "/api/v1/tenant/settings", method: "PATCH", body: payload)
    }

    public func getTenantLocation() async throws -> TenantLocationDTO {
        try await sendAuthenticated(path: "/api/v1/tenant/settings/location", method: "GET")
    }

    public func updateTenantLocation(_ payload: UpdateTenantLocationRequest) async throws -> TenantLocationDTO {
        try await sendAuthenticated(path: "/api/v1/tenant/settings/location", method: "PUT", body: payload)
    }

    // MARK: - Low-Level Helpers

    func sendAuthenticatedOptionalNoBody<T: Decodable & Sendable>(path: String, method: String) async throws -> T? {
        let response = try await executeAuthenticated(path: path, method: method, queryItems: [], body: nil, allowRefreshRetry: true)
        return try Self.decodeOptionalEnvelope(T.self, from: response)
    }

    func sendAuthenticatedOptional<Body: Encodable, T: Decodable & Sendable>(path: String, method: String, body: Body) async throws -> T? {
        let data = try encoder.encode(body)
        let response = try await executeAuthenticated(path: path, method: method, queryItems: [], body: data, allowRefreshRetry: true)
        return try Self.decodeOptionalEnvelope(T.self, from: response)
    }

    public func makeRequest(
        path: String,
        method: String,
        queryItems: [URLQueryItem] = [],
        body: Data? = nil,
        bearerToken: String? = nil,
        extraHeaders: [String: String] = [:]
    ) -> URLRequest {
        var request = Self.buildBaseRequest(baseURL: configuration.apiBaseURL, path: path, method: method, queryItems: queryItems, body: body)
        request.setValue(nil, forHTTPHeaderField: "Origin")
        for (key, value) in extraHeaders {
            request.setValue(value, forHTTPHeaderField: key)
        }
        if let bearerToken, !bearerToken.isEmpty {
            request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    public func sendAuthenticated<T: Decodable & Sendable>(
        path: String,
        method: String,
        queryItems: [URLQueryItem] = [],
        extraHeaders: [String: String] = [:],
        allowRefreshRetry: Bool = true
    ) async throws -> T {
        let response = try await executeAuthenticated(path: path, method: method, queryItems: queryItems, body: nil, extraHeaders: extraHeaders, allowRefreshRetry: allowRefreshRetry)
        return try Self.decodeEnvelope(T.self, from: response)
    }

    public func sendAuthenticated<Body: Encodable, T: Decodable & Sendable>(
        path: String,
        method: String,
        queryItems: [URLQueryItem] = [],
        body: Body,
        extraHeaders: [String: String] = [:],
        allowRefreshRetry: Bool = true
    ) async throws -> T {
        let data = try encoder.encode(body)
        let response = try await executeAuthenticated(path: path, method: method, queryItems: queryItems, body: data, extraHeaders: extraHeaders, allowRefreshRetry: allowRefreshRetry)
        return try Self.decodeEnvelope(T.self, from: response)
    }

    private func sendPublicNoBody<T: Decodable & Sendable>(path: String, method: String, queryItems: [URLQueryItem] = []) async throws -> T {
        let request = makeRequest(path: path, method: method, queryItems: queryItems)
        let response = try await transport.send(request)
        return try Self.decodeEnvelope(T.self, from: response)
    }

    private func sendPublic<Body: Encodable, T: Decodable & Sendable>(path: String, method: String, body: Body) async throws -> T {
        let data = try encoder.encode(body)
        let request = makeRequest(path: path, method: method, body: data)
        let response = try await transport.send(request)
        return try Self.decodeEnvelope(T.self, from: response)
    }

    private func sendPublicOptional<Body: Encodable, T: Decodable & Sendable>(path: String, method: String, body: Body) async throws -> T? {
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
        extraHeaders: [String: String] = [:],
        allowRefreshRetry: Bool
    ) async throws -> HTTPResponseData {
        guard let initialTokens = tokenStore.load() else {
            throw APIError.sessionExpired
        }
        let request = makeRequest(path: path, method: method, queryItems: queryItems, body: body, bearerToken: initialTokens.accessToken, extraHeaders: extraHeaders)
        let response = try await transport.send(request)
        guard response.statusCode == 401, allowRefreshRetry else {
            return response
        }
        let refreshedTokens = try await refreshCoordinator.refreshIfNeeded(failedAccessToken: initialTokens.accessToken)
        let retryRequest = makeRequest(path: path, method: method, queryItems: queryItems, body: body, bearerToken: refreshedTokens.accessToken, extraHeaders: extraHeaders)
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

    private static func decodeEnvelope<T: Decodable & Sendable>(_ type: T.Type, from response: HTTPResponseData) throws -> T {
        guard (200...299).contains(response.statusCode) else {
            throw ErrorMapper.fromHTTPStatus(response.statusCode, serverMessage: extractMessage(from: response.body), code: extractCode(from: response.body))
        }
        do {
            let envelope = try JSONDecoder().decode(APIEnvelope<T>.self, from: response.body)
            guard let data = envelope.data else { throw APIError.decoding }
            return data
        } catch let apiError as APIError {
            throw apiError
        } catch {
            throw APIError.decoding
        }
    }

    private static func decodeOptionalEnvelope<T: Decodable & Sendable>(_ type: T.Type, from response: HTTPResponseData) throws -> T? {
        guard (200...299).contains(response.statusCode) else {
            throw ErrorMapper.fromHTTPStatus(response.statusCode, serverMessage: extractMessage(from: response.body), code: extractCode(from: response.body))
        }
        if response.body.isEmpty || response.statusCode == 204 { return nil }
        if let envelope = try? JSONDecoder().decode(APIEnvelope<T>.self, from: response.body) {
            return envelope.data
        }
        return nil
    }

    private static func extractMessage(from data: Data) -> String? {
        guard !data.isEmpty, let envelope = try? JSONDecoder().decode(APIEnvelope<EmptyData>.self, from: data) else { return nil }
        return envelope.message
    }

    private static func extractCode(from data: Data) -> String? {
        guard !data.isEmpty, let envelope = try? JSONDecoder().decode(APIEnvelope<EmptyData>.self, from: data) else { return nil }
        return envelope.code
    }
}
