import SwiftUI
import KelolaKelasCore

struct TenantRolesView: View {
    @ObservedObject var controller: TenantRolesController
    let gate: PermissionGate

    @State private var showForm = false
    @State private var editing: RoleDTO?
    @State private var deleteTarget: RoleDTO?

    var body: some View {
        List {
            if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
            if let msg = controller.feedbackMessage { FeedbackBanner(message: msg, isError: false) }

            ForEach(controller.roles) { role in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(role.name).font(.headline)
                        Spacer()
                        StatusBadge(role.isSystemRole ? "Sistem" : "Kustom", tone: role.isSystemRole ? .neutral : .success)
                    }
                    if let desc = role.description, !desc.isEmpty {
                        Text(desc).font(.caption).foregroundStyle(.secondary)
                    }
                    Text("\(role.permissions.count) izin aktif").font(.caption2).foregroundStyle(.secondary)
                    if !role.isSystemRole {
                        HStack {
                            if gate.canUpdateRoles {
                                Button("Edit") { editing = role; showForm = true }
                            }
                            if gate.canDeleteRoles {
                                Button("Hapus", role: .destructive) { deleteTarget = role }
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .navigationTitle("Role & Hak Akses")
        .toolbar {
            if gate.canCreateRoles {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { editing = nil; showForm = true } label: { Image(systemName: "plus") }
                }
            }
        }
        .task { await controller.load(gate: gate) }
        .sheet(isPresented: $showForm) {
            RoleFormSheet(initial: editing, allPermissions: controller.permissions) { name, desc, permIds in
                Task {
                    if let r = editing {
                        _ = await controller.updateRole(id: r.id, name: name, description: desc, permissionIds: permIds, gate: gate)
                    } else {
                        _ = await controller.createRole(name: name, description: desc, permissionIds: permIds, gate: gate)
                    }
                }
            }
        }
        .alert("Hapus Role?", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })) {
            Button("Hapus", role: .destructive) {
                if let r = deleteTarget { Task { _ = await controller.deleteRole(id: r.id, gate: gate) } }
                deleteTarget = nil
            }
            Button("Batal", role: .cancel) { deleteTarget = nil }
        }
    }
}

private struct RoleFormSheet: View {
    let initial: RoleDTO?
    let allPermissions: [PermissionDTO]
    let onSave: (String, String, [String]) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var desc = ""
    @State private var selectedIds: Set<String> = []

    var body: some View {
        NavigationStack {
            Form {
                Section("Detail Role") {
                    TextField("Nama Role", text: $name)
                    TextField("Deskripsi (opsional)", text: $desc)
                }
                Section("Izin (\(selectedIds.count))") {
                    ForEach(allPermissions) { perm in
                        Button {
                            if selectedIds.contains(perm.id) { selectedIds.remove(perm.id) }
                            else { selectedIds.insert(perm.id) }
                        } label: {
                            HStack {
                                Image(systemName: selectedIds.contains(perm.id) ? "checkmark.square.fill" : "square")
                                Text(perm.name).font(.footnote).foregroundStyle(.primary)
                            }
                        }
                    }
                }
            }
            .navigationTitle(initial == nil ? "Buat Role" : "Edit Role")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") { onSave(name, desc, Array(selectedIds)); dismiss() }.disabled(name.isEmpty)
                }
            }
            .onAppear {
                name = initial?.name ?? ""
                desc = initial?.description ?? ""
                selectedIds = Set(initial?.permissions.map(\.id) ?? [])
            }
        }
    }
}
