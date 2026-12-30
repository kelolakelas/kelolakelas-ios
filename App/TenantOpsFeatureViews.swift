import KelolaKelasCore
import SafariServices
import SwiftUI

struct TenantOpsFeatureShellView: View {
    @ObservedObject var sessionManager: SessionManager
    let user: AuthMeResponse
    let memberships: [TenantMembershipChoice]
    let activeMembership: OwnMembershipResponse?
    let membershipError: String?

    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var sessionsController: TeacherSessionsController
    @StateObject private var reportsController: TeacherReportsController
    @StateObject private var requestsController: TenantScheduleRequestsController
    @StateObject private var chatController: ChatController
    @State private var wsManager: ChatWebSocketManager?
    @State private var showingTenantSwitcher = false
    @State private var safariURL: URL?

    private var gate: PermissionGate {
        PermissionGate.from(activeMembership)
    }

    init(
        sessionManager: SessionManager,
        user: AuthMeResponse,
        memberships: [TenantMembershipChoice],
        activeMembership: OwnMembershipResponse?,
        membershipError: String?
    ) {
        self.sessionManager = sessionManager
        self.user = user
        self.memberships = memberships
        self.activeMembership = activeMembership
        self.membershipError = membershipError
        _sessionsController = StateObject(wrappedValue: TeacherSessionsController(api: sessionManager.apiClient))
        _reportsController = StateObject(wrappedValue: TeacherReportsController(api: sessionManager.apiClient))
        _requestsController = StateObject(wrappedValue: TenantScheduleRequestsController(api: sessionManager.apiClient))
        _chatController = StateObject(wrappedValue: ChatController(api: sessionManager.apiClient))
    }

    var body: some View {
        TabView {
            if gate.canViewSessions {
                TeacherSessionsTabView(controller: sessionsController, gate: gate)
                    .tabItem { Label("Sesi", systemImage: "calendar") }
            }
            if gate.canViewReports {
                TeacherReportsTabView(controller: reportsController, gate: gate)
                    .tabItem { Label("Rapor", systemImage: "doc.text") }
            }
            if gate.canViewScheduleRequests {
                TenantScheduleRequestsTabView(controller: requestsController, gate: gate)
                    .badge(requestsController.pendingBadgeText)
                    .tabItem { Label("Privat", systemImage: "checklist") }
            }
            if gate.canManageChat {
                TenantChatTabView(chatController: chatController)
                    .badge(chatController.totalUnreadCount)
                    .tabItem { Label("Chat", systemImage: "bubble.left.and.bubble.right") }
            }
            TenantMoreTabView(
                sessionManager: sessionManager,
                user: user,
                memberships: memberships,
                activeMembership: activeMembership,
                membershipError: membershipError,
                onSwitchTenant: { showingTenantSwitcher = true },
                onOpenWeb: { safariURL = $0 }
            )
            .tabItem { Label("Web & Akun", systemImage: "square.grid.2x2") }
        }
        .sheet(isPresented: $showingTenantSwitcher) {
            TenantSwitcherSheet(
                sessionManager: sessionManager,
                memberships: memberships,
                currentTenantId: user.tenantId
            )
        }
        .sheet(
            isPresented: Binding(
                get: { safariURL != nil },
                set: { if !$0 { safariURL = nil } }
            )
        ) {
            if let safariURL {
                SafariWebView(url: safariURL)
            }
        }
        .task(id: user.tenantId) {
            let chat = chatController
            let manager = ChatWebSocketManager(
                apiBaseURL: sessionManager.apiClient.configuration.apiBaseURL,
                mintTicket: { [api = sessionManager.apiClient] in
                    try await api.mintChatWsTicket().ticket
                },
                restCatchUp: { await chat.catchUpActiveConversation() },
                onEvent: { event in
                    Task { @MainActor in chat.applyWsEvent(event) }
                }
            )
            wsManager = manager
            sessionManager.registerTenantTeardown {
                Task { await manager.teardown() }
                sessionsController.clear()
                reportsController.clear()
                requestsController.clear()
                chatController.clear()
            }
            if gate.canViewSessions { await sessionsController.loadMySessions(gate: gate) }
            if gate.canViewReports { await reportsController.loadReports(gate: gate) }
            if gate.canViewScheduleRequests { await requestsController.loadRequests(gate: gate) }
            if gate.canManageChat {
                await chatController.loadInbox()
                if scenePhase == .active { await manager.onForeground() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard let wsManager, gate.canManageChat else { return }
            Task {
                if phase == .active {
                    await wsManager.onForeground()
                } else {
                    await wsManager.onBackground()
                }
            }
        }
    }
}

private struct TeacherSessionsTabView: View {
    @ObservedObject var controller: TeacherSessionsController
    let gate: PermissionGate

    var body: some View {
        NavigationStack {
            if let active = controller.activeSession {
                List {
                    if let msg = controller.feedbackMessage {
                        Section { Text(msg).foregroundStyle(.blue) }
                    }
                    if let err = controller.errorMessage {
                        Section { Text(err).foregroundStyle(.red) }
                    }
                    if gate.canRecordAttendance {
                        Section {
                            Button("Tandai Semua Hadir") { controller.markAllPresent() }
                        }
                    }
                    Section("Peserta") {
                        ForEach(controller.attendees) { attendee in
                            let current = controller.draftStatuses[attendee.enrollmentId] ?? "present"
                            VStack(alignment: .leading, spacing: 6) {
                                Text(attendee.fullName).font(.headline)
                                Picker("Status", selection: Binding(
                                    get: { current },
                                    set: { controller.setDraftStatus(enrollmentId: attendee.enrollmentId, status: $0) }
                                )) {
                                    Text("Hadir").tag("present")
                                    Text("Izin").tag("late")
                                    Text("Sakit").tag("excused")
                                    Text("Alpha").tag("absent")
                                }
                                .pickerStyle(.segmented)
                            }
                        }
                    }
                    if gate.canRecordAttendance {
                        Section {
                            Button("Simpan Absensi") {
                                Task { _ = await controller.submitBulkAttendance(gate: gate) }
                            }
                        }
                    }
                }
                .navigationTitle(active.classInfo?.name ?? "Absensi")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Kembali") { controller.closeActiveSession() }
                    }
                }
            } else {
                List {
                    if gate.missingMemberReadForSubstitute {
                        Section {
                            Text("Aksi guru pengganti membutuhkan izin tambahan member:read.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    ForEach(controller.sessions) { session in
                        Button {
                            Task { await controller.openSession(session, gate: gate) }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(session.classInfo?.name ?? "Sesi").font(.headline)
                                Text("\(session.sessionDate) • \(session.startTime)–\(session.endTime) WIB (\(session.status))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .navigationTitle("Sesi Saya")
            }
        }
    }
}

private struct TeacherReportsTabView: View {
    @ObservedObject var controller: TeacherReportsController
    let gate: PermissionGate

    var body: some View {
        NavigationStack {
            List(controller.reports) { report in
                VStack(alignment: .leading, spacing: 4) {
                    Text(report.title).font(.headline)
                    if let notes = report.evaluationNotes {
                        Text(notes).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Rapor")
        }
    }
}

private struct TenantScheduleRequestsTabView: View {
    @ObservedObject var controller: TenantScheduleRequestsController
    let gate: PermissionGate

    var body: some View {
        NavigationStack {
            if let req = controller.activeRequest {
                List {
                    if let msg = controller.feedbackMessage {
                        Section { Text(msg).foregroundStyle(.blue) }
                    }
                    if let err = controller.errorMessage {
                        Section { Text(err).foregroundStyle(.red) }
                    }
                    Section("Usulan Slot (maks: \(req.privateSlotLimit.map(String.init) ?? "bebas"))") {
                        ForEach(Array(req.slots.enumerated()), id: \.offset) { idx, slot in
                            Button {
                                controller.toggleSlotSelection(idx)
                            } label: {
                                HStack {
                                    let selected = controller.selectedSlotIndexes.contains(idx)
                                    Image(systemName: selected
                                        ? (controller.isSingleChoiceMode ? "largecircle.fill.circle" : "checkmark.square.fill")
                                        : (controller.isSingleChoiceMode ? "circle" : "square")
                                    )
                                    Text("Hari \(slot.dayOfWeek) • \(slot.startTime)–\(slot.endTime) WIB")
                                }
                            }
                        }
                    }
                    if gate.canDecideScheduleRequests && req.status.lowercased() == "pending" {
                        Section {
                            Button("Setujui Slot Terpilih") {
                                Task { _ = await controller.approveActiveRequest(gate: gate) }
                            }
                            .disabled(!controller.canSubmitApproval)
                            Button("Tolak Permintaan", role: .destructive) {
                                Task { _ = await controller.rejectActiveRequest(reason: "Jadwal penuh", recommendedSlots: nil, gate: gate) }
                            }
                        }
                    }
                    if gate.canSendPaymentLink {
                        Section {
                            Button("Kirim Tautan Pembayaran") {
                                Task { _ = await controller.sendPaymentLink(requestId: req.id, gate: gate) }
                            }
                            .disabled(controller.sendingPaymentLinkIds.contains(req.id))
                        }
                    }
                }
                .navigationTitle("Detail Privat")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Daftar") { controller.closeActiveRequest() }
                    }
                }
            } else {
                List(controller.requests) { item in
                    Button {
                        controller.openRequest(item)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(item.status.uppercased()) • \(item.slots.count) usulan slot").font(.headline)
                            Text(item.note ?? "Tanpa catatan").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .navigationTitle("Privat")
            }
        }
    }
}

private struct TenantChatTabView: View {
    @ObservedObject var chatController: ChatController

    var body: some View {
        NavigationStack {
            List(chatController.conversations) { conv in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(conv.kind) (\(conv.unreadCount) belum dibaca)").font(.headline)
                    Text(conv.lastMessage?.body ?? "Belum ada pesan")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Chat")
        }
    }
}

private struct TenantMoreTabView: View {
    @ObservedObject var sessionManager: SessionManager
    let user: AuthMeResponse
    let memberships: [TenantMembershipChoice]
    let activeMembership: OwnMembershipResponse?
    let membershipError: String?
    let onSwitchTenant: () -> Void
    let onOpenWeb: (URL) -> Void

    var body: some View {
        NavigationStack {
            Form {
                if let membershipError {
                    Section {
                        Text(membershipError).font(.footnote).foregroundStyle(.orange)
                        Button("Muat Ulang Hak Akses") {
                            Task { await sessionManager.retryMembershipLoad() }
                        }
                    }
                }
                Section("Akun") {
                    LabeledContent("Nama", value: user.fullName)
                    LabeledContent("Peran", value: activeMembership?.roleName ?? "Menunggu verifikasi izin")
                    if memberships.count > 1 {
                        Button("Ganti Organisasi", action: onSwitchTenant)
                    }
                }
                Section("Operasional Berat (Web Dashboard)") {
                    let base = sessionManager.apiClient.configuration.webBaseURL
                    Button("Class Wizard & Jadwal Massal") {
                        onOpenWeb(base.appendingPathComponent("dashboard/tenant/classes"))
                    }
                    Button("Manajemen Anggota & RBAC") {
                        onOpenWeb(base.appendingPathComponent("dashboard/tenant/members"))
                    }
                    Button("Voucher & Keuangan / Refund / Penarikan") {
                        onOpenWeb(base.appendingPathComponent("dashboard/tenant/finance"))
                    }
                }
                Section {
                    Button("Keluar dari Perangkat Ini", role: .destructive) {
                        Task { await sessionManager.logout(allDevices: false) }
                    }
                    Button("Keluar dari Semua Perangkat", role: .destructive) {
                        Task { await sessionManager.logout(allDevices: true) }
                    }
                }
            }
            .navigationTitle("Web & Akun")
        }
    }
}

private struct SafariWebView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}
