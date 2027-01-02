import Foundation

@MainActor
public final class TenantVouchersController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var vouchers: [VoucherDTO] = []
    @Published public private(set) var page = 1
    @Published public private(set) var hasMore = false
    @Published public var feedbackMessage: String?
    @Published public var errorMessage: String?

    private let api: APIClient

    public init(api: APIClient) { self.api = api }

    public func load(gate: PermissionGate, page: Int = 1) async {
        guard gate.canViewVouchers else {
            errorMessage = "Anda tidak memiliki izin melihat voucher."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let result = try await api.listVouchers(page: page, pageSize: 20)
            if page <= 1 {
                vouchers = result.items
            } else {
                var seen = Set(vouchers.map(\.id))
                vouchers.append(contentsOf: result.items.filter { seen.insert($0.id).inserted })
            }
            self.page = result.pagination.page
            hasMore = result.pagination.page < result.pagination.totalPages
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func create(_ payload: CreateVoucherRequest, gate: PermissionGate) async -> Bool {
        guard gate.canCreateVouchers else { return false }
        do {
            _ = try await api.createVoucher(payload)
            feedbackMessage = "Voucher berhasil dibuat."
            await load(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func update(id: String, _ payload: UpdateVoucherRequest, gate: PermissionGate) async -> Bool {
        guard gate.canUpdateVouchers else { return false }
        do {
            _ = try await api.updateVoucher(id: id, payload: payload)
            feedbackMessage = "Voucher berhasil diperbarui."
            await load(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func delete(id: String, gate: PermissionGate) async -> Bool {
        guard gate.canDeleteVouchers else { return false }
        do {
            try await api.deleteVoucher(id: id)
            feedbackMessage = "Voucher berhasil dihapus."
            await load(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func clear() {
        vouchers = []
        feedbackMessage = nil
        errorMessage = nil
    }
}
