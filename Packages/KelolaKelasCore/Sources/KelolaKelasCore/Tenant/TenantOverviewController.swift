import Foundation

@MainActor
public final class TenantOverviewController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var memberCount: Int?
    @Published public private(set) var roleCount: Int?
    @Published public private(set) var pendingInvitationCount: Int?
    @Published public private(set) var salesSummary: SalesSummaryDTO?
    @Published public var salesSummaryError: String?

    private let api: APIClient
    private let nowProvider: () -> Date

    public init(api: APIClient, nowProvider: @escaping () -> Date = { Date() }) {
        self.api = api
        self.nowProvider = nowProvider
    }

    public func load(gate: PermissionGate) async {
        isLoading = true
        salesSummaryError = nil
        defer { isLoading = false }

        if gate.canViewMembers, let page = try? await api.listMembers(page: 1, pageSize: 1) {
            memberCount = page.pagination.totalItems
        } else {
            memberCount = nil
        }
        if gate.canViewRoles, let roles = try? await api.listRoles() {
            roleCount = roles.count
        } else {
            roleCount = nil
        }
        if gate.canInviteMembers, let invs = try? await api.listInvitations() {
            pendingInvitationCount = invs.filter { $0.status.lowercased() == "active" }.count
        } else {
            pendingInvitationCount = nil
        }
        if gate.canViewBilling {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = "yyyy-MM-dd"
            let today = nowProvider()
            let start = Calendar(identifier: .gregorian).date(byAdding: .day, value: -29, to: today) ?? today
            do {
                salesSummary = try await api.getSalesSummary(from: formatter.string(from: start), to: formatter.string(from: today))
            } catch {
                salesSummaryError = ErrorMapper.userMessage(for: error)
            }
        } else {
            salesSummary = nil
        }
    }

    public func clear() {
        memberCount = nil
        roleCount = nil
        pendingInvitationCount = nil
        salesSummary = nil
        salesSummaryError = nil
    }
}
