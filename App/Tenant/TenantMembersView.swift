import SwiftUI
import KelolaKelasCore

struct TenantMembersView: View {
    @ObservedObject var controller: TenantMembersController
    let gate: PermissionGate
    let isCreator: Bool
    let currentMemberId: String?

    @State private var searchText = ""
    @State private var showInvite = false
    @State private var showCreatorRequest = false
    @State private var roleChangeTarget: MemberDTO?
    @State private var removeTarget: MemberDTO?

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Cari nama atau email...", text: $searchText)
                        .onSubmit { Task { await controller.load(gate: gate, isCreator: isCreator, search: searchText) } }
                    Button { Task { await controller.load(gate: gate, isCreator: isCreator, search: searchText) } } label: {
                        Image(systemName: "magnifyingglass")
                    }
                }
            }
            if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
            if let msg = controller.feedbackMessage { FeedbackBanner(message: msg, isError: false) }

            Section("Anggota Aktif") {
                ForEach(controller.members) { member in
                    let isSelf = member.id == currentMemberId
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(member.fullName).font(.headline)
                            Spacer()
                            StatusBadge(member.role?.name ?? "-")
                        }
                        Text(member.email).font(.caption).foregroundStyle(.secondary)
                        if !isSelf {
                            HStack {
                                if gate.canUpdateMembers && !controller.roles.isEmpty {
                                    Button("Ubah Role") { roleChangeTarget = member }
                                }
                                if gate.canDeleteMembers {
                                    Button("Hapus", role: .destructive) { removeTarget = member }
                                }
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            }

            if gate.canInviteMembers {
                Section("Undangan Tertunda") {
                    if controller.invitations.isEmpty {
                        Text("Tidak ada undangan tertunda").foregroundStyle(.secondary)
                    } else {
                        ForEach(controller.invitations) { inv in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(inv.email).font(.subheadline.bold())
                                    Text("\(inv.emailSent ? "Email terkirim" : "Email gagal") • \(inv.status)").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Kirim Ulang") {
                                    Task { _ = await controller.invite(email: inv.email, roleId: inv.roleId, gate: gate, isCreator: isCreator) }
                                }
                                .buttonStyle(.bordered)
                                Button(role: .destructive) {
                                    Task { _ = await controller.revokeInvitation(id: inv.id, gate: gate, isCreator: isCreator) }
                                } label: { Image(systemName: "trash") }
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }

            if isCreator {
                Section("Pengajuan Akun Owner") {
                    Button("Ajukan Owner / Creator") { showCreatorRequest = true }
                    ForEach(controller.creatorRequests) { req in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(req.targetEmail).font(.subheadline.bold())
                                Spacer()
                                StatusBadge(req.status, tone: statusTone(for: req.status))
                            }
                            Text(req.reason).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Anggota & Undangan")
        .toolbar {
            if gate.canInviteMembers && !controller.roles.isEmpty {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showInvite = true } label: { Image(systemName: "person.badge.plus") }
                }
            }
        }
        .task { await controller.load(gate: gate, isCreator: isCreator) }
        .sheet(isPresented: $showInvite) {
            InviteMemberSheet(roles: controller.roles) { email, roleId in
                Task { _ = await controller.invite(email: email, roleId: roleId, gate: gate, isCreator: isCreator) }
            }
        }
        .sheet(isPresented: Binding(get: { roleChangeTarget != nil }, set: { if !$0 { roleChangeTarget = nil } })) {
            if let member = roleChangeTarget {
                ChangeRoleSheet(member: member, roles: controller.roles) { roleId in
                    Task { _ = await controller.changeRole(memberId: member.id, roleId: roleId, gate: gate, isCreator: isCreator) }
                }
            }
        }
        .sheet(isPresented: $showCreatorRequest) {
            CreatorRequestSheet { email, reason in
                Task { _ = await controller.submitCreatorRequest(targetEmail: email, reason: reason, gate: gate, isCreator: isCreator) }
            }
        }
        .alert("Hapus Anggota?", isPresented: Binding(get: { removeTarget != nil }, set: { if !$0 { removeTarget = nil } })) {
            Button("Hapus", role: .destructive) {
                if let m = removeTarget { Task { _ = await controller.removeMember(memberId: m.id, gate: gate, isCreator: isCreator) } }
                removeTarget = nil
            }
            Button("Batal", role: .cancel) { removeTarget = nil }
        }
    }
}

private struct InviteMemberSheet: View {
    let roles: [RoleDTO]
    let onInvite: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var roleId = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Email", text: $email).textInputAutocapitalization(.never).keyboardType(.emailAddress)
                Picker("Role", selection: $roleId) {
                    ForEach(roles) { r in Text(r.name).tag(r.id) }
                }
            }
            .navigationTitle("Undang Anggota")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kirim") { onInvite(email, roleId); dismiss() }.disabled(email.isEmpty || roleId.isEmpty)
                }
            }
            .onAppear { roleId = roles.first?.id ?? "" }
        }
    }
}

private struct ChangeRoleSheet: View {
    let member: MemberDTO
    let roles: [RoleDTO]
    let onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var roleId = ""

    var body: some View {
        NavigationStack {
            Form {
                Text("Anggota: \(member.fullName)")
                Picker("Role Baru", selection: $roleId) {
                    ForEach(roles) { r in Text(r.name).tag(r.id) }
                }
            }
            .navigationTitle("Ubah Role")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") { onSave(roleId); dismiss() }
                }
            }
            .onAppear { roleId = member.role?.id ?? roles.first?.id ?? "" }
        }
    }
}

private struct CreatorRequestSheet: View {
    let onSubmit: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var email = ""
    @State private var reason = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Email Target", text: $email).textInputAutocapitalization(.never).keyboardType(.emailAddress)
                TextField("Alasan Pengajuan", text: $reason, axis: .vertical).lineLimit(2...5)
            }
            .navigationTitle("Ajukan Owner")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kirim") { onSubmit(email, reason); dismiss() }.disabled(email.isEmpty || reason.isEmpty)
                }
            }
        }
    }
}
