import Foundation

public enum CrossTenantPushOutcome: Sendable, Equatable {
    case openDirectly
    case requireTenantSwitch(targetTenantId: String, target: PushDeepLinkTarget)
}

public enum CrossTenantPushHandler {
    /// Ensures a push notification referencing another tenant never fetches that
    /// tenant's resource under the wrong active JWT context.
    public static func evaluate(target: PushDeepLinkTarget, activeTenantId: String?) -> CrossTenantPushOutcome {
        let targetTenant: String?
        switch target {
        case .chatConversation(_, let tenantId):
            targetTenant = tenantId
        case .scheduleRequestDetail(_, let tenantId):
            targetTenant = tenantId
        case .enrollmentDetail, .transactionDetail:
            targetTenant = nil
        }

        if let targetTenant, !targetTenant.isEmpty, targetTenant != activeTenantId {
            return .requireTenantSwitch(targetTenantId: targetTenant, target: target)
        }
        return .openDirectly
    }
}
