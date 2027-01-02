import SwiftUI
import AuthenticationServices
import CoreImage.CIFilterBuiltins
import SafariServices
import UIKit
import KelolaKelasCore

private enum ParentTab: Hashable {
    case catalog, progress, billing, chat, account
}

struct SafariWebView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

@MainActor
private final class AuthPresentationAnchor: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = AuthPresentationAnchor()
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let active = scenes.first(where: { $0.activationState == .foregroundActive }),
           let window = active.windows.first(where: \.isKeyWindow) ?? active.windows.first {
            return window
        }
        if let scene = scenes.first {
            return ASPresentationAnchor(windowScene: scene)
        }
        fatalError("No active UIWindowScene available")
    }
}

struct ParentFeatureShellView: View {
    let user: AuthMeResponse
    @ObservedObject var sessionManager: SessionManager

    @StateObject private var catalogController: PublicCatalogController
    @StateObject private var studentsController: ParentStudentsController
    @StateObject private var progressController: ParentProgressController
    @StateObject private var billingController: ParentBillingController
    @StateObject private var chatController: ChatController

    @State private var selectedTab: ParentTab = .progress
    @State private var selectedStudentId: String?
    @State private var wsManager: ChatWebSocketManager?
    @State private var teardownId: UUID?
    @Environment(\.scenePhase) private var scenePhase

    init(user: AuthMeResponse, sessionManager: SessionManager) {
        self.user = user
        self.sessionManager = sessionManager
        let api = sessionManager.apiClient
        _catalogController = StateObject(wrappedValue: PublicCatalogController(api: api))
        _studentsController = StateObject(wrappedValue: ParentStudentsController(api: api))
        _progressController = StateObject(wrappedValue: ParentProgressController(api: api))
        _billingController = StateObject(wrappedValue: ParentBillingController(api: api))
        _chatController = StateObject(wrappedValue: ChatController(api: api))
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                CatalogFlowContent(
                    controller: catalogController,
                    students: studentsController.students,
                    isAuthenticatedParent: true,
                    onCheckoutCompleted: {
                        Task { await billingController.loadBilling(studentId: selectedStudentId) }
                    }
                )
            }
            .tabItem { Label("Katalog", systemImage: "magnifyingglass") }
            .tag(ParentTab.catalog)

            NavigationStack {
                ParentProgressTabView(
                    controller: progressController,
                    students: studentsController.students,
                    selectedStudentId: $selectedStudentId,
                    onOpenReportChat: { reportId in
                        selectedTab = .chat
                        Task { _ = await chatController.createOrOpenConversation(kind: "report", subjectId: reportId) }
                    }
                )
            }
            .tabItem { Label("Progres", systemImage: "chart.line.uptrend.xyaxis") }
            .tag(ParentTab.progress)

            NavigationStack {
                ParentBillingTabView(
                    controller: billingController,
                    students: studentsController.students,
                    selectedStudentId: $selectedStudentId,
                    onOpenRequestChat: { reqId in
                        selectedTab = .chat
                        Task { _ = await chatController.createOrOpenConversation(kind: "schedule_request", subjectId: reqId) }
                    }
                )
            }
            .tabItem { Label("Tagihan", systemImage: "creditcard") }
            .tag(ParentTab.billing)

            NavigationStack {
                ChatInboxView(
                    controller: chatController,
                    currentUserId: user.userId,
                    isTenant: false
                )
            }
            .tabItem { Label("Chat", systemImage: "bubble.left.and.bubble.right") }
            .badge(chatController.unreadBadgeText)
            .tag(ParentTab.chat)

            NavigationStack {
                ParentAccountTabView(
                    user: user,
                    studentsController: studentsController,
                    sessionManager: sessionManager
                )
            }
            .tabItem { Label("Akun", systemImage: "person.circle") }
            .tag(ParentTab.account)
        }
        .task {
            let api = sessionManager.apiClient
            let chat = chatController
            let manager = ChatWebSocketManager(
                apiBaseURL: api.configuration.apiBaseURL,
                mintTicket: { try await api.mintChatWsTicket().ticket },
                restCatchUp: { [weak chat] in await chat?.catchUpActiveConversation() },
                onEvent: { [weak chat] event in
                    Task { @MainActor in chat?.applyWsEvent(event) }
                }
            )
            wsManager = manager
            if let old = teardownId { sessionManager.unregisterTenantTeardown(old) }
            teardownId = sessionManager.registerTenantTeardown {
                Task { await manager.teardown() }
                catalogController.clear()
                studentsController.clear()
                progressController.clear()
                billingController.clear()
                chatController.clear()
            }
            await studentsController.loadStudents()
            if selectedStudentId == nil {
                selectedStudentId = studentsController.students.first?.id
            }
            if let id = selectedStudentId {
                await progressController.loadProgress(studentId: id)
                await billingController.loadBilling(studentId: id)
            }
            await manager.onForeground()
            consumeRoutesAndPushes()
        }
        .onDisappear {
            if let id = teardownId {
                sessionManager.unregisterTenantTeardown(id)
                teardownId = nil
            }
            let manager = wsManager
            Task { await manager?.teardown() }
        }
        .onChange(of: selectedStudentId) { _, newId in
            guard let newId else { return }
            Task {
                await progressController.loadProgress(studentId: newId)
                await billingController.loadBilling(studentId: newId)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            let manager = wsManager
            Task {
                if phase == .active { await manager?.onForeground() }
                else if phase == .background { await manager?.onBackground() }
            }
        }
        .onChange(of: sessionManager.deepLinkRouter.activeRoute) { _, _ in consumeRoutesAndPushes() }
        .onChange(of: sessionManager.pendingPushTarget) { _, _ in consumeRoutesAndPushes() }
    }

    private func consumeRoutesAndPushes() {
        if let route = sessionManager.deepLinkRouter.activeRoute {
            switch route {
            case .parentEnrollments:
                selectedTab = .billing
                sessionManager.deepLinkRouter.clearActiveRoute()
            case .parentChat(let convId):
                selectedTab = .chat
                if let convId { Task { await chatController.openConversation(convId) } }
                sessionManager.deepLinkRouter.clearActiveRoute()
            case .catalogClass(let classId):
                selectedTab = .catalog
                Task { await catalogController.openClassDetail(id: classId) }
                sessionManager.deepLinkRouter.clearActiveRoute()
            case .tenantPublic(let tenantId):
                selectedTab = .catalog
                Task { await catalogController.openPublicTenant(id: tenantId) }
                sessionManager.deepLinkRouter.clearActiveRoute()
            default:
                break
            }
        }
        if let target = sessionManager.consumePendingPushTarget() {
            switch target {
            case .chatConversation(let convId, _):
                selectedTab = .chat
                Task { await chatController.openConversation(convId) }
            case .enrollmentDetail, .transactionDetail:
                selectedTab = .billing
                Task { await billingController.loadBilling(studentId: selectedStudentId) }
            default:
                break
            }
        }
    }
}

private struct ParentProgressTabView: View {
    @ObservedObject var controller: ParentProgressController
    let students: [StudentDTO]
    @Binding var selectedStudentId: String?
    let onOpenReportChat: (String) -> Void

    var body: some View {
        Group {
            if let report = controller.activeReportDetail {
                List {
                    Section {
                        Text(report.title).font(.title3.bold())
                        if let score = report.score {
                            StatusBadge("Skor: \(score)", tone: .success)
                        }
                        Text(report.evaluationNotes ?? "Belum ada catatan evaluasi.")
                    }
                    Section {
                        Button("Diskusikan Laporan via Chat") {
                            onOpenReportChat(report.id)
                        }
                    }
                }
                .navigationTitle("Detail Laporan")
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Kembali") { controller.closeReportDetail() }
                    }
                }
            } else {
                List {
                    if students.isEmpty {
                        EmptyStateCard(title: "Belum ada data anak", subtitle: "Tambahkan anak di tab Akun.")
                    } else {
                        if students.count > 1 {
                            Section {
                                Picker("Anak", selection: Binding(
                                    get: { selectedStudentId ?? students.first?.id ?? "" },
                                    set: { selectedStudentId = $0 }
                                )) {
                                    ForEach(students) { s in Text(s.fullName).tag(s.id) }
                                }
                                .pickerStyle(.segmented)
                            }
                        }
                        if let err = controller.errorMessage {
                            Section { FeedbackBanner(message: err, isError: true) }
                        }
                        Section("Ringkasan Kehadiran") {
                            HStack {
                                Text("Hadir: \(controller.attendanceSummary.present)")
                                Spacer()
                                Text("Terlambat: \(controller.attendanceSummary.late)")
                            }
                            HStack {
                                Text("Izin: \(controller.attendanceSummary.excused)")
                                Spacer()
                                Text("Alpa: \(controller.attendanceSummary.absent)")
                            }
                        }
                        Section("Sesi 14 Hari ke Depan") {
                            if controller.sessions.isEmpty {
                                Text("Belum ada sesi mendatang").foregroundStyle(.secondary)
                            } else {
                                ForEach(controller.sessions) { s in
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(s.classInfo?.name ?? "Sesi Kelas").font(.headline)
                                        Text("\(s.sessionDate.prefix(10)) • \(s.startTime.prefix(5))–\(s.endTime.prefix(5))").font(.caption)
                                        StatusBadge(s.status, tone: statusTone(for: s.status))
                                    }
                                }
                                PaginationFooter(hasMore: controller.hasMoreSessions, isLoading: controller.isLoading) {
                                    Task { await controller.loadMoreSessions() }
                                }
                            }
                        }
                        Section("Riwayat Kehadiran") {
                            ForEach(controller.attendances.prefix(10)) { a in
                                HStack {
                                    Text(a.date.prefix(10)).font(.footnote)
                                    Spacer()
                                    StatusBadge(attendanceStatusLabel(a.status), tone: statusTone(for: a.status))
                                }
                            }
                        }
                        Section("Laporan Evaluasi") {
                            if controller.reports.isEmpty {
                                Text("Belum ada laporan evaluasi").foregroundStyle(.secondary)
                            } else {
                                ForEach(controller.reports) { r in
                                    Button {
                                        Task { await controller.openReportDetail(id: r.id) }
                                    } label: {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(r.title).font(.headline).foregroundStyle(.primary)
                                            if let score = r.score { Text("Skor: \(score)").font(.caption).foregroundStyle(.secondary) }
                                        }
                                    }
                                }
                                PaginationFooter(hasMore: controller.hasMoreReports, isLoading: controller.isLoading) {
                                    Task { await controller.loadMoreReports() }
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Jadwal & Progres")
                .refreshable {
                    if let id = selectedStudentId { await controller.loadProgress(studentId: id) }
                }
            }
        }
    }
}

private struct ParentBillingTabView: View {
    @ObservedObject var controller: ParentBillingController
    let students: [StudentDTO]
    @Binding var selectedStudentId: String?
    let onOpenRequestChat: (String) -> Void

    @State private var cancelTargetId: String?
    @State private var cancelRequestId: String?
    @State private var reviewTargetId: String?
    @State private var toastMessage: String?

    var body: some View {
        List {
            if students.count > 1 {
                Section {
                    Picker("Anak", selection: Binding(
                        get: { selectedStudentId ?? students.first?.id ?? "" },
                        set: { selectedStudentId = $0 }
                    )) {
                        ForEach(students) { s in Text(s.fullName).tag(s.id) }
                    }
                    .pickerStyle(.segmented)
                }
            }
            if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
            if let msg = controller.feedbackMessage { FeedbackBanner(message: msg, isError: false) }
            if let verified = controller.lastVerifiedStatus { FeedbackBanner(message: verified, isError: false) }
            if let toast = toastMessage { FeedbackBanner(message: toast, isError: false) }

            Section("Pendaftaran & Tagihan") {
                if controller.items.isEmpty && !controller.isLoading {
                    EmptyStateCard(title: "Belum ada pendaftaran", subtitle: "Daftar kelas melalui tab Katalog.")
                } else {
                    ForEach(controller.items) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(item.enrollment.classInfo?.name ?? item.label).font(.headline)
                                Spacer()
                                StatusBadge(item.enrollment.status, tone: statusTone(for: item.enrollment.status))
                            }
                            if let tx = item.latestTransaction {
                                Text("\(item.label): \(KelolaKelasFormatters.formatRupiah(tx.grossAmount))").font(.footnote)
                                StatusBadge("Bayar: \(tx.status)", tone: statusTone(for: tx.status))
                                if item.hasNativeVA, let va = tx.vaNumber {
                                    Text("VA: \(va)").font(.subheadline.bold())
                                    Button("Salin Nomor VA") {
                                        UIPasteboard.general.string = va
                                        toastMessage = "Nomor VA disalin."
                                    }
                                }
                                if item.hasNativeQRIS, let qr = tx.qrString, let img = renderQR(qr) {
                                    Image(uiImage: img)
                                        .interpolation(.none)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 170, height: 170)
                                    ShareLink(item: Image(uiImage: img), preview: SharePreview("QRIS Tagihan", image: Image(uiImage: img)))
                                }
                                if item.hasHostedCardCheckout, let raw = tx.checkoutSessionUrl, let url = URL(string: raw) {
                                    Button("Lanjutkan Bayar Kartu") {
                                        startHostedCheckout(url: url, txId: tx.id)
                                    }
                                }
                            }
                            HStack {
                                if let tx = item.latestTransaction {
                                    Button("Cek Status") {
                                        Task { _ = await controller.refreshTransactionStatus(id: tx.id) }
                                    }
                                }
                                if item.enrollment.status.lowercased() == "pending" {
                                    Button("Batalkan", role: .destructive) {
                                        cancelTargetId = item.enrollment.id
                                    }
                                }
                                if item.canReview {
                                    Button("Beri Ulasan") {
                                        reviewTargetId = item.enrollment.id
                                    }
                                }
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            if !controller.scheduleRequests.isEmpty {
                Section("Pengajuan Jadwal Privat Saya") {
                    ForEach(controller.scheduleRequests) { req in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("Pengajuan #\(req.id.prefix(6))").font(.headline)
                                Spacer()
                                StatusBadge(req.status, tone: statusTone(for: req.status))
                            }
                            ForEach(Array(req.slots.enumerated()), id: \.offset) { _, s in
                                Text("Usulan: \(dayOfWeekLabel(s.dayOfWeek)) \(s.startTime.prefix(5))–\(s.endTime.prefix(5))").font(.caption)
                            }
                            if let reason = req.rejectionReason, !reason.isEmpty {
                                Text("Alasan: \(reason)").font(.caption).foregroundStyle(.secondary)
                            }
                            if let rec = req.recommendedSlots, !rec.isEmpty {
                                Text("Rekomendasi Lembaga:").font(.caption.bold())
                                ForEach(Array(rec.enumerated()), id: \.offset) { _, s in
                                    Text("• \(dayOfWeekLabel(s.dayOfWeek)) \(s.startTime.prefix(5))–\(s.endTime.prefix(5))").font(.caption)
                                }
                                if req.status.lowercased() == "rejected" {
                                    HStack {
                                        Button("Terima") { Task { _ = await controller.acceptRecommendation(id: req.id) } }
                                            .buttonStyle(.borderedProminent)
                                        Button("Tolak", role: .destructive) { Task { _ = await controller.declineRecommendation(id: req.id) } }
                                            .buttonStyle(.bordered)
                                    }
                                }
                            }
                            HStack {
                                Button("Chat") { onOpenRequestChat(req.id) }
                                if req.status.lowercased() == "pending" {
                                    Button("Batalkan", role: .destructive) { cancelRequestId = req.id }
                                }
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle("Kelas & Tagihan")
        .refreshable { await controller.loadBilling(studentId: selectedStudentId) }
        .alert("Batalkan Pendaftaran?", isPresented: Binding(get: { cancelTargetId != nil }, set: { if !$0 { cancelTargetId = nil } })) {
            Button("Batalkan", role: .destructive) {
                if let id = cancelTargetId { Task { _ = await controller.cancelPendingEnrollment(id: id) } }
                cancelTargetId = nil
            }
            Button("Kembali", role: .cancel) { cancelTargetId = nil }
        }
        .alert("Batalkan Pengajuan?", isPresented: Binding(get: { cancelRequestId != nil }, set: { if !$0 { cancelRequestId = nil } })) {
            Button("Batalkan", role: .destructive) {
                if let id = cancelRequestId { Task { _ = await controller.cancelScheduleRequest(id: id) } }
                cancelRequestId = nil
            }
            Button("Kembali", role: .cancel) { cancelRequestId = nil }
        }
        .sheet(isPresented: Binding(get: { reviewTargetId != nil }, set: { if !$0 { reviewTargetId = nil } })) {
            if let eid = reviewTargetId {
                ReviewSheet { rating, comment in
                    Task { _ = await controller.submitReview(enrollmentId: eid, rating: rating, comment: comment) }
                    reviewTargetId = nil
                }
            }
        }
    }

    private func startHostedCheckout(url: URL, txId: String) {
        let billing = controller
        let session = ASWebAuthenticationSession(url: url, callbackURLScheme: "kelolakelas") { _, _ in
            Task { @MainActor in
                _ = await billing.refreshTransactionStatus(id: txId)
            }
        }
        session.presentationContextProvider = AuthPresentationAnchor.shared
        session.start()
    }

    private func renderQR(_ value: String) -> UIImage? {
        let ctx = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(value.utf8)
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cg = ctx.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

private struct ReviewSheet: View {
    let onSubmit: (Int, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var rating = 5
    @State private var comment = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("Rating", selection: $rating) {
                    ForEach(1...5, id: \.self) { n in Text("\(n) ★").tag(n) }
                }
                TextField("Komentar (opsional)", text: $comment, axis: .vertical).lineLimit(3...6)
            }
            .navigationTitle("Ulasan Kelas")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") { onSubmit(rating, comment); dismiss() }
                }
            }
        }
    }
}

private struct ParentAccountTabView: View {
    let user: AuthMeResponse
    @ObservedObject var studentsController: ParentStudentsController
    @ObservedObject var sessionManager: SessionManager

    @State private var editingStudent: StudentDTO?
    @State private var showStudentSheet = false
    @State private var deleteTarget: StudentDTO?

    var body: some View {
        List {
            Section("Profil") {
                LabeledContent("Nama", value: user.fullName)
                LabeledContent("Email", value: user.email)
            }
            if let err = studentsController.errorMessage {
                Section { FeedbackBanner(message: err, isError: true) }
            }
            Section {
                ForEach(studentsController.students) { student in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(student.fullName).font(.headline)
                            let parts = [
                                student.nickname.flatMap { $0.isEmpty ? nil : "Panggilan: \($0)" },
                                student.gender.map { $0 == "male" ? "Laki-laki" : "Perempuan" },
                                student.dateOfBirth.map { String($0.prefix(10)) },
                            ].compactMap { $0 }
                            if !parts.isEmpty {
                                Text(parts.joined(separator: " • ")).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button {
                            editingStudent = student
                            showStudentSheet = true
                        } label: {
                            Image(systemName: "pencil")
                        }
                        Button(role: .destructive) {
                            deleteTarget = student
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                    .buttonStyle(.borderless)
                }
                Button {
                    editingStudent = nil
                    showStudentSheet = true
                } label: {
                    Label("Tambah Anak", systemImage: "plus")
                }
            } header: {
                Text("Data Anak")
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
        .navigationTitle("Akun & Anak")
        .sheet(isPresented: $showStudentSheet) {
            StudentFormSheet(initial: editingStudent) { first, last, nickname, gender, dob in
                let req = StudentUpsertRequest(firstName: first, lastName: last, nickname: nickname, gender: gender, dateOfBirth: dob)
                Task { _ = await studentsController.saveStudent(editingId: editingStudent?.id, request: req) }
            }
        }
        .alert("Hapus Data Anak?", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })) {
            Button("Hapus", role: .destructive) {
                if let target = deleteTarget { Task { _ = await studentsController.deleteStudent(id: target.id) } }
                deleteTarget = nil
            }
            Button("Batal", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("Profil \(deleteTarget?.fullName ?? "") akan dihapus.")
        }
    }
}

private struct StudentFormSheet: View {
    let initial: StudentDTO?
    let onSave: (String, String, String?, String?, String?) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var firstName = ""
    @State private var lastName = ""
    @State private var nickname = ""
    @State private var gender = ""
    @State private var dob = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nama Depan", text: $firstName)
                TextField("Nama Belakang", text: $lastName)
                TextField("Nama Panggilan (opsional)", text: $nickname)
                Picker("Jenis Kelamin", selection: $gender) {
                    Text("Tidak dipilih").tag("")
                    Text("Laki-laki").tag("male")
                    Text("Perempuan").tag("female")
                }
                TextField("Tanggal Lahir (YYYY-MM-DD)", text: $dob)
            }
            .navigationTitle(initial == nil ? "Tambah Anak" : "Edit Anak")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        onSave(
                            firstName,
                            lastName,
                            nickname.isEmpty ? nil : nickname,
                            gender.isEmpty ? nil : gender,
                            dob.isEmpty ? nil : dob
                        )
                        dismiss()
                    }
                    .disabled(firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                firstName = initial?.firstName ?? ""
                lastName = initial?.lastName ?? ""
                nickname = initial?.nickname ?? ""
                gender = initial?.gender ?? ""
                dob = initial?.dateOfBirth.map { String($0.prefix(10)) } ?? ""
            }
        }
    }
}
