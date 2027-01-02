import Foundation

@MainActor
public final class TenantScheduleRequestsController: ObservableObject {
    public static let statusFilters = ["pending", "approved", "rejected", "declined", "cancelled", "all"]

    @Published public private(set) var isLoading = false
    @Published public private(set) var statusFilter = "pending"
    @Published public private(set) var requests: [ScheduleRequestDTO] = []
    @Published public private(set) var pendingBadgeCount = 0
    @Published public private(set) var activeRequest: ScheduleRequestDTO?
    @Published public private(set) var selectedSlotIndexes: Set<Int> = []
    @Published public private(set) var sendingPaymentLinkIds: Set<String> = []
    @Published public var feedbackMessage: String?
    @Published public var errorMessage: String?

    private let api: APIClient

    public init(api: APIClient) {
        self.api = api
    }

    public var pendingCount: Int {
        statusFilter == "pending" ? requests.filter { $0.status.lowercased() == "pending" }.count : pendingBadgeCount
    }

    public var pendingBadgeText: String? { Self.formatBadgeCount(pendingCount) }
    public var isSingleChoiceMode: Bool { activeRequest?.privateSlotLimit == 1 }

    public var canSubmitApproval: Bool {
        guard let req = activeRequest, req.status.lowercased() == "pending" else { return false }
        guard !selectedSlotIndexes.isEmpty else { return false }
        if let limit = req.privateSlotLimit { return selectedSlotIndexes.count <= limit }
        return true
    }

    public nonisolated static func formatBadgeCount(_ count: Int) -> String? {
        if count <= 0 { return nil }
        if count > 99 { return "99+" }
        return String(count)
    }

    public func loadRequests(gate: PermissionGate, statusFilter: String? = nil) async {
        guard gate.canViewScheduleRequests else {
            requests = []
            return
        }
        let targetFilter = statusFilter ?? self.statusFilter
        self.statusFilter = targetFilter
        let queryStatus = targetFilter == "all" ? nil : targetFilter
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let list = try await api.listScheduleRequests(status: queryStatus)
            requests = list
            if targetFilter == "pending" {
                pendingBadgeCount = list.filter { $0.status.lowercased() == "pending" }.count
            }
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func openRequest(_ request: ScheduleRequestDTO) {
        activeRequest = request
        selectedSlotIndexes = []
        feedbackMessage = nil
        errorMessage = nil
    }

    public func closeActiveRequest() {
        activeRequest = nil
        selectedSlotIndexes = []
    }

    public func toggleSlotSelection(_ index: Int) {
        guard let req = activeRequest, req.slots.indices.contains(index) else { return }
        let limit = req.privateSlotLimit
        if limit == 1 {
            selectedSlotIndexes = [index]
        } else if selectedSlotIndexes.contains(index) {
            selectedSlotIndexes.remove(index)
        } else if limit == nil || selectedSlotIndexes.count < limit! {
            selectedSlotIndexes.insert(index)
        }
    }

    public func approveActiveRequest(gate: PermissionGate) async -> Bool {
        guard gate.canDecideScheduleRequests, let req = activeRequest else { return false }
        guard canSubmitApproval else {
            errorMessage = "Pilih slot jadwal yang valid sesuai batas kelas privat."
            return false
        }
        let payload = ApproveScheduleRequestPayload(
            selectedSlotIndexes: selectedSlotIndexes.sorted(),
            proposalSnapshot: req.slots,
            expectedPrivateSlotLimit: req.privateSlotLimit
        )
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await api.approveScheduleRequest(id: req.id, payload: payload)
            feedbackMessage = "Permintaan jadwal berhasil disetujui."
            await loadRequests(gate: gate)
            return true
        } catch let error as APIError {
            if case .conflict = error, let fresh = try? await api.getScheduleRequest(id: req.id) {
                activeRequest = fresh
                selectedSlotIndexes = []
                errorMessage = "Usulan atau batas slot berubah. Data terbaru telah dimuat ulang."
                return false
            }
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func rejectActiveRequest(reason: String?, recommendedSlots: [ScheduleSlotDTO]?, gate: PermissionGate) async -> Bool {
        guard gate.canDecideScheduleRequests, let req = activeRequest else { return false }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        let trimmedReason = reason?.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = RejectScheduleRequestPayload(
            reason: (trimmedReason?.isEmpty == false) ? trimmedReason : nil,
            recommendedSlots: (recommendedSlots?.isEmpty == false) ? recommendedSlots : nil
        )
        do {
            try await api.rejectScheduleRequest(id: req.id, payload: payload)
            feedbackMessage = "Permintaan jadwal telah ditolak."
            await loadRequests(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func sendPaymentLink(requestId: String, gate: PermissionGate) async -> Bool {
        guard gate.canSendPaymentLink, !sendingPaymentLinkIds.contains(requestId) else { return false }
        sendingPaymentLinkIds.insert(requestId)
        errorMessage = nil
        defer { sendingPaymentLinkIds.remove(requestId) }
        do {
            _ = try await api.sendScheduleRequestPaymentLink(id: requestId)
            feedbackMessage = "Tautan pembayaran berhasil dikirim ke chat."
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func clear() {
        requests = []
        activeRequest = nil
        selectedSlotIndexes = []
        sendingPaymentLinkIds = []
        feedbackMessage = nil
        errorMessage = nil
    }
}
