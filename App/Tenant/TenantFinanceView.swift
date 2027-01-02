import SwiftUI
import KelolaKelasCore

struct TenantFinanceView: View {
    @ObservedObject var controller: TenantFinanceController
    let gate: PermissionGate

    @State private var showBankSheet = false
    @State private var showWithdrawSheet = false

    var body: some View {
        List {
            if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
            if let msg = controller.feedbackMessage { FeedbackBanner(message: msg, isError: false) }

            Section("Saldo Wallet") {
                LabeledContent("Tersedia", value: KelolaKelasFormatters.formatRupiah(controller.wallet?.availableBalance ?? 0))
                LabeledContent("Tertahan", value: KelolaKelasFormatters.formatRupiah(controller.wallet?.pendingBalance ?? 0))
                if gate.canWithdrawBilling {
                    Button("Ajukan Penarikan Dana") { showWithdrawSheet = true }
                        .disabled(controller.primaryBankAccount == nil)
                }
            }

            if gate.canWithdrawBilling {
                Section("Rekening Bank Pencairan") {
                    Button("Tambah Rekening Bank") { showBankSheet = true }
                    ForEach(controller.bankAccounts) { bank in
                        HStack {
                            VStack(alignment: .leading) {
                                Text("\(bank.bankCode) • \(bank.accountNumber)").font(.headline)
                                Text(bank.accountName).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if bank.isPrimary {
                                StatusBadge("Utama", tone: .success)
                            } else {
                                Button("Utama") {
                                    Task { _ = await controller.setPrimaryBankAccount(id: bank.id, gate: gate) }
                                }
                                .buttonStyle(.bordered)
                                Button(role: .destructive) {
                                    Task { _ = await controller.deleteBankAccount(id: bank.id, gate: gate) }
                                } label: { Image(systemName: "trash") }
                            }
                        }
                        .buttonStyle(.borderless)
                    }
                }

                Section("Riwayat Penarikan") {
                    if controller.withdrawals.isEmpty {
                        Text("Belum ada riwayat penarikan").foregroundStyle(.secondary)
                    } else {
                        ForEach(controller.withdrawals) { w in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(KelolaKelasFormatters.formatRupiah(w.amount)).font(.headline)
                                    Spacer()
                                    StatusBadge(w.status, tone: statusTone(for: w.status))
                                }
                                Text("\(w.bankCode) \(w.accountNumber) (\(w.accountName))").font(.caption)
                                if w.status.lowercased() == "requested" {
                                    Button("Batalkan Penarikan", role: .destructive) {
                                        Task { _ = await controller.cancelWithdrawal(id: w.id, gate: gate) }
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                    }
                }
            }

            Section("Mutasi / Ledger") {
                if controller.ledger.isEmpty {
                    Text("Belum ada mutasi").foregroundStyle(.secondary)
                } else {
                    ForEach(controller.ledger) { entry in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(entry.entryType).font(.subheadline.bold())
                                if let desc = entry.description, !desc.isEmpty {
                                    Text(desc).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text(KelolaKelasFormatters.formatRupiah(entry.amount)).font(.subheadline)
                        }
                    }
                }
            }
        }
        .navigationTitle("Keuangan")
        .task { await controller.load(gate: gate) }
        .refreshable { await controller.load(gate: gate) }
        .sheet(isPresented: $showBankSheet) {
            AddBankSheet(defaultPrimary: controller.bankAccounts.isEmpty) { code, number, name, primary in
                Task { _ = await controller.addBankAccount(bankCode: code, accountNumber: number, accountName: name, isPrimary: primary, gate: gate) }
            }
        }
        .sheet(isPresented: $showWithdrawSheet) {
            WithdrawSheet(primaryBank: controller.primaryBankAccount) { amount in
                Task { _ = await controller.requestWithdrawal(amount: amount, gate: gate) }
            }
        }
    }
}

private struct AddBankSheet: View {
    let defaultPrimary: Bool
    let onSave: (String, String, String, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var number = ""
    @State private var name = ""
    @State private var isPrimary = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Kode Bank (mis. BCA)", text: $code).textInputAutocapitalization(.characters)
                TextField("Nomor Rekening", text: $number).keyboardType(.numberPad)
                TextField("Nama Pemilik", text: $name)
                Toggle("Jadikan Rekening Utama", isOn: $isPrimary)
            }
            .navigationTitle("Tambah Rekening")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") { onSave(code.uppercased(), number, name, isPrimary); dismiss() }
                        .disabled(code.isEmpty || number.isEmpty || name.isEmpty)
                }
            }
            .onAppear { isPrimary = defaultPrimary }
        }
    }
}

private struct WithdrawSheet: View {
    let primaryBank: BankAccountDTO?
    let onSubmit: (Int64) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var amountText = ""

    var body: some View {
        NavigationStack {
            Form {
                if let primaryBank {
                    Text("Tujuan: \(primaryBank.bankCode) \(primaryBank.accountNumber) (\(primaryBank.accountName))").font(.footnote)
                }
                TextField("Nominal (min. 50000)", text: $amountText).keyboardType(.numberPad)
            }
            .navigationTitle("Ajukan Penarikan")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ajukan") {
                        onSubmit(Int64(amountText) ?? 0)
                        dismiss()
                    }
                    .disabled((Int64(amountText) ?? 0) < 50_000)
                }
            }
        }
    }
}
