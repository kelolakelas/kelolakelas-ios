import Foundation

/// Fail-closed permission gate derived strictly from `GET /api/v1/members/me/membership`.
public struct PermissionGate: Sendable, Equatable {
    private let permissions: Set<String>

    public init(permissions: Set<String>) {
        self.permissions = permissions
    }

    public static let failClosed = PermissionGate(permissions: [])

    public static func from(_ membership: OwnMembershipResponse?) -> PermissionGate {
        guard let membership else { return .failClosed }
        return PermissionGate(permissions: Set(membership.permissions))
    }

    public static func isCreatorRole(_ membership: OwnMembershipResponse?) -> Bool {
        membership?.roleName.lowercased() == "creator"
    }

    public var canViewSessions: Bool { permissions.contains("schedule:read") }
    public var canRecordAttendance: Bool {
        permissions.contains("attendance:create") || permissions.contains("attendance:update")
    }
    public var canRescheduleOrSubstitute: Bool {
        permissions.contains("schedule:update") && permissions.contains("member:read")
    }
    public var missingMemberReadForSubstitute: Bool {
        permissions.contains("schedule:update") && !permissions.contains("member:read")
    }
    public var canViewReports: Bool { permissions.contains("report:read") }
    public var canCreateReports: Bool { permissions.contains("report:create") }
    public var canUpdateReports: Bool { permissions.contains("report:update") }
    public var canDeleteReports: Bool { permissions.contains("report:delete") }
    public var canViewEnrollments: Bool { permissions.contains("enrollment:read") }
    public var canViewScheduleRequests: Bool { permissions.contains("enrollment:read") }
    public var canDecideScheduleRequests: Bool { permissions.contains("enrollment:update") }
    public var canSendPaymentLink: Bool {
        permissions.contains("enrollment:update") &&
            permissions.contains("chat:manage") &&
            permissions.contains("billing:read")
    }
    public var canManageChat: Bool { permissions.contains("chat:manage") }

    // Classes, Categories & Schedules
    public var canViewClasses: Bool { permissions.contains("class:read") }
    public var canCreateClasses: Bool { permissions.contains("class:create") }
    public var canUpdateClasses: Bool { permissions.contains("class:update") }
    public var canDeleteClasses: Bool { permissions.contains("class:delete") }
    public var canCreateCategories: Bool { permissions.contains("category:create") }
    public var canUpdateCategories: Bool { permissions.contains("category:update") }
    public var canDeleteCategories: Bool { permissions.contains("category:delete") }
    public var canCreateSchedules: Bool { permissions.contains("schedule:create") }
    public var canUpdateSchedules: Bool { permissions.contains("schedule:update") }
    public var canDeleteSchedules: Bool { permissions.contains("schedule:delete") }

    // Billing, Vouchers & Finance
    public var canViewVouchers: Bool { permissions.contains("voucher:read") }
    public var canCreateVouchers: Bool { permissions.contains("voucher:create") }
    public var canUpdateVouchers: Bool { permissions.contains("voucher:update") }
    public var canDeleteVouchers: Bool { permissions.contains("voucher:delete") }
    public var canViewBilling: Bool { permissions.contains("billing:read") }
    public var canRefundBilling: Bool { permissions.contains("billing:refund") }
    public var canWithdrawBilling: Bool { permissions.contains("billing:withdraw") }

    // Members, Roles & Settings
    public var canViewMembers: Bool { permissions.contains("member:read") }
    public var canInviteMembers: Bool { permissions.contains("member:invite") }
    public var canUpdateMembers: Bool { permissions.contains("member:update") }
    public var canDeleteMembers: Bool { permissions.contains("member:delete") }
    public var canViewRoles: Bool { permissions.contains("role:read") }
    public var canCreateRoles: Bool { permissions.contains("role:create") }
    public var canUpdateRoles: Bool { permissions.contains("role:update") }
    public var canDeleteRoles: Bool { permissions.contains("role:delete") }
    public var canViewSettings: Bool { permissions.contains("tenant:read") }
    public var canUpdateSettings: Bool { permissions.contains("tenant:update") }

    public func canEditSession(_ session: SessionDTO) -> Bool {
        canRescheduleOrSubstitute && session.status.lowercased() != "cancelled"
    }
}
