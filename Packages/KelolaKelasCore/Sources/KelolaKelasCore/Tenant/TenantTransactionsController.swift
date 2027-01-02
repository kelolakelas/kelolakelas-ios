import Foundation

@MainActor
public final class TenantTransactionsController: ObservableObject {
    public static let statusFilters = ["paid", "pending", "expired", "failed", "cancelled", "refunded", "all"]

    @Published public private(set) var isLoading = false
    @Published public private(set) var statusFilter = "paid"
    @Published public var searchQuery = ""
    @Published public private(set) var dateFrom = ""
    @Published public private(set) var dateTo = ""
    @Published public private(set) var transactions: [BillingTransactionDTO] = []
    @Published public private(set) var page = 1
    @Published public private(set) var hasMore = false
    @Published public var feedbackMessage: String?
    @Published public var errorMessage: String?

    public var dateBy: String { statusFilter == "paid" ? "paid_at" : "created_at" }

    private let api: APIClient
    private let nowProvider: () -> Date

    public init(api: APIClient, nowProvider: @escaping () -> Date = { Date() }) {
        self.api = api
        self.nowProvider = nowProvider
    }

    public func load(gate: PermissionGate, statusFilter: String? = nil, search: String? = nil, page: Int = 1) async {
        guard gate.canViewBilling else {
            errorMessage = "Anda tidak memiliki izin melihat transaksi."
            return
        }
        let targetStatus = statusFilter ?? self.statusFilter
        let targetSearch = search ?? searchQuery
        self.statusFilter = targetStatus
        self.searchQuery = targetSearch
        if dateFrom.isEmpty || dateTo.isEmpty {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(secondsFromGMT: 0)
            f.dateFormat = "yyyy-MM-dd"
            let today = nowProvider()
            let start = Calendar(identifier: .gregorian).date(byAdding: .day, value: -29, to: today) ?? today
            dateFrom = f.string(from: start)
            dateTo = f.string(from: today)
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let result = try await api.listTransactions(
                status: targetStatus == "all" ? nil : targetStatus,
                search: targetSearch.isEmpty ? nil : targetSearch,
                dateBy: targetStatus == "paid" ? "paid_at" : "created_at",
                dateFrom: dateFrom,
                dateTo: dateTo,
                page: page,
                pageSize: 20
            )
            if page <= 1 {
                transactions = result.items
            } else {
                var seen = Set(transactions.map(\.id))
                transactions.append(contentsOf: result.items.filter { seen.insert($0.id).inserted })
            }
            self.page = result.pagination.page
            hasMore = result.pagination.page < result.pagination.totalPages
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func refund(transactionId: String, reason: String, transferReference: String, gate: PermissionGate) async -> Bool {
        guard gate.canRefundBilling else { return false }
        guard !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !transferReference.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "Alasan dan nomor referensi transfer wajib diisi."
            return false
        }
        do {
            _ = try await api.refundTransaction(id: transactionId, reason: reason, transferReference: transferReference)
            feedbackMessage = "Refund manual berhasil dicatat."
            await load(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func exportCSV(gate: PermissionGate) async -> String? {
        guard gate.canViewBilling else { return nil }
        do {
            let csv = try await api.exportTransactionsCSV(
                status: statusFilter == "all" ? nil : statusFilter,
                search: searchQuery.isEmpty ? nil : searchQuery,
                dateBy: dateBy,
                dateFrom: dateFrom.isEmpty ? nil : dateFrom,
                dateTo: dateTo.isEmpty ? nil : dateTo
            )
            feedbackMessage = "File CSV siap dibagikan."
            return csv
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return nil
        }
    }

    public func clear() {
        transactions = []
        feedbackMessage = nil
        errorMessage = nil
    }
}
