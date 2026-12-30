import KelolaKelasCore
import SwiftUI

struct ParentShellView: View {
    @ObservedObject var sessionManager: SessionManager
    let user: AuthMeResponse

    var body: some View {
        TabView {
            NavigationStack {
                VStack(spacing: 12) {
                    Text("Halo, \(user.fullName)")
                        .font(.title2.bold())
                    Text("Ringkasan jadwal, progres belajar, dan tagihan anak Anda akan tersedia di sini.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .navigationTitle("Beranda")
            }
            .tabItem {
                Label("Beranda", systemImage: "house")
            }

            NavigationStack {
                Text("Daftar kelas dan pembayaran")
                    .foregroundStyle(.secondary)
                    .navigationTitle("Kelas & Tagihan")
            }
            .tabItem {
                Label("Tagihan", systemImage: "creditcard")
            }

            NavigationStack {
                Text("Pesan dan notifikasi")
                    .foregroundStyle(.secondary)
                    .navigationTitle("Chat")
            }
            .tabItem {
                Label("Chat", systemImage: "bubble.left.and.bubble.right")
            }

            AccountSettingsView(sessionManager: sessionManager, user: user)
                .tabItem {
                    Label("Akun", systemImage: "person.circle")
                }
        }
    }
}

struct TenantOpsShellView: View {
    @ObservedObject var sessionManager: SessionManager
    let user: AuthMeResponse
    let memberships: [TenantMembershipChoice]
    let activeMembership: OwnMembershipResponse?
    let membershipError: String?

    @State private var showingTenantSwitcher = false

    var body: some View {
        TabView {
            NavigationStack {
                List {
                    if let membershipError {
                        Section {
                            Text(membershipError)
                                .font(.footnote)
                                .foregroundStyle(.orange)
                            Button("Muat Ulang Hak Akses") {
                                Task { await sessionManager.retryMembershipLoad() }
                            }
                        }
                    }

                    Section("Ringkasan") {
                        LabeledContent("Akun", value: user.fullName)
                        if let activeMembership {
                            LabeledContent("Peran", value: activeMembership.roleName)
                        } else {
                            LabeledContent("Peran", value: "Menunggu verifikasi izin")
                        }
                    }

                    if memberships.count > 1 {
                        Section {
                            Button("Ganti Organisasi") {
                                showingTenantSwitcher = true
                            }
                        }
                    }

                    if let activeMembership {
                        Section("Modul Aktif") {
                            Label("Sesi Mengajar Saya", systemImage: "calendar")
                            if activeMembership.hasPermission("chat:manage") {
                                Label("Chat & Persetujuan", systemImage: "bubble.left.and.bubble.right")
                            }
                            if activeMembership.hasPermission("report:read") {
                                Label("Rapor Siswa", systemImage: "doc.text")
                            }
                            if activeMembership.hasPermission("member:read") {
                                Label("Anggota Organisasi", systemImage: "person.3")
                            }
                        }
                    }
                }
                .navigationTitle("Operasional")
                .sheet(isPresented: $showingTenantSwitcher) {
                    TenantSwitcherSheet(
                        sessionManager: sessionManager,
                        memberships: memberships,
                        currentTenantId: user.tenantId
                    )
                }
            }
            .tabItem {
                Label("Operasional", systemImage: "square.grid.2x2")
            }

            AccountSettingsView(sessionManager: sessionManager, user: user)
                .tabItem {
                    Label("Akun", systemImage: "person.circle")
                }
        }
    }
}

struct TenantSwitcherSheet: View {
    @ObservedObject var sessionManager: SessionManager
    let memberships: [TenantMembershipChoice]
    let currentTenantId: String?

    @Environment(\.dismiss) private var dismiss
    @State private var candidate: TenantMembershipChoice?

    var body: some View {
        NavigationStack {
            List(memberships) { choice in
                Button {
                    if choice.tenantId != currentTenantId {
                        candidate = choice
                    } else {
                        dismiss()
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(choice.tenantName).font(.headline)
                            Text(choice.roleName).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if choice.tenantId == currentTenantId {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.blue)
                        }
                    }
                }
            }
            .navigationTitle("Pilih Organisasi")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Tutup") { dismiss() }
                }
            }
            .alert(
                "Ganti Organisasi?",
                isPresented: Binding(
                    get: { candidate != nil },
                    set: { if !$0 { candidate = nil } }
                ),
                presenting: candidate
            ) { target in
                Button("Batal", role: .cancel) { candidate = nil }
                Button("Ganti") {
                    Task {
                        await sessionManager.switchTenant(to: target.tenantId)
                        candidate = nil
                        dismiss()
                    }
                }
            } message: { target in
                Text("Semua data sementara organisasi sebelumnya akan ditutup sebelum memuat \(target.tenantName).")
            }
        }
    }
}

struct NoActiveMembershipView: View {
    @ObservedObject var sessionManager: SessionManager
    let user: AuthMeResponse

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "building.2")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("Belum Ada Organisasi Aktif")
                    .font(.title3.bold())
                Text("Akun \(user.email) belum terhubung dengan organisasi aktif. Terima undangan dari admin atau hubungi pengelola.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button("Keluar", role: .destructive) {
                    Task { await sessionManager.logout() }
                }
                .buttonStyle(.bordered)
            }
            .padding()
            .navigationTitle("KelolaKelas")
        }
    }
}

struct AccountSettingsView: View {
    @ObservedObject var sessionManager: SessionManager
    let user: AuthMeResponse

    var body: some View {
        NavigationStack {
            Form {
                Section("Profil") {
                    LabeledContent("Nama", value: user.fullName)
                    LabeledContent("Email", value: user.email)
                }
                Section {
                    Button("Keluar dari Perangkat Ini", role: .destructive) {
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
}
