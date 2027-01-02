import Foundation

@MainActor
public final class TenantFinanceController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var wallet: WalletDTO?
    @Published public private(set) var ledger: [LedgerEntryDTO] = []
    @Published public private(set) var bankAccounts: [BankAccountDTO] = []
    @Published public private(set) var withdrawals: [WithdrawalDTO] = []
    @Published public var feedbackMessage: String?
    @Published public var errorMessage: String?

    public var primaryBankAccount: BankAccountDTO? {
        bankAccounts.first(where: \.isPrimary)
    }

    private let api: APIClient
    private let idempotencyKeyGenerator: () -> String

    public init(api: APIClient, idempotencyKeyGenerator: @escaping () -> String = { UUID().uuidString }) {
        self.api = api
        self.idempotencyKeyGenerator = idempotencyKeyGenerator
    }

    public func load(gate: PermissionGate) async {
        guard gate.canViewBilling else {
            errorMessage = "Anda tidak memiliki izin melihat keuangan."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            wallet = try await api.getWallet()
            ledger = try await api.listLedger(page: 1, pageSize: 20).items
            if gate.canWithdrawBilling {
                bankAccounts = try await api.listBankAccounts()
                withdrawals = try await api.listWithdrawals(page: 1, pageSize: 20).items
            } else {
                bankAccounts = []
                withdrawals = []
            }
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func addBankAccount(bankCode: String, accountNumber: String, accountName: String, isPrimary: Bool, gate: PermissionGate) async -> Bool {
        guard gate.canWithdrawBilling else { return false }
        do {
            _ = try await api.createBankAccount(
                CreateBankAccountRequest(bankCode: bankCode, accountNumber: accountNumber, accountName: accountName, isPrimary: isPrimary)
            )
            feedbackMessage = "Rekening bank berhasil ditambahkan."
            await load(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func setPrimaryBankAccount(id: String, gate: PermissionGate) async -> Bool {
        guard gate.canWithdrawBilling else { return false }
        do {
            _ = try await api.setPrimaryBankAccount(id: id)
            feedbackMessage = "Rekening utama diperbarui."
            await load(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func deleteBankAccount(id: String, gate: PermissionGate) async -> Bool {
        guard gate.canWithdrawBilling else { return false }
        do {
            try await api.deleteBankAccount(id: id)
            feedbackMessage = "Rekening bank dihapus."
            await load(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func requestWithdrawal(amount: Int64, gate: PermissionGate) async -> Bool {
        guard gate.canWithdrawBilling else { return false }
        guard let primary = primaryBankAccount else {
            errorMessage = "Tambahkan dan pilih rekening utama terlebih dahulu."
            return false
        }
        guard amount >= 50_000 else {
            errorMessage = "Nominal penarikan minimal Rp 50.000."
            return false
        }
        guard amount <= (wallet?.availableBalance ?? 0) else {
            errorMessage = "Saldo tersedia tidak mencukupi."
            return false
        }
        do {
            _ = try await api.createWithdrawal(
                CreateWithdrawalRequest(amount: amount, idempotencyKey: idempotencyKeyGenerator(), bankAccountId: primary.id)
            )
            feedbackMessage = "Pengajuan penarikan dana berhasil dikirim."
            await load(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func cancelWithdrawal(id: String, gate: PermissionGate) async -> Bool {
        guard gate.canWithdrawBilling else { return false }
        do {
            _ = try await api.cancelWithdrawal(id: id)
            feedbackMessage = "Penarikan dana dibatalkan."
            await load(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func clear() {
        wallet = nil
        ledger = []
        bankAccounts = []
        withdrawals = []
        feedbackMessage = nil
        errorMessage = nil
    }
}
