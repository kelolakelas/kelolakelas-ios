import Foundation

@MainActor
public final class TenantMembersController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public var searchQuery = ""
    @Published public private(set) var members: [MemberDTO] = []
    @Published public private(set) var roles: [RoleDTO] = []
    @Published public private(set) var invitations: [TenantInvitationDTO] = []
    @Published public private(set) var creatorRequests: [CreatorRequestDTO] = []
    @Published public var feedbackMessage: String?
    @Published public var errorMessage: String?

    private let api: APIClient

    public init(api: APIClient) { self.api = api }

    public func load(gate: PermissionGate, isCreator: Bool, search: String? = nil) async {
        guard gate.canViewMembers else {
            errorMessage = "Anda tidak memiliki izin melihat daftar anggota."
            return
        }
        let targetSearch = search ?? searchQuery
        searchQuery = targetSearch
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            members = try await api.listMembers(page: 1, pageSize: 50, search: targetSearch.isEmpty ? nil : targetSearch).items
            roles = gate.canViewRoles ? ((try? await api.listRoles()) ?? []) : []
            invitations = gate.canInviteMembers ? ((try? await api.listInvitations()) ?? []) : []
            creatorRequests = isCreator ? ((try? await api.listCreatorRequests()) ?? []) : []
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func invite(email: String, roleId: String, gate: PermissionGate, isCreator: Bool) async -> Bool {
        guard gate.canInviteMembers else { return false }
        do {
            let inv = try await api.createInvitation(email: email, roleId: roleId)
            feedbackMessage = inv.emailSent ? "Undangan terkirim ke \(inv.email)." : "Undangan dibuat, namun email gagal terkirim."
            await load(gate: gate, isCreator: isCreator)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func revokeInvitation(id: String, gate: PermissionGate, isCreator: Bool) async -> Bool {
        guard gate.canInviteMembers else { return false }
        do {
            try await api.revokeInvitation(id: id)
            feedbackMessage = "Undangan berhasil dicabut."
            await load(gate: gate, isCreator: isCreator)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func changeRole(memberId: String, roleId: String, gate: PermissionGate, isCreator: Bool) async -> Bool {
        guard gate.canUpdateMembers else { return false }
        do {
            _ = try await api.updateMemberRole(memberId: memberId, roleId: roleId)
            feedbackMessage = "Role anggota berhasil diperbarui."
            await load(gate: gate, isCreator: isCreator)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func removeMember(memberId: String, gate: PermissionGate, isCreator: Bool) async -> Bool {
        guard gate.canDeleteMembers else { return false }
        do {
            try await api.removeMember(memberId: memberId)
            feedbackMessage = "Anggota berhasil dihapus."
            await load(gate: gate, isCreator: isCreator)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func submitCreatorRequest(targetEmail: String, reason: String, gate: PermissionGate, isCreator: Bool) async -> Bool {
        guard isCreator else { return false }
        do {
            _ = try await api.createCreatorRequest(CreateCreatorRequestPayload(targetEmail: targetEmail, reason: reason))
            feedbackMessage = "Pengajuan akun Owner/Creator berhasil dikirim."
            await load(gate: gate, isCreator: isCreator)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func clear() {
        members = []
        roles = []
        invitations = []
        creatorRequests = []
        feedbackMessage = nil
        errorMessage = nil
    }
}
