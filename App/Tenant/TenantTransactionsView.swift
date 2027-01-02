import SwiftUI
import KelolaKelasCore

struct TenantTransactionsView: View {
    @ObservedObject var controller: TenantTransactionsController
    let gate: PermissionGate

    @State private var searchText = ""
    @State private var refundTarget: BillingTransactionDTO?
    @State private var csvShareContent: String?

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Cari Order ID...", text: $searchText)
                        .onSubmit { Task { await controller.load(gate: gate, search: searchText, page: 1) } }
                    Button { Task { await controller.load(gate: gate, search: searchText, page: 1) } } label: {
                        Image(systemName: "magnifyingglass")
                    }
                }
                Picker("Status", selection: Binding(
                    get: { controller.statusFilter },
                    set: { s in Task { await controller.load(gate: gate, statusFilter: s, search: searchText, page: 1) } }
                )) {
                    ForEach(TenantTransactionsController.statusFilters, id: \.self) { s in
                        Text(s.capitalized).tag(s)
                    }
                }
            }
            if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
            if let msg = controller.feedbackMessage { FeedbackBanner(message: msg, isError: false) }
            if controller.transactions.isEmpty && !controller.isLoading {
                EmptyStateCard(title: "Belum ada transaksi")
            } else {
                ForEach(controller.transactions) { tx in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(tx.merchantOrderId ?? String(tx.id.prefix(8))).font(.headline)
                            Spacer()
                            StatusBadge(tx.status, tone: statusTone(for: tx.status))
                        }
                        Text("Kotor \(KelolaKelasFormatters.formatRupiah(tx.grossAmount)) • Bersih \(KelolaKelasFormatters.formatRupiah(tx.netAmount))").font(.caption)
                        if gate.canRefundBilling && tx.status.lowercased() == "paid" {
                            Button("Catat Refund Manual") { refundTarget = tx }
                                .buttonStyle(.bordered)
                        }
                    }
                }
                PaginationFooter(hasMore: controller.hasMore, isLoading: controller.isLoading) {
                    Task { await controller.load(gate: gate, page: controller.page + 1) }
                }
            }
        }
        .navigationTitle("Transaksi & Refund")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Task { csvShareContent = await controller.exportCSV(gate: gate) }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        .task { await controller.load(gate: gate) }
        .sheet(isPresented: Binding(get: { refundTarget != nil }, set: { if !$0 { refundTarget = nil } })) {
            if let tx = refundTarget {
                RefundSheet(orderId: tx.merchantOrderId ?? String(tx.id.prefix(8))) { reason, ref in
                    Task { _ = await controller.refund(transactionId: tx.id, reason: reason, transferReference: ref, gate: gate) }
                }
            }
        }
        .sheet(isPresented: Binding(get: { csvShareContent != nil }, set: { if !$0 { csvShareContent = nil } })) {
            if let csv = csvShareContent {
                ShareSheet(items: [csv])
            }
        }
    }
}

private struct RefundSheet: View {
    let orderId: String
    let onSubmit: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var ref = ""

    var body: some View {
        NavigationStack {
            Form {
                Text("Order: \(orderId)").font(.footnote)
                TextField("Alasan Refund", text: $reason)
                TextField("No. Referensi Transfer", text: $ref)
            }
            .navigationTitle("Refund Manual")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") { onSubmit(reason, ref); dismiss() }
                        .disabled(reason.isEmpty || ref.isEmpty)
                }
            }
        }
    }
}
