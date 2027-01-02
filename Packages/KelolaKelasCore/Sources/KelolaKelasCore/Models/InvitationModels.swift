import Foundation

public struct InvitationVerifyDTO: Codable, Sendable, Equatable {
    public let id: String
    public let tenantId: String
    public let roleId: String
    public let email: String
    public let token: String
    public let isUsed: Bool
    public let expiresAt: String?
    public let tenantName: String
    public let roleName: String
    public let emailSent: Bool
    public let existingAccount: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case tenantId = "tenant_id"
        case roleId = "role_id"
        case email
        case token
        case isUsed = "is_used"
        case expiresAt = "expires_at"
        case tenantName = "tenant_name"
        case roleName = "role_name"
        case emailSent = "email_sent"
        case existingAccount = "existing_account"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.tenantId = try c.decodeIfPresent(String.self, forKey: .tenantId) ?? ""
        self.roleId = try c.decodeIfPresent(String.self, forKey: .roleId) ?? ""
        self.email = try c.decodeIfPresent(String.self, forKey: .email) ?? ""
        self.token = try c.decodeIfPresent(String.self, forKey: .token) ?? ""
        self.isUsed = try c.decodeIfPresent(Bool.self, forKey: .isUsed) ?? false
        self.expiresAt = try c.decodeIfPresent(String.self, forKey: .expiresAt)
        self.tenantName = try c.decodeIfPresent(String.self, forKey: .tenantName) ?? ""
        self.roleName = try c.decodeIfPresent(String.self, forKey: .roleName) ?? ""
        self.emailSent = try c.decodeIfPresent(Bool.self, forKey: .emailSent) ?? false
        self.existingAccount = try c.decodeIfPresent(Bool.self, forKey: .existingAccount) ?? false
    }
}

public struct InvitationRegisterRequest: Codable, Sendable {
    public let token: String
    public let firstName: String
    public let lastName: String
    public let password: String

    enum CodingKeys: String, CodingKey {
        case token
        case firstName = "first_name"
        case lastName = "last_name"
        case password
    }

    public init(token: String, firstName: String, lastName: String, password: String) {
        self.token = token
        self.firstName = firstName
        self.lastName = lastName
        self.password = password
    }
}

public struct InvitationAcceptRequest: Codable, Sendable {
    public let token: String
    public init(token: String) { self.token = token }
}

public struct InvitationAcceptResponse: Codable, Sendable, Equatable {
    public let tenantId: String
    public let memberId: String
    public let roleId: String

    enum CodingKeys: String, CodingKey {
        case tenantId = "tenant_id"
        case memberId = "member_id"
        case roleId = "role_id"
    }
}

public struct TenantInvitationDTO: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let email: String
    public let roleId: String
    public let expiresAt: String?
    public let status: String
    public let emailSent: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case email
        case roleId = "role_id"
        case expiresAt = "expires_at"
        case status
        case emailSent = "email_sent"
    }
}

public struct CreateInvitationRequest: Codable, Sendable {
    public let email: String
    public let roleId: String
    enum CodingKeys: String, CodingKey {
        case email
        case roleId = "role_id"
    }
    public init(email: String, roleId: String) {
        self.email = email
        self.roleId = roleId
    }
}
