import SwiftUI
import KelolaKelasCore

struct TenantVouchersView: View {
    @ObservedObject var controller: TenantVouchersController
    let gate: PermissionGate

    @State private var showCreate = false
    @State private var deleteTarget: VoucherDTO?

    var body: some View {
        List {
            if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
            if let msg = controller.feedbackMessage { FeedbackBanner(message: msg, isError: false) }
            if controller.vouchers.isEmpty && !controller.isLoading {
                EmptyStateCard(title: "Belum ada voucher diskon")
            } else {
                ForEach(controller.vouchers) { v in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(v.code).font(.headline)
                            Spacer()
                            StatusBadge(v.isActive ? "Aktif" : "Nonaktif", tone: v.isActive ? .success : .neutral)
                        }
                        let disc = v.discountType == "percentage" ? "\(v.discountValue)%" : KelolaKelasFormatters.formatRupiah(Int64(v.discountValue))
                        Text("Diskon: \(disc) • Pakai: \(v.currentUses)/\(v.maxUses.map(String.init) ?? "∞")").font(.caption)
                        HStack {
                            if gate.canUpdateVouchers {
                                Button(v.isActive ? "Nonaktifkan" : "Aktifkan") {
                                    Task { _ = await controller.update(id: v.id, UpdateVoucherRequest(isActive: !v.isActive), gate: gate) }
                                }
                            }
                            if gate.canDeleteVouchers && v.currentUses == 0 {
                                Button("Hapus", role: .destructive) { deleteTarget = v }
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }
                PaginationFooter(hasMore: controller.hasMore, isLoading: controller.isLoading) {
                    Task { await controller.load(gate: gate, page: controller.page + 1) }
                }
            }
        }
        .navigationTitle("Voucher Diskon")
        .toolbar {
            if gate.canCreateVouchers {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showCreate = true } label: { Image(systemName: "plus") }
                }
            }
        }
        .task { await controller.load(gate: gate) }
        .sheet(isPresented: $showCreate) {
            VoucherCreateSheet { payload in
                Task { _ = await controller.create(payload, gate: gate) }
            }
        }
        .alert("Hapus Voucher?", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })) {
            Button("Hapus", role: .destructive) {
                if let target = deleteTarget { Task { _ = await controller.delete(id: target.id, gate: gate) } }
                deleteTarget = nil
            }
            Button("Batal", role: .cancel) { deleteTarget = nil }
        }
    }
}

private struct VoucherCreateSheet: View {
    let onCreate: (CreateVoucherRequest) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var discountType = "percentage"
    @State private var discountValue = ""
    @State private var minTx = "0"
    @State private var maxUses = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Kode Voucher", text: $code).textInputAutocapitalization(.characters)
                Picker("Tipe Diskon", selection: $discountType) {
                    Text("Persen").tag("percentage")
                    Text("Nominal").tag("fixed_amount")
                }
                .pickerStyle(.segmented)
                TextField("Nilai Diskon", text: $discountValue).keyboardType(.decimalPad)
                TextField("Min. Transaksi (IDR)", text: $minTx).keyboardType(.numberPad)
                TextField("Maks. Pemakaian (opsional)", text: $maxUses).keyboardType(.numberPad)
            }
            .navigationTitle("Buat Voucher")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        onCreate(
                            CreateVoucherRequest(
                                code: code.uppercased(),
                                discountType: discountType,
                                discountValue: Double(discountValue) ?? 0,
                                minTransactionAmount: Int64(minTx) ?? 0,
                                maxUses: Int(maxUses)
                            )
                        )
                        dismiss()
                    }
                    .disabled(code.isEmpty || (Double(discountValue) ?? 0) <= 0)
                }
            }
        }
    }
}
