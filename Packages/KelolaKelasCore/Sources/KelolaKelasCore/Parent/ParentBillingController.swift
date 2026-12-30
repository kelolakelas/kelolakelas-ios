import Foundation

public struct EnrollmentBillingItem: Sendable, Equatable, Identifiable {
    public let enrollment: EnrollmentDTO
    public let latestTransaction: BillingTransactionDTO?
    public let isRenewal: Bool
    public let isInstructionActive: Bool

    public var id: String { enrollment.id }
    public var label: String { isRenewal ? "Tagihan perpanjangan" : "Tagihan pendaftaran" }

    public var hasNativeVA: Bool {
        isInstructionActive && !(latestTransaction?.vaNumber?.isEmpty ?? true)
    }

    public var hasNativeQRIS: Bool {
        isInstructionActive && !(latestTransaction?.qrString?.isEmpty ?? true)
    }

    public var hasHostedCardCheckout: Bool {
        isInstructionActive &&
            latestTransaction?.paymentMethod?.uppercased() == "VC" &&
            !(latestTransaction?.checkoutSessionUrl?.isEmpty ?? true)
    }
}

@MainActor
public final class ParentBillingController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var items: [EnrollmentBillingItem] = []
    @Published public var lastVerifiedStatus: String?
    @Published public var errorMessage: String?

    private let api: APIClient
    private let nowProvider: () -> Date

    public init(api: APIClient, nowProvider: @escaping () -> Date = { Date() }) {
        self.api = api
        self.nowProvider = nowProvider
    }

    public func loadBilling(studentId: String? = nil) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let enrollments = try await api.listEnrollments(studentId: studentId, page: 1, pageSize: 50).items
            let transactions = try await api.listTransactions(studentId: studentId, page: 1, pageSize: 100).items
            items = Self.combine(enrollments: enrollments, transactions: transactions, now: nowProvider())
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    /// Never assume payment succeeded from a browser return URL; always re-fetch backend status.
    public func refreshTransactionStatus(id: String) async -> BillingTransactionDTO? {
        do {
            let tx = try await api.getTransaction(id: id)
            switch tx.status.lowercased() {
            case "paid": lastVerifiedStatus = "Pembayaran berhasil dikonfirmasi."
            case "pending": lastVerifiedStatus = "Menunggu konfirmasi pembayaran."
            case "expired": lastVerifiedStatus = "Tagihan telah kedaluwarsa."
            case "failed": lastVerifiedStatus = "Pembayaran gagal."
            case "cancelled": lastVerifiedStatus = "Tagihan dibatalkan."
            default: lastVerifiedStatus = "Status terbaru: \(tx.status)"
            }
            return tx
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return nil
        }
    }

    public func cancelPendingEnrollment(id: String) async -> Bool {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            _ = try await api.cancelEnrollment(id: id)
            await loadBilling()
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func clear() {
        items = []
        lastVerifiedStatus = nil
        errorMessage = nil
    }

    public nonisolated static func isInstructionActive(_ tx: BillingTransactionDTO?, now: Date) -> Bool {
        guard let tx, tx.status.lowercased() == "pending" else { return false }
        guard let rawExpiry = tx.invoiceExpiresAt else { return true }
        guard let expiresAt = KelolaKelasFormatters.parseRFC3339(rawExpiry) else { return false }
        return expiresAt > now
    }

    public nonisolated static func combine(
        enrollments: [EnrollmentDTO],
        transactions: [BillingTransactionDTO],
        now: Date
    ) -> [EnrollmentBillingItem] {
        let grouped = Dictionary(grouping: transactions, by: \.enrollmentId)
        return enrollments.map { enrollment in
            let txs = grouped[enrollment.id] ?? []
            // KEL-151 parity: always select the latest transaction by updated_at (fallback created_at).
            let latest = txs.max { lhs, rhs in
                let lt = (lhs.updatedAt ?? lhs.createdAt).flatMap(KelolaKelasFormatters.parseRFC3339) ?? .distantPast
                let rt = (rhs.updatedAt ?? rhs.createdAt).flatMap(KelolaKelasFormatters.parseRFC3339) ?? .distantPast
                return lt < rt
            }
            let isRenewal = txs.count > 1 || enrollment.status == "active" || enrollment.status == "suspended"
            return EnrollmentBillingItem(
                enrollment: enrollment,
                latestTransaction: latest,
                isRenewal: isRenewal,
                isInstructionActive: isInstructionActive(latest, now: now)
            )
        }
    }
}
