import Foundation

public struct AuthUserDTO: Codable, Sendable, Equatable {
    public let id: String
    public let email: String
    public let firstName: String
    public let lastName: String
    public let isParent: Bool
    public let tenantId: String?

    enum CodingKeys: String, CodingKey {
        case id
        case email
        case firstName = "first_name"
        case lastName = "last_name"
        case isParent = "is_parent"
        case tenantId = "tenant_id"
    }

    public init(id: String, email: String, firstName: String, lastName: String, isParent: Bool, tenantId: String? = nil) {
        self.id = id
        self.email = email
        self.firstName = firstName
        self.lastName = lastName
        self.isParent = isParent
        self.tenantId = tenantId
    }
}

public struct LoginRequest: Codable, Sendable {
    public let email: String
    public let password: String
    public let deviceLabel: String?

    enum CodingKeys: String, CodingKey {
        case email
        case password
        case deviceLabel = "device_label"
    }

    public init(email: String, password: String, deviceLabel: String? = nil) {
        self.email = email
        self.password = password
        self.deviceLabel = deviceLabel
    }
}

public struct LoginResponse: Codable, Sendable, Equatable {
    public let token: String
    public let tenantId: String?
    public let sessionId: String?
    public let refreshToken: String
    public let accessExpiresAt: String?
    public let refreshExpiresAt: String?
    public let user: AuthUserDTO

    enum CodingKeys: String, CodingKey {
        case token
        case tenantId = "tenant_id"
        case sessionId = "session_id"
        case refreshToken = "refresh_token"
        case accessExpiresAt = "access_expires_at"
        case refreshExpiresAt = "refresh_expires_at"
        case user
    }
}

public struct RegisterRequest: Codable, Sendable {
    public let email: String
    public let password: String
    public let firstName: String
    public let lastName: String
    public let phone: String?
    public let isParent: Bool

    enum CodingKeys: String, CodingKey {
        case email
        case password
        case firstName = "first_name"
        case lastName = "last_name"
        case phone
        case isParent = "is_parent"
    }

    public init(email: String, password: String, firstName: String, lastName: String, phone: String? = nil, isParent: Bool) {
        self.email = email
        self.password = password
        self.firstName = firstName
        self.lastName = lastName
        self.phone = phone?.isEmpty == true ? nil : phone
        self.isParent = isParent
    }
}

public struct RegisterResponse: Codable, Sendable, Equatable {
    public let id: String
    public let email: String
    public let firstName: String
    public let lastName: String
    public let isParent: Bool
    public let tenantId: String?

    enum CodingKeys: String, CodingKey {
        case id
        case email
        case firstName = "first_name"
        case lastName = "last_name"
        case isParent = "is_parent"
        case tenantId = "tenant_id"
    }
}

public struct RegisterTenantRequest: Codable, Sendable {
    public let email: String
    public let password: String
    public let firstName: String
    public let lastName: String
    public let phone: String?
    public let tenantName: String
    public let tenantPhone: String?
    public let tenantAddress: String?

    enum CodingKeys: String, CodingKey {
        case email
        case password
        case firstName = "first_name"
        case lastName = "last_name"
        case phone
        case tenantName = "tenant_name"
        case tenantPhone = "tenant_phone"
        case tenantAddress = "tenant_address"
    }

    public init(
        email: String,
        password: String,
        firstName: String,
        lastName: String,
        phone: String? = nil,
        tenantName: String,
        tenantPhone: String? = nil,
        tenantAddress: String? = nil
    ) {
        self.email = email
        self.password = password
        self.firstName = firstName
        self.lastName = lastName
        self.phone = phone?.isEmpty == true ? nil : phone
        self.tenantName = tenantName
        self.tenantPhone = tenantPhone?.isEmpty == true ? nil : tenantPhone
        self.tenantAddress = tenantAddress?.isEmpty == true ? nil : tenantAddress
    }
}

public struct TenantSummaryDTO: Codable, Sendable, Equatable {
    public let id: String
    public let name: String
}

public struct RegisterTenantResponse: Codable, Sendable, Equatable {
    public let token: String
    public let tenantId: String?
    public let sessionId: String?
    public let refreshToken: String?
    public let accessExpiresAt: String?
    public let refreshExpiresAt: String?
    public let user: AuthUserDTO?
    public let tenant: TenantSummaryDTO?

    enum CodingKeys: String, CodingKey {
        case token
        case tenantId = "tenant_id"
        case sessionId = "session_id"
        case refreshToken = "refresh_token"
        case accessExpiresAt = "access_expires_at"
        case refreshExpiresAt = "refresh_expires_at"
        case user
        case tenant
    }
}

public struct RefreshRequest: Codable, Sendable {
    public let refreshToken: String

    enum CodingKeys: String, CodingKey {
        case refreshToken = "refresh_token"
    }

    public init(refreshToken: String) {
        self.refreshToken = refreshToken
    }
}

public struct RefreshResponse: Codable, Sendable, Equatable {
    public let token: String
    public let tenantId: String?
    public let sessionId: String?
    public let refreshToken: String
    public let accessExpiresAt: String?
    public let refreshExpiresAt: String?

    enum CodingKeys: String, CodingKey {
        case token
        case tenantId = "tenant_id"
        case sessionId = "session_id"
        case refreshToken = "refresh_token"
        case accessExpiresAt = "access_expires_at"
        case refreshExpiresAt = "refresh_expires_at"
    }
}

public struct LogoutRequest: Codable, Sendable {
    public let allDevices: Bool

    enum CodingKeys: String, CodingKey {
        case allDevices = "all_devices"
    }

    public init(allDevices: Bool = false) {
        self.allDevices = allDevices
    }
}

public struct LogoutResponse: Codable, Sendable, Equatable {
    public let revokedAll: Bool

    enum CodingKeys: String, CodingKey {
        case revokedAll = "revoked_all"
    }
}

public struct PasswordResetRequestPayload: Codable, Sendable {
    public let email: String

    public init(email: String) {
        self.email = email
    }
}

public struct PasswordResetConfirmPayload: Codable, Sendable {
    public let token: String
    public let password: String

    public init(token: String, password: String) {
        self.token = token
        self.password = password
    }
}

public struct AuthMeResponse: Codable, Sendable, Equatable {
    public let userId: String
    public let email: String
    public let firstName: String
    public let lastName: String
    public let isParent: Bool
    public let isPlatformAdmin: Bool
    public let tenantId: String?
    public let roleId: String?
    public let memberId: String?
    public let sessionId: String?
    public let membershipCount: Int
    public let hasMultipleMemberships: Bool

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case email
        case firstName = "first_name"
        case lastName = "last_name"
        case isParent = "is_parent"
        case isPlatformAdmin = "is_platform_admin"
        case tenantId = "tenant_id"
        case roleId = "role_id"
        case memberId = "member_id"
        case sessionId = "session_id"
        case membershipCount = "membership_count"
        case hasMultipleMemberships = "has_multiple_memberships"
    }

    public init(
        userId: String,
        email: String,
        firstName: String,
        lastName: String,
        isParent: Bool,
        isPlatformAdmin: Bool = false,
        tenantId: String? = nil,
        roleId: String? = nil,
        memberId: String? = nil,
        sessionId: String? = nil,
        membershipCount: Int = 0,
        hasMultipleMemberships: Bool = false
    ) {
        self.userId = userId
        self.email = email
        self.firstName = firstName
        self.lastName = lastName
        self.isParent = isParent
        self.isPlatformAdmin = isPlatformAdmin
        self.tenantId = tenantId
        self.roleId = roleId
        self.memberId = memberId
        self.sessionId = sessionId
        self.membershipCount = membershipCount
        self.hasMultipleMemberships = hasMultipleMemberships
    }

    public var fullName: String {
        let joined = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? email : joined
    }
}

public struct TenantMembershipChoice: Codable, Sendable, Equatable, Identifiable {
    public let tenantId: String
    public let tenantName: String
    public let memberId: String
    public let roleId: String
    public let roleName: String

    public var id: String { tenantId }

    enum CodingKeys: String, CodingKey {
        case tenantId = "tenant_id"
        case tenantName = "tenant_name"
        case memberId = "member_id"
        case roleId = "role_id"
        case roleName = "role_name"
    }

    public init(tenantId: String, tenantName: String, memberId: String, roleId: String, roleName: String) {
        self.tenantId = tenantId
        self.tenantName = tenantName
        self.memberId = memberId
        self.roleId = roleId
        self.roleName = roleName
    }
}

public struct OwnMembershipResponse: Codable, Sendable, Equatable {
    public let memberId: String
    public let roleId: String
    public let roleName: String
    public let permissions: [String]

    enum CodingKeys: String, CodingKey {
        case memberId = "member_id"
        case roleId = "role_id"
        case roleName = "role_name"
        case permissions
    }

    public init(memberId: String, roleId: String, roleName: String, permissions: [String]) {
        self.memberId = memberId
        self.roleId = roleId
        self.roleName = roleName
        self.permissions = permissions
    }

    public func hasPermission(_ permission: String) -> Bool {
        permissions.contains(permission)
    }
}

public struct SwitchTenantRequest: Codable, Sendable {
    public let tenantId: String

    enum CodingKeys: String, CodingKey {
        case tenantId = "tenant_id"
    }

    public init(tenantId: String) {
        self.tenantId = tenantId
    }
}

public struct SwitchTenantResponse: Codable, Sendable, Equatable {
    public let token: String
    public let sessionId: String?
    public let accessExpiresAt: String?
    public let membership: TenantMembershipChoice

    enum CodingKeys: String, CodingKey {
        case token
        case sessionId = "session_id"
        case accessExpiresAt = "access_expires_at"
        case membership
    }
}
