import Foundation

/// Fail-closed permission gate derived strictly from `GET /api/v1/members/me/membership`.
/// Never hardcodes role names.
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

    public var canViewSessions: Bool { permissions.contains("schedule:read") }
    public var canRecordAttendance: Bool {
        permissions.contains("attendance:create") || permissions.contains("attendance:update")
    }
    // KEL-214 parity: substitute tutor & reschedule require BOTH schedule:update and member:read.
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
    public var canViewScheduleRequests: Bool { permissions.contains("enrollment:read") }
    public var canDecideScheduleRequests: Bool { permissions.contains("enrollment:update") }
    public var canSendPaymentLink: Bool {
        permissions.contains("enrollment:update") &&
            permissions.contains("chat:manage") &&
            permissions.contains("billing:read")
    }
    public var canManageChat: Bool { permissions.contains("chat:manage") }

    public func canEditSession(_ session: SessionDTO) -> Bool {
        canRescheduleOrSubstitute && session.status.lowercased() != "cancelled"
    }
}
