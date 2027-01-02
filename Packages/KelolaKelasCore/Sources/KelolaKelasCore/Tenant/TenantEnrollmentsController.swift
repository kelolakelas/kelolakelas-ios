import Foundation

public struct TenantEnrollmentRow: Sendable, Equatable, Identifiable {
    public var id: String { enrollment.id }
    public let enrollment: EnrollmentDTO
    public let latestTransaction: BillingTransactionDTO?
}

@MainActor
public final class TenantEnrollmentsController: ObservableObject {
    public static let statusFilters = ["all", "pending", "active", "suspended", "completed", "dropped"]

    @Published public private(set) var isLoading = false
    @Published public private(set) var statusFilter = "all"
    @Published public private(set) var rows: [TenantEnrollmentRow] = []
    @Published public private(set) var page = 1
    @Published public private(set) var hasMore = false
    @Published public var errorMessage: String?

    private let api: APIClient

    public init(api: APIClient) { self.api = api }

    public func load(gate: PermissionGate, statusFilter: String? = nil, page: Int = 1) async {
        guard gate.canViewEnrollments else {
            errorMessage = "Anda tidak memiliki izin melihat pendaftaran."
            return
        }
        let targetFilter = statusFilter ?? self.statusFilter
        self.statusFilter = targetFilter
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let result = try await api.listEnrollments(status: targetFilter == "all" ? nil : targetFilter, page: page, pageSize: 25)
            let txMap: [String: [BillingTransactionDTO]]
            if gate.canViewBilling, let txPage = try? await api.listTransactions(page: 1, pageSize: 100) {
                txMap = Dictionary(grouping: txPage.items, by: \.enrollmentId)
            } else {
                txMap = [:]
            }
            let mapped = result.items.map { e in
                let latest = txMap[e.id]?.max { ($0.updatedAt ?? $0.createdAt ?? "") < ($1.updatedAt ?? $1.createdAt ?? "") }
                return TenantEnrollmentRow(enrollment: e, latestTransaction: latest)
            }
            if page <= 1 {
                rows = mapped
            } else {
                var seen = Set(rows.map(\.id))
                rows.append(contentsOf: mapped.filter { seen.insert($0.id).inserted })
            }
            self.page = result.pagination.page
            hasMore = result.pagination.page < result.pagination.totalPages
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func clear() {
        rows = []
        errorMessage = nil
    }
}
