import SwiftUI
import KelolaKelasCore

struct AccountSettingsView: View {
    let user: AuthMeResponse
    @ObservedObject var sessionManager: SessionManager

    var body: some View {
        Form {
            Section("Profil") {
                LabeledContent("Nama", value: user.fullName)
                LabeledContent("Email", value: user.email)
            }
            Section("Sesi") {
                Button("Keluar (Perangkat Ini)", role: .destructive) {
                    Task { await sessionManager.logout(allDevices: false) }
                }
                Button("Keluar dari Semua Perangkat", role: .destructive) {
                    Task { await sessionManager.logout(allDevices: true) }
                }
            }
        }
        .navigationTitle("Akun")
    }
}

struct NoActiveMembershipView: View {
    let user: AuthMeResponse
    @ObservedObject var sessionManager: SessionManager

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                KelolaKelasBrandHeader(subtitle: "Tidak Ada Keanggotaan Aktif")
                Text("Halo, \(user.fullName)").font(.headline)
                Text("Akun Anda belum terhubung ke lembaga aktif mana pun. Minta undangan dari admin lembaga atau coba muat ulang.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Muat Ulang") {
                    Task { await sessionManager.bootstrap() }
                }
                .buttonStyle(.borderedProminent)
                Button("Keluar", role: .destructive) {
                    Task { await sessionManager.logout() }
                }
                Spacer()
            }
            .padding()
        }
    }
}

struct TenantSwitcherSheet: View {
    let memberships: [TenantMembershipChoice]
    let currentTenantId: String?
    let onSelect: (TenantMembershipChoice) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirmTarget: TenantMembershipChoice?

    var body: some View {
        NavigationStack {
            List(memberships, id: \.tenantId) { choice in
                Button {
                    confirmTarget = choice
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(choice.tenantName).font(.headline)
                            Text(choice.roleName).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if choice.tenantId == currentTenantId {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(KelolaKelasColors.oliveText)
                        }
                    }
                }
            }
            .navigationTitle("Pilih Lembaga")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Tutup") { dismiss() }
                }
            }
            .alert(
                "Ganti ke \(confirmTarget?.tenantName ?? "")?",
                isPresented: Binding(get: { confirmTarget != nil }, set: { if !$0 { confirmTarget = nil } })
            ) {
                Button("Beralih") {
                    if let target = confirmTarget {
                        onSelect(target)
                        dismiss()
                    }
                }
                Button("Batal", role: .cancel) { confirmTarget = nil }
            } message: {
                Text("Sesi aktif akan beralih ke lembaga ini.")
            }
        }
    }
}
