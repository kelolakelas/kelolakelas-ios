import SwiftUI
import KelolaKelasCore

struct RootView: View {
    @ObservedObject var sessionManager: SessionManager
    @ObservedObject private var deepLinkRouter: DeepLinkRouter
    @State private var guestCatalogOpen = false
    @State private var guestInitialClassId: String?
    @State private var guestInitialTenantId: String?

    init(sessionManager: SessionManager) {
        self.sessionManager = sessionManager
        self.deepLinkRouter = sessionManager.deepLinkRouter
    }

    var body: some View {
        ZStack {
            contentView
        }
        .alert(
            "Ganti Lembaga?",
            isPresented: Binding(
                get: { sessionManager.pendingCrossTenantSwitch != nil },
                set: { if !$0 { sessionManager.dismissCrossTenantSwitch() } }
            )
        ) {
            Button("Ya, Beralih") {
                Task { await sessionManager.confirmCrossTenantSwitch() }
            }
            Button("Batal", role: .cancel) {
                sessionManager.dismissCrossTenantSwitch()
            }
        } message: {
            Text("Notifikasi ini berasal dari lembaga lain. Beralih ke lembaga tersebut untuk membuka detailnya?")
        }
    }

    @ViewBuilder
    private var contentView: some View {
        if case .resetPassword(let token) = deepLinkRouter.activeRoute {
            ResetPasswordView(token: token, sessionManager: sessionManager) {
                deepLinkRouter.clearActiveRoute()
            }
        } else if case .invitation(let token) = deepLinkRouter.activeRoute {
            InvitationView(token: token, sessionManager: sessionManager) {
                deepLinkRouter.clearActiveRoute()
            }
        } else if case .catalogClass(let classId) = deepLinkRouter.activeRoute, !sessionManager.isAuthenticated {
            GuestCatalogView(
                apiClient: sessionManager.apiClient,
                initialClassId: classId,
                initialTenantId: nil,
                onClose: { deepLinkRouter.clearActiveRoute() }
            )
        } else if case .tenantPublic(let tenantId) = deepLinkRouter.activeRoute, !sessionManager.isAuthenticated {
            GuestCatalogView(
                apiClient: sessionManager.apiClient,
                initialClassId: nil,
                initialTenantId: tenantId,
                onClose: { deepLinkRouter.clearActiveRoute() }
            )
        } else {
            switch sessionManager.state {
            case .booting:
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Memuat sesi KelolaKelas...")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            case .bootstrapError(let message):
                VStack(spacing: 16) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.largeTitle)
                        .foregroundStyle(.orange)
                    Text("Gagal Memuat Sesi")
                        .font(.headline)
                    Text(message)
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                    Button("Coba Lagi") {
                        Task { await sessionManager.bootstrap() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding()
            case .unauthenticated(let message):
                if guestCatalogOpen {
                    GuestCatalogView(
                        apiClient: sessionManager.apiClient,
                        initialClassId: guestInitialClassId,
                        initialTenantId: guestInitialTenantId,
                        onClose: {
                            guestCatalogOpen = false
                            guestInitialClassId = nil
                            guestInitialTenantId = nil
                        }
                    )
                } else {
                    AuthFlowView(
                        sessionManager: sessionManager,
                        initialMessage: message,
                        onOpenCatalog: {
                            guestInitialClassId = nil
                            guestInitialTenantId = nil
                            guestCatalogOpen = true
                        }
                    )
                }
            case .parent(let user):
                ParentFeatureShellView(user: user, sessionManager: sessionManager)
            case .tenantOps(let user, let memberships, let activeMembership, let membershipError):
                TenantOpsFeatureShellView(
                    user: user,
                    memberships: memberships,
                    activeMembership: activeMembership,
                    membershipError: membershipError,
                    sessionManager: sessionManager
                )
            case .platformAdminWebOnly(let user):
                PlatformAdminWebOnlyView(user: user, sessionManager: sessionManager)
            case .noActiveMemberships(let user):
                NoActiveMembershipView(user: user, sessionManager: sessionManager)
            }
        }
    }
}
