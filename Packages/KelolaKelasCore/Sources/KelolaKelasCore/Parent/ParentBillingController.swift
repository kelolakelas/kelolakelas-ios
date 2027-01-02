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

    public var canReview: Bool {
        let s = enrollment.status.lowercased()
        return s == "active" || s == "completed"
    }
}

@MainActor
public final class ParentBillingController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var items: [EnrollmentBillingItem] = []
    @Published public private(set) var scheduleRequests: [ScheduleRequestDTO] = []
    @Published public private(set) var activeStudentId: String?
    @Published public var lastVerifiedStatus: String?
    @Published public var feedbackMessage: String?
    @Published public var errorMessage: String?

    private let api: APIClient
    private let nowProvider: () -> Date

    public init(api: APIClient, nowProvider: @escaping () -> Date = { Date() }) {
        self.api = api
        self.nowProvider = nowProvider
    }

    public func loadBilling(studentId: String? = nil) async {
        let targetStudentId = studentId ?? activeStudentId
        activeStudentId = targetStudentId
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let enrollments = try await api.listEnrollments(studentId: targetStudentId, page: 1, pageSize: 50).items
            let transactions = try await api.listTransactions(studentId: targetStudentId, page: 1, pageSize: 100).items
            let requests = (try? await api.listScheduleRequests()) ?? []
            scheduleRequests = targetStudentId.map { sid in requests.filter { $0.studentId == sid } } ?? requests
            items = Self.combine(enrollments: enrollments, transactions: transactions, now: nowProvider())
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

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
            let now = nowProvider()
            items = items.map { item in
                guard item.latestTransaction?.id == tx.id else { return item }
                return EnrollmentBillingItem(
                    enrollment: item.enrollment,
                    latestTransaction: tx,
                    isRenewal: item.isRenewal,
                    isInstructionActive: Self.isInstructionActive(tx, now: now)
                )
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
            feedbackMessage = "Pendaftaran tertunda berhasil dibatalkan."
            await loadBilling(studentId: activeStudentId)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func submitReview(enrollmentId: String, rating: Int, comment: String) async -> Bool {
        guard (1...5).contains(rating) else {
            errorMessage = "Rating harus antara 1 hingga 5 bintang."
            return false
        }
        let trimmed = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.unicodeScalars.count <= 2000 else {
            errorMessage = "Ulasan maksimal 2000 karakter."
            return false
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await api.submitEnrollmentReview(enrollmentId: enrollmentId, rating: rating, comment: trimmed)
            feedbackMessage = "Ulasan kelas berhasil disimpan."
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func cancelScheduleRequest(id: String) async -> Bool {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            _ = try await api.cancelScheduleRequest(id: id)
            feedbackMessage = "Pengajuan jadwal privat berhasil dibatalkan."
            await loadBilling(studentId: activeStudentId)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func acceptRecommendation(id: String) async -> EnrollmentCheckoutResponse? {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let checkout = try await api.acceptScheduleRecommendation(id: id)
            feedbackMessage = "Rekomendasi jadwal diterima. Lanjutkan pembayaran."
            await loadBilling(studentId: activeStudentId)
            return checkout
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return nil
        }
    }

    public func declineRecommendation(id: String) async -> Bool {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            _ = try await api.declineScheduleRecommendation(id: id)
            feedbackMessage = "Rekomendasi jadwal ditolak."
            await loadBilling(studentId: activeStudentId)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func clear() {
        items = []
        scheduleRequests = []
        activeStudentId = nil
        lastVerifiedStatus = nil
        feedbackMessage = nil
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
