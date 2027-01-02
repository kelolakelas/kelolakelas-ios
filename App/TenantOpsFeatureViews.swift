import SwiftUI
import KelolaKelasCore

private enum TenantTab: Hashable {
    case overview, sessions, requests, chat, manage
}

struct TenantOpsFeatureShellView: View {
    let user: AuthMeResponse
    let memberships: [TenantMembershipChoice]
    let activeMembership: OwnMembershipResponse?
    let membershipError: String?
    @ObservedObject var sessionManager: SessionManager

    @StateObject private var overviewController: TenantOverviewController
    @StateObject private var sessionsController: TeacherSessionsController
    @StateObject private var reportsController: TeacherReportsController
    @StateObject private var requestsController: TenantScheduleRequestsController
    @StateObject private var classesController: TenantClassesController
    @StateObject private var enrollmentsController: TenantEnrollmentsController
    @StateObject private var vouchersController: TenantVouchersController
    @StateObject private var transactionsController: TenantTransactionsController
    @StateObject private var financeController: TenantFinanceController
    @StateObject private var membersController: TenantMembersController
    @StateObject private var rolesController: TenantRolesController
    @StateObject private var settingsController: TenantSettingsController
    @StateObject private var chatController: ChatController

    @State private var selectedTab: TenantTab = .overview
    @State private var wsManager: ChatWebSocketManager?
    @State private var teardownId: UUID?
    @State private var showSwitcher = false
    @Environment(\.scenePhase) private var scenePhase

    private var gate: PermissionGate { PermissionGate.from(activeMembership) }
    private var isCreator: Bool { PermissionGate.isCreatorRole(activeMembership) }

    init(
        user: AuthMeResponse,
        memberships: [TenantMembershipChoice],
        activeMembership: OwnMembershipResponse?,
        membershipError: String?,
        sessionManager: SessionManager
    ) {
        self.user = user
        self.memberships = memberships
        self.activeMembership = activeMembership
        self.membershipError = membershipError
        self.sessionManager = sessionManager
        let api = sessionManager.apiClient
        _overviewController = StateObject(wrappedValue: TenantOverviewController(api: api))
        _sessionsController = StateObject(wrappedValue: TeacherSessionsController(api: api))
        _reportsController = StateObject(wrappedValue: TeacherReportsController(api: api))
        _requestsController = StateObject(wrappedValue: TenantScheduleRequestsController(api: api))
        _classesController = StateObject(wrappedValue: TenantClassesController(api: api))
        _enrollmentsController = StateObject(wrappedValue: TenantEnrollmentsController(api: api))
        _vouchersController = StateObject(wrappedValue: TenantVouchersController(api: api))
        _transactionsController = StateObject(wrappedValue: TenantTransactionsController(api: api))
        _financeController = StateObject(wrappedValue: TenantFinanceController(api: api))
        _membersController = StateObject(wrappedValue: TenantMembersController(api: api))
        _rolesController = StateObject(wrappedValue: TenantRolesController(api: api))
        _settingsController = StateObject(wrappedValue: TenantSettingsController(api: api))
        _chatController = StateObject(wrappedValue: ChatController(api: api))
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                TenantOverviewTabView(
                    user: user,
                    activeMembership: activeMembership,
                    membershipError: membershipError,
                    controller: overviewController,
                    gate: gate,
                    onRetryMembership: { Task { await sessionManager.retryMembershipLoad() } }
                )
            }
            .tabItem { Label("Beranda", systemImage: "house") }
            .tag(TenantTab.overview)

            if gate.canViewSessions {
                NavigationStack {
                    TeacherSessionsTabView(controller: sessionsController, gate: gate)
                }
                .tabItem { Label("Sesi", systemImage: "calendar") }
                .tag(TenantTab.sessions)
            }

            if gate.canViewScheduleRequests {
                NavigationStack {
                    TenantScheduleRequestsTabView(
                        controller: requestsController,
                        gate: gate,
                        onOpenChat: { reqId in
                            selectedTab = .chat
                            Task { _ = await chatController.createOrOpenConversation(kind: "schedule_request", subjectId: reqId) }
                        }
                    )
                }
                .tabItem { Label("Usulan", systemImage: "tray.full") }
                .badge(requestsController.pendingBadgeText)
                .tag(TenantTab.requests)
            }

            if gate.canManageChat {
                NavigationStack {
                    ChatInboxView(
                        controller: chatController,
                        currentUserId: user.userId,
                        isTenant: true,
                        onCreateStaffChat: {
                            Task { _ = await chatController.createOrOpenConversation(kind: "staff") }
                        }
                    )
                }
                .tabItem { Label("Chat", systemImage: "bubble.left.and.bubble.right") }
                .badge(chatController.unreadBadgeText)
                .tag(TenantTab.chat)
            }

            NavigationStack {
                List {
                    Section("Akun & Lembaga") {
                        LabeledContent("Nama", value: user.fullName)
                        LabeledContent("Role", value: activeMembership?.roleName ?? "-")
                        if memberships.count > 1 {
                            Button("Ganti Lembaga Aktif (\(memberships.count))") { showSwitcher = true }
                        }
                    }

                    Section("Modul Pengelolaan") {
                        if gate.canViewReports {
                            NavigationLink("Laporan Evaluasi") {
                                TenantReportsView(
                                    controller: reportsController,
                                    gate: gate,
                                    onOpenChat: { reportId in
                                        selectedTab = .chat
                                        Task { _ = await chatController.createOrOpenConversation(kind: "report", subjectId: reportId) }
                                    }
                                )
                            }
                        }
                        if gate.canViewClasses {
                            NavigationLink("Kelas, Kategori & Jadwal") {
                                TenantClassesView(controller: classesController, gate: gate)
                            }
                        }
                        if gate.canViewEnrollments {
                            NavigationLink("Daftar Pendaftaran") {
                                TenantEnrollmentsView(controller: enrollmentsController, gate: gate)
                            }
                        }
                        if gate.canViewVouchers {
                            NavigationLink("Voucher Diskon") {
                                TenantVouchersView(controller: vouchersController, gate: gate)
                            }
                        }
                        if gate.canViewBilling {
                            NavigationLink("Transaksi, Refund & CSV") {
                                TenantTransactionsView(controller: transactionsController, gate: gate)
                            }
                            NavigationLink("Keuangan & Penarikan") {
                                TenantFinanceView(controller: financeController, gate: gate)
                            }
                        }
                        if gate.canViewMembers {
                            NavigationLink("Anggota, Undangan & Owner") {
                                TenantMembersView(
                                    controller: membersController,
                                    gate: gate,
                                    isCreator: isCreator,
                                    currentMemberId: activeMembership?.memberId
                                )
                            }
                        }
                        if gate.canViewRoles {
                            NavigationLink("Role & Hak Akses") {
                                TenantRolesView(controller: rolesController, gate: gate)
                            }
                        }
                        if gate.canViewSettings {
                            NavigationLink("Pengaturan & Lokasi") {
                                TenantSettingsView(controller: settingsController, gate: gate)
                            }
                        }
                    }

                    Section("Sesi") {
                        Button("Keluar (Perangkat Ini)", role: .destructive) {
                            Task { await sessionManager.logout(allDevices: false) }
                        }
                        Button("Keluar dari Semua Perangkat", role: .destructive) {
                            Task { await sessionManager.logout(allDevices: true) }
                        }
                    }
                }
                .navigationTitle("Kelola")
            }
            .tabItem { Label("Kelola", systemImage: "square.grid.2x2") }
            .tag(TenantTab.manage)
        }
        .sheet(isPresented: $showSwitcher) {
            TenantSwitcherSheet(
                memberships: memberships,
                currentTenantId: user.tenantId
            ) { choice in
                Task { await sessionManager.switchTenant(to: choice.tenantId) }
            }
        }
        .task(id: user.tenantId) {
            let api = sessionManager.apiClient
            let manager = ChatWebSocketManager(
                apiBaseURL: api.configuration.apiBaseURL,
                mintTicket: { try await api.mintChatWsTicket().ticket },
                restCatchUp: { [weak chatController] in await chatController?.catchUpActiveConversation() },
                onEvent: { [weak chatController] event in
                    Task { @MainActor in chatController?.applyWsEvent(event) }
                }
            )
            wsManager = manager
            if let old = teardownId { sessionManager.unregisterTenantTeardown(old) }
            teardownId = sessionManager.registerTenantTeardown {
                Task { await manager.teardown() }
                overviewController.clear()
                sessionsController.clear()
                reportsController.clear()
                requestsController.clear()
                classesController.clear()
                enrollmentsController.clear()
                vouchersController.clear()
                transactionsController.clear()
                financeController.clear()
                membersController.clear()
                rolesController.clear()
                settingsController.clear()
                chatController.clear()
            }
            await overviewController.load(gate: gate)
            if gate.canViewSessions { await sessionsController.loadMySessions(gate: gate) }
            if gate.canViewScheduleRequests { await requestsController.loadRequests(gate: gate) }
            if gate.canManageChat {
                await chatController.loadInbox(page: 1)
                await manager.onForeground()
            }
            consumePushTarget()
        }
        .onDisappear {
            if let id = teardownId {
                sessionManager.unregisterTenantTeardown(id)
                teardownId = nil
            }
            let manager = wsManager
            Task { await manager?.teardown() }
        }
        .onChange(of: scenePhase) { _, phase in
            let manager = wsManager
            Task {
                if phase == .active, gate.canManageChat { await manager?.onForeground() }
                else if phase == .background { await manager?.onBackground() }
            }
        }
        .onChange(of: sessionManager.pendingPushTarget) { _, _ in consumePushTarget() }
    }

    private func consumePushTarget() {
        guard let target = sessionManager.consumePendingPushTarget() else { return }
        switch target {
        case .chatConversation(let convId, _):
            selectedTab = .chat
            Task { await chatController.openConversation(convId) }
        case .scheduleRequestDetail:
            selectedTab = .requests
            Task { await requestsController.loadRequests(gate: gate) }
        default:
            break
        }
    }
}

private struct TenantOverviewTabView: View {
    let user: AuthMeResponse
    let activeMembership: OwnMembershipResponse?
    let membershipError: String?
    @ObservedObject var controller: TenantOverviewController
    let gate: PermissionGate
    let onRetryMembership: () -> Void

    var body: some View {
        List {
            Section {
                Text("Selamat datang kembali, \(activeMembership?.roleName ?? user.fullName)")
                    .font(.headline)
            }
            if let membershipError {
                Section {
                    FeedbackBanner(message: membershipError, isError: true)
                    Button("Muat Ulang Hak Akses", action: onRetryMembership)
                }
            }
            Section("Ringkasan") {
                if let count = controller.memberCount { LabeledContent("Anggota Aktif", value: "\(count)") }
                if let count = controller.roleCount { LabeledContent("Role", value: "\(count)") }
                if let count = controller.pendingInvitationCount { LabeledContent("Undangan Aktif", value: "\(count)") }
            }
            if gate.canViewBilling {
                Section("Penjualan 30 Hari Terakhir") {
                    if let err = controller.salesSummaryError {
                        FeedbackBanner(message: err, isError: true)
                    } else if let totals = controller.salesSummary?.totals, !totals.isEmpty {
                        ForEach(Array(totals.enumerated()), id: \.offset) { _, t in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(t.transactionCount) transaksi")
                                Text("Kotor: \(KelolaKelasFormatters.formatRupiah(t.grossAmount))").font(.footnote)
                                Text("Bersih: \(KelolaKelasFormatters.formatRupiah(t.netAmount))").font(.headline)
                            }
                        }
                    } else {
                        Text("Belum ada transaksi lunas.").foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Ringkasan")
        .refreshable { await controller.load(gate: gate) }
    }
}

private struct TeacherSessionsTabView: View {
    @ObservedObject var controller: TeacherSessionsController
    let gate: PermissionGate

    @State private var showReschedule = false
    @State private var showSubstitute = false

    var body: some View {
        Group {
            if let session = controller.activeSession {
                List {
                    if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
                    if let msg = controller.feedbackMessage { FeedbackBanner(message: msg, isError: false) }

                    Section("Info Sesi") {
                        Text(session.classInfo?.name ?? "Sesi Kelas").font(.headline)
                        Text("\(session.sessionDate.prefix(10)) • \(session.startTime.prefix(5))–\(session.endTime.prefix(5))")
                        if gate.canEditSession(session) {
                            HStack {
                                Button("Reschedule") { showReschedule = true }
                                Button("Tutor Pengganti") { showSubstitute = true }
                            }
                            .buttonStyle(.bordered)
                        } else if gate.missingMemberReadForSubstitute {
                            Text("Tutor pengganti membutuhkan izin member:read.").font(.caption).foregroundStyle(.secondary)
                        }
                    }

                    Section("Absensi Siswa") {
                        if gate.canRecordAttendance {
                            Button("Tandai Semua Hadir") { controller.markAllPresent() }
                        }
                        ForEach(controller.attendees, id: \.enrollmentId) { att in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(att.fullName).font(.subheadline.bold())
                                // Fixed labels: late = Terlambat, excused = Izin
                                Picker("Status", selection: Binding(
                                    get: { controller.draftStatuses[att.enrollmentId] ?? "present" },
                                    set: { controller.setDraftStatus(enrollmentId: att.enrollmentId, status: $0) }
                                )) {
                                    Text("Hadir").tag("present")
                                    Text("Terlambat").tag("late")
                                    Text("Izin").tag("excused")
                                    Text("Alpa").tag("absent")
                                }
                                .pickerStyle(.segmented)
                            }
                        }
                        if gate.canRecordAttendance && !controller.attendees.isEmpty {
                            Button("Simpan Absensi") {
                                Task { _ = await controller.submitBulkAttendance(gate: gate) }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
                .navigationTitle("Detail Sesi")
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Kembali") { controller.closeActiveSession() }
                    }
                }
                .sheet(isPresented: $showReschedule) {
                    RescheduleSheet(session: session) { req in
                        Task { _ = await controller.reschedule(session: session, request: req, gate: gate) }
                    }
                }
                .sheet(isPresented: $showSubstitute) {
                    SubstituteTutorSheet(tutors: controller.tutors) { tutorId in
                        Task { _ = await controller.assignSubstitute(session: session, tutorId: tutorId, gate: gate) }
                    }
                }
            } else {
                List {
                    Picker("Rentang", selection: Binding(
                        get: { controller.dateFilter },
                        set: { f in Task { await controller.loadMySessions(gate: gate, filter: f) } }
                    )) {
                        ForEach(SessionDateFilter.allCases) { f in Text(f.label).tag(f) }
                    }
                    .pickerStyle(.segmented)

                    if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
                    if controller.sessions.isEmpty && !controller.isLoading {
                        EmptyStateCard(title: "Belum ada sesi pada rentang ini")
                    } else {
                        ForEach(controller.sessions) { s in
                            Button {
                                Task { await controller.openSession(s, gate: gate) }
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(s.classInfo?.name ?? "Sesi Kelas").font(.headline).foregroundStyle(.primary)
                                    Text("\(s.sessionDate.prefix(10)) • \(s.startTime.prefix(5))–\(s.endTime.prefix(5))").font(.caption).foregroundStyle(.secondary)
                                    StatusBadge(s.status, tone: statusTone(for: s.status))
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Sesi Mengajar")
                .refreshable { await controller.loadMySessions(gate: gate) }
            }
        }
    }
}

private struct RescheduleSheet: View {
    let session: SessionDTO
    let onSave: (RescheduleSessionRequest) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var newDate = ""
    @State private var startTime = ""
    @State private var endTime = ""
    @State private var reason = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Tanggal Baru (YYYY-MM-DD)", text: $newDate)
                TextField("Mulai (HH:MM:SS)", text: $startTime)
                TextField("Selesai (HH:MM:SS)", text: $endTime)
                TextField("Alasan (opsional)", text: $reason)
            }
            .navigationTitle("Reschedule Sesi")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        onSave(
                            RescheduleSessionRequest(
                                newDate: newDate,
                                newStartTime: normalizeTime(startTime) ?? session.startTime,
                                newEndTime: normalizeTime(endTime) ?? session.endTime,
                                reason: reason.isEmpty ? nil : reason
                            )
                        )
                        dismiss()
                    }
                }
            }
            .onAppear {
                newDate = String(session.sessionDate.prefix(10))
                startTime = session.startTime
                endTime = session.endTime
            }
        }
    }
}

private struct SubstituteTutorSheet: View {
    let tutors: [TutorOptionDTO]
    let onSelect: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTutorId = ""

    var body: some View {
        NavigationStack {
            List(tutors, id: \.id) { tutor in
                Button {
                    selectedTutorId = tutor.id
                } label: {
                    HStack {
                        Text(tutor.fullName).foregroundStyle(.primary)
                        Spacer()
                        if selectedTutorId == tutor.id { Image(systemName: "checkmark") }
                    }
                }
            }
            .navigationTitle("Tutor Pengganti")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tetapkan") { onSelect(selectedTutorId); dismiss() }
                        .disabled(selectedTutorId.isEmpty)
                }
            }
            .onAppear { selectedTutorId = tutors.first?.id ?? "" }
        }
    }
}

private struct TenantScheduleRequestsTabView: View {
    @ObservedObject var controller: TenantScheduleRequestsController
    let gate: PermissionGate
    let onOpenChat: (String) -> Void

    @State private var showRejectSheet = false

    var body: some View {
        Group {
            if let req = controller.activeRequest {
                List {
                    if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
                    if let msg = controller.feedbackMessage { FeedbackBanner(message: msg, isError: false) }
                    Section("Slot Usulan (Batas: \(req.privateSlotLimit.map(String.init) ?? "Bebas"))") {
                        ForEach(Array(req.slots.enumerated()), id: \.offset) { idx, slot in
                            let selected = controller.selectedSlotIndexes.contains(idx)
                            Button {
                                controller.toggleSlotSelection(idx)
                            } label: {
                                HStack {
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    Text("\(dayOfWeekLabel(slot.dayOfWeek)) • \(slot.startTime.prefix(5))–\(slot.endTime.prefix(5))")
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                    }
                    Section {
                        if gate.canDecideScheduleRequests && req.status.lowercased() == "pending" {
                            Button("Setujui Slot Terpilih") {
                                Task { _ = await controller.approveActiveRequest(gate: gate) }
                            }
                            .disabled(!controller.canSubmitApproval || controller.isLoading)
                            Button("Tolak dengan Alasan...", role: .destructive) {
                                showRejectSheet = true
                            }
                        }
                        if gate.canSendPaymentLink && req.status.lowercased() == "approved" {
                            Button("Kirim Tautan Pembayaran ke Chat") {
                                Task { _ = await controller.sendPaymentLink(requestId: req.id, gate: gate) }
                            }
                            .disabled(controller.sendingPaymentLinkIds.contains(req.id))
                        }
                        if gate.canManageChat {
                            Button("Buka Chat Permintaan") { onOpenChat(req.id) }
                        }
                    }
                }
                .navigationTitle("Detail Usulan")
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Kembali") { controller.closeActiveRequest() }
                    }
                }
                .sheet(isPresented: $showRejectSheet) {
                    RejectScheduleRequestSheet { reason, rec in
                        Task { _ = await controller.rejectActiveRequest(reason: reason, recommendedSlots: rec, gate: gate) }
                    }
                }
            } else {
                List {
                    Picker("Status", selection: Binding(
                        get: { controller.statusFilter },
                        set: { s in Task { await controller.loadRequests(gate: gate, statusFilter: s) } }
                    )) {
                        ForEach(TenantScheduleRequestsController.statusFilters, id: \.self) { s in
                            Text(s.capitalized).tag(s)
                        }
                    }
                    if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
                    if controller.requests.isEmpty && !controller.isLoading {
                        EmptyStateCard(title: "Tidak ada permintaan jadwal")
                    } else {
                        ForEach(controller.requests) { req in
                            Button {
                                controller.openRequest(req)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text("Usulan #\(req.id.prefix(6))").font(.headline).foregroundStyle(.primary)
                                        Spacer()
                                        StatusBadge(req.status, tone: statusTone(for: req.status))
                                    }
                                    Text("\(req.slots.count) slot • \(req.billingCycle) • \(req.paymentMethod)").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Usulan Jadwal")
                .refreshable { await controller.loadRequests(gate: gate) }
            }
        }
    }
}

private struct RejectScheduleRequestSheet: View {
    let onSubmit: (String?, [ScheduleSlotDTO]?) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var reason = ""
    @State private var dayOfWeek = 1
    @State private var startTime = "16:00:00"
    @State private var endTime = "17:00:00"
    @State private var recommended: [ScheduleSlotDTO] = []

    var body: some View {
        NavigationStack {
            Form {
                TextField("Alasan penolakan (opsional)", text: $reason, axis: .vertical).lineLimit(2...4)
                Section("Rekomendasi Slot Alternatif (opsional)") {
                    Picker("Hari", selection: $dayOfWeek) {
                        ForEach(1...7, id: \.self) { d in Text(dayOfWeekLabel(d)).tag(d) }
                    }
                    TextField("Mulai (HH:MM:SS)", text: $startTime)
                    TextField("Selesai (HH:MM:SS)", text: $endTime)
                    Button("Tambah Rekomendasi") {
                        if let s = normalizeTime(startTime), let e = normalizeTime(endTime), e > s {
                            recommended.append(ScheduleSlotDTO(dayOfWeek: dayOfWeek, startTime: s, endTime: e))
                        }
                    }
                    ForEach(Array(recommended.enumerated()), id: \.offset) { idx, s in
                        HStack {
                            Text("\(dayOfWeekLabel(s.dayOfWeek)) \(s.startTime.prefix(5))–\(s.endTime.prefix(5))")
                            Spacer()
                            Button(role: .destructive) { recommended.remove(at: idx) } label: { Image(systemName: "trash") }
                        }
                    }
                }
            }
            .navigationTitle("Tolak Usulan")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tolak") {
                        onSubmit(reason.isEmpty ? nil : reason, recommended.isEmpty ? nil : recommended)
                        dismiss()
                    }
                }
            }
        }
    }
}
