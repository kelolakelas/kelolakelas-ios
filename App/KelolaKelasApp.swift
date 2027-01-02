import SwiftUI
import UIKit
import UserNotifications
import KelolaKelasCore

@main
struct KelolaKelasApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var sessionManager: SessionManager

    init() {
        let info = Bundle.main.infoDictionary
        let apiURLString = info?["API_BASE_URL"] as? String
        let webURLString = info?["WEB_BASE_URL"] as? String
        let config = AppEnvironment.from(apiBaseURLString: apiURLString, webBaseURLString: webURLString)
        let tokenStore = KeychainTokenStore()
        let cacheStore = FileLocalCacheStore()
        let apiClient = APIClient(configuration: config, tokenStore: tokenStore)
        let manager = SessionManager(apiClient: apiClient, cacheStore: cacheStore)
        _sessionManager = StateObject(wrappedValue: manager)
    }

    var body: some Scene {
        WindowGroup {
            RootView(sessionManager: sessionManager)
                .task {
                    appDelegate.sessionManager = sessionManager
                    await sessionManager.bootstrap()
                }
                .onChange(of: sessionManager.state) { _, newState in
                    switch newState {
                    case .parent, .tenantOps:
                        Task { await requestPushPermissionIfNeeded(sessionManager: sessionManager) }
                    default:
                        break
                    }
                }
                .onOpenURL { url in
                    sessionManager.deepLinkRouter.handle(url, isAuthenticated: sessionManager.isAuthenticated)
                }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    guard let url = activity.webpageURL else { return }
                    sessionManager.deepLinkRouter.handle(url, isAuthenticated: sessionManager.isAuthenticated)
                }
        }
    }

    @MainActor
    private func requestPushPermissionIfNeeded(sessionManager: SessionManager) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            let granted = (try? await center.requestAuthorization(options: [.alert, .badge, .sound])) ?? false
            await sessionManager.pushManager.updatePermissionStatus(
                granted ? .granted : .denied,
                isAuthenticated: sessionManager.isAuthenticated
            )
            if granted {
                UIApplication.shared.registerForRemoteNotifications()
            }
        case .authorized, .provisional, .ephemeral:
            await sessionManager.pushManager.updatePermissionStatus(.granted, isAuthenticated: sessionManager.isAuthenticated)
            UIApplication.shared.registerForRemoteNotifications()
        case .denied:
            await sessionManager.pushManager.updatePermissionStatus(.denied, isAuthenticated: sessionManager.isAuthenticated)
        @unknown default:
            break
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    weak var sessionManager: SessionManager?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        let hexToken = deviceToken.map { String(format: "%02x", $0) }.joined()
        let manager = sessionManager
        Task { @MainActor in
            guard let manager else { return }
            await manager.pushManager.onDeviceTokenReceived(hexToken, isAuthenticated: manager.isAuthenticated)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .badge]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        var stringPayload: [String: String] = [:]
        for (k, v) in userInfo {
            if let key = k as? String, let val = v as? String {
                stringPayload[key] = val
            }
        }
        guard !stringPayload.isEmpty else { return }
        let payload = stringPayload
        await MainActor.run {
            self.sessionManager?.handlePushPayload(payload)
        }
    }
}
