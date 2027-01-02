import Foundation

@MainActor
public final class TenantRolesController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var roles: [RoleDTO] = []
    @Published public private(set) var permissions: [PermissionDTO] = []
    @Published public var feedbackMessage: String?
    @Published public var errorMessage: String?

    private let api: APIClient

    public init(api: APIClient) { self.api = api }

    public func load(gate: PermissionGate) async {
        guard gate.canViewRoles else {
            errorMessage = "Anda tidak memiliki izin melihat daftar role."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            roles = try await api.listRoles()
            permissions = (try? await api.listPermissions()) ?? []
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func createRole(name: String, description: String, permissionIds: [String], gate: PermissionGate) async -> Bool {
        guard gate.canCreateRoles else { return false }
        do {
            _ = try await api.createRole(CreateRoleRequest(name: name, description: description, permissionIds: permissionIds))
            feedbackMessage = "Role baru berhasil dibuat."
            await load(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func updateRole(id: String, name: String, description: String, permissionIds: [String], gate: PermissionGate) async -> Bool {
        guard gate.canUpdateRoles else { return false }
        do {
            _ = try await api.updateRole(id: id, payload: UpdateRoleRequest(name: name, description: description, permissionIds: permissionIds))
            feedbackMessage = "Role berhasil diperbarui."
            await load(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func deleteRole(id: String, gate: PermissionGate) async -> Bool {
        guard gate.canDeleteRoles else { return false }
        do {
            try await api.deleteRole(id: id)
            feedbackMessage = "Role berhasil dihapus."
            await load(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func clear() {
        roles = []
        permissions = []
        feedbackMessage = nil
        errorMessage = nil
    }
}
