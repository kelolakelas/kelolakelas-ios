import KelolaKelasCore
import SwiftUI

struct RootView: View {
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject private var deepLinkRouter: DeepLinkRouter

    init(sessionManager: SessionManager) {
        self.sessionManager = sessionManager
        self.deepLinkRouter = sessionManager.deepLinkRouter
    }

    var body: some View {
        Group {
            if case .resetPassword(let token) = deepLinkRouter.activeRoute {
                ResetPasswordView(sessionManager: sessionManager, token: token)
            } else {
                switch sessionManager.state {
                case .booting:
                    ProgressView("Memuat sesi KelolaKelas...")
                case .unauthenticated(let message):
                    AuthFlowView(sessionManager: sessionManager, initialBanner: message)
                case .bootstrapError(let message):
                    VStack(spacing: 16) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text(message)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        Button("Coba Lagi") {
                            Task { await sessionManager.bootstrap() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                case .parent(let user):
                    ParentShellView(sessionManager: sessionManager, user: user)
                case .tenantOps(let user, let memberships, let activeMembership, let membershipError):
                    TenantOpsShellView(
                        sessionManager: sessionManager,
                        user: user,
                        memberships: memberships,
                        activeMembership: activeMembership,
                        membershipError: membershipError
                    )
                case .noActiveMemberships(let user):
                    NoActiveMembershipView(sessionManager: sessionManager, user: user)
                }
            }
        }
    }
}
