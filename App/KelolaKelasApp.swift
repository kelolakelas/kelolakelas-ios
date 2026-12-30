import KelolaKelasCore
import SwiftUI
import UserNotifications

@main
struct KelolaKelasApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var sessionManager: SessionManager

    init() {
        let apiURLString = Bundle.main.object(forInfoDictionaryKey: "API_BASE_URL") as? String
        let config = AppEnvironment.from(apiBaseURLString: apiURLString)
        let client = APIClient(configuration: config, tokenStore: KeychainTokenStore())
        let manager = SessionManager(apiClient: client)
        _sessionManager = StateObject(wrappedValue: manager)
        appDelegate.sessionManager = manager
    }

    var body: some Scene {
        WindowGroup {
            RootView(sessionManager: sessionManager)
                .task {
                    await sessionManager.bootstrap()
                    await requestOptionalPushPermission()
                }
                .onOpenURL { url in
                    let authenticated: Bool
                    switch sessionManager.state {
                    case .parent, .tenantOps, .noActiveMemberships:
                        authenticated = true
                    default:
                        authenticated = false
                    }
                    sessionManager.deepLinkRouter.handle(url, isAuthenticated: authenticated)
                }
        }
    }

    private func requestOptionalPushPermission() async {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .badge, .sound])) ?? false
        let authenticated: Bool
        switch sessionManager.state {
        case .parent, .tenantOps, .noActiveMemberships:
            authenticated = true
        default:
            authenticated = false
        }
        await sessionManager.pushManager.updatePermissionStatus(
            granted ? .granted : .denied,
            isAuthenticated: authenticated
        )
        if granted {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    weak var sessionManager: SessionManager?

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        let manager = sessionManager
        Task { @MainActor in
            guard let manager else { return }
            let authenticated: Bool
            switch manager.state {
            case .parent, .tenantOps, .noActiveMemberships:
                authenticated = true
            default:
                authenticated = false
            }
            await manager.pushManager.onDeviceTokenReceived(hex, isAuthenticated: authenticated)
        }
    }
}
