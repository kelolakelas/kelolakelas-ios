import Foundation

@MainActor
public final class PublicCatalogController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var catalogOpen = true
    @Published public private(set) var items: [CatalogItemDTO] = []
    @Published public private(set) var page = 1
    @Published public private(set) var totalPages = 0
    @Published public var search = ""
    @Published public var typeFilter: String?
    @Published public var sort = "newest"
    @Published public private(set) var activeDetail: CatalogItemDTO?
    @Published public private(set) var reviews: [ClassReviewDTO] = []
    @Published public private(set) var reviewsPage = 1
    @Published public private(set) var hasMoreReviews = false
    @Published public private(set) var publicTenant: PublicTenantDTO?
    @Published public private(set) var tenantClasses: [CatalogItemDTO] = []
    @Published public private(set) var voucherPreview: VoucherPreviewResponse?
    @Published public var voucherError: String?
    @Published public private(set) var lastCheckout: EnrollmentCheckoutResponse?
    @Published public private(set) var lastScheduleRequest: ScheduleRequestDTO?
    @Published public var feedbackMessage: String?
    @Published public var errorMessage: String?

    public var hasMore: Bool { page < totalPages }

    private let api: APIClient
    private let idempotencyKeyGenerator: () -> String
    private var pendingSignature: String?
    private var pendingKey: String?

    public init(api: APIClient, idempotencyKeyGenerator: @escaping () -> String = { UUID().uuidString }) {
        self.api = api
        self.idempotencyKeyGenerator = idempotencyKeyGenerator
    }

    public func loadCatalog(page: Int = 1, search: String? = nil, typeFilter: String?? = nil, sort: String? = nil) async {
        if let search { self.search = search }
        if let typeFilter { self.typeFilter = typeFilter }
        if let sort { self.sort = sort }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let data = try await api.listCatalogClasses(
                page: page,
                pageSize: 12,
                search: self.search.isEmpty ? nil : self.search,
                type: self.typeFilter,
                sort: self.sort
            )
            catalogOpen = data.catalogOpen
            if page <= 1 {
                items = data.items
            } else {
                var seen = Set(items.map(\.id))
                items.append(contentsOf: data.items.filter { seen.insert($0.id).inserted })
            }
            self.page = data.pagination.page
            totalPages = data.pagination.totalPages
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func openClassDetail(id: String) async {
        isLoading = true
        errorMessage = nil
        voucherPreview = nil
        voucherError = nil
        lastCheckout = nil
        lastScheduleRequest = nil
        feedbackMessage = nil
        defer { isLoading = false }
        do {
            let detail = try await api.getCatalogClass(id: id)
            let revPage = try await api.listClassReviews(classId: id, page: 1, pageSize: 10)
            activeDetail = detail
            reviews = revPage.items
            reviewsPage = revPage.pagination.page
            hasMoreReviews = revPage.pagination.page < revPage.pagination.totalPages
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func loadMoreReviews() async {
        guard let classId = activeDetail?.id, hasMoreReviews, !isLoading else { return }
        do {
            let next = try await api.listClassReviews(classId: classId, page: reviewsPage + 1, pageSize: 10)
            reviews.append(contentsOf: next.items)
            reviewsPage = next.pagination.page
            hasMoreReviews = next.pagination.page < next.pagination.totalPages
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func closeClassDetail() {
        pendingSignature = nil
        pendingKey = nil
        activeDetail = nil
        reviews = []
        voucherPreview = nil
        voucherError = nil
        lastCheckout = nil
        lastScheduleRequest = nil
    }

    public func openPublicTenant(id: String) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let tenant = try await api.getPublicTenant(id: id)
            let classes = try await api.listCatalogClasses(page: 1, pageSize: 20, tenantId: id)
            publicTenant = tenant
            tenantClasses = classes.items
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func closePublicTenant() {
        publicTenant = nil
        tenantClasses = []
    }

    public func previewVoucher(classId: String, code: String) async {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            voucherPreview = nil
            voucherError = nil
            return
        }
        voucherPreview = nil
        voucherError = nil
        do {
            voucherPreview = try await api.previewVoucher(classId: classId, voucherCode: trimmed)
        } catch {
            voucherError = ErrorMapper.userMessage(for: error)
        }
    }

    public func checkoutGroupClass(
        classId: String,
        studentId: String,
        scheduleId: String,
        billingCycle: String,
        paymentMethod: String,
        voucherCode: String?
    ) async -> EnrollmentCheckoutResponse? {
        let trimmedVoucher = voucherCode?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanVoucher = (trimmedVoucher?.isEmpty == false) ? trimmedVoucher : nil
        let signature = "\(classId)|\(studentId)|\(scheduleId)|\(billingCycle)|\(paymentMethod)|\(cleanVoucher ?? "")"
        let key: String
        if pendingSignature == signature, let existing = pendingKey {
            key = existing
        } else {
            key = idempotencyKeyGenerator()
            pendingSignature = signature
            pendingKey = key
        }
        isLoading = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isLoading = false }
        do {
            let response = try await api.createGroupEnrollment(
                classId: classId,
                payload: EnrollmentCheckoutRequest(
                    studentId: studentId,
                    billingCycle: billingCycle,
                    scheduleId: scheduleId,
                    paymentMethod: paymentMethod,
                    voucherCode: cleanVoucher
                ),
                idempotencyKey: key
            )
            pendingSignature = nil
            pendingKey = nil
            lastCheckout = response
            feedbackMessage = "Pendaftaran berhasil dibuat. Lanjutkan pembayaran."
            return response
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return nil
        }
    }

    public func submitPrivateScheduleRequest(
        classId: String,
        studentId: String,
        billingCycle: String,
        paymentMethod: String,
        slots: [ScheduleSlotDTO],
        note: String?
    ) async -> ScheduleRequestDTO? {
        guard !slots.isEmpty else {
            errorMessage = "Tambahkan minimal 1 usulan slot jadwal."
            return nil
        }
        isLoading = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isLoading = false }
        let cleanNote = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let created = try await api.createScheduleRequest(
                classId: classId,
                payload: CreateScheduleRequestPayload(
                    studentId: studentId,
                    billingCycle: billingCycle,
                    paymentMethod: paymentMethod,
                    slots: slots,
                    note: (cleanNote?.isEmpty == false) ? cleanNote : nil
                )
            )
            lastScheduleRequest = created
            feedbackMessage = "Pengajuan jadwal privat berhasil dikirim."
            return created
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return nil
        }
    }

    public func clear() {
        pendingSignature = nil
        pendingKey = nil
        items = []
        activeDetail = nil
        reviews = []
        publicTenant = nil
        tenantClasses = []
        voucherPreview = nil
        voucherError = nil
        lastCheckout = nil
        lastScheduleRequest = nil
        feedbackMessage = nil
        errorMessage = nil
    }
}
