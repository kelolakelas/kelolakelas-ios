import AuthenticationServices
import CoreImage.CIFilterBuiltins
import KelolaKelasCore
import SwiftUI
import UIKit

struct ParentFeatureShellView: View {
    @ObservedObject var sessionManager: SessionManager
    let user: AuthMeResponse

    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var studentsController: ParentStudentsController
    @StateObject private var progressController: ParentProgressController
    @StateObject private var billingController: ParentBillingController
    @StateObject private var chatController: ChatController
    @State private var wsManager: ChatWebSocketManager?
    @State private var selectedTab = 0

    init(sessionManager: SessionManager, user: AuthMeResponse) {
        self.sessionManager = sessionManager
        self.user = user
        _studentsController = StateObject(wrappedValue: ParentStudentsController(api: sessionManager.apiClient))
        _progressController = StateObject(wrappedValue: ParentProgressController(api: sessionManager.apiClient))
        _billingController = StateObject(wrappedValue: ParentBillingController(api: sessionManager.apiClient))
        _chatController = StateObject(wrappedValue: ChatController(api: sessionManager.apiClient))
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            ParentProgressTabView(
                studentsController: studentsController,
                progressController: progressController,
                onOpenStudents: { selectedTab = 3 },
                onOpenChat: { selectedTab = 2 }
            )
            .tabItem { Label("Progres", systemImage: "calendar") }
            .tag(0)

            ParentBillingTabView(
                studentsController: studentsController,
                billingController: billingController
            )
            .tabItem { Label("Tagihan", systemImage: "creditcard") }
            .tag(1)

            ParentChatTabView(chatController: chatController)
                .badge(chatController.totalUnreadCount)
                .tabItem { Label("Chat", systemImage: "bubble.left.and.bubble.right") }
                .tag(2)

            ParentStudentsTabView(studentsController: studentsController)
                .tabItem { Label("Anak", systemImage: "person.2") }
                .tag(3)

            AccountSettingsView(sessionManager: sessionManager, user: user)
                .tabItem { Label("Akun", systemImage: "person.circle") }
                .tag(4)
        }
        .task {
            let chat = chatController
            let manager = ChatWebSocketManager(
                apiBaseURL: sessionManager.apiClient.configuration.apiBaseURL,
                mintTicket: { [api = sessionManager.apiClient] in
                    try await api.mintChatWsTicket().ticket
                },
                restCatchUp: {
                    await chat.catchUpActiveConversation()
                },
                onEvent: { event in
                    Task { @MainActor in
                        chat.applyWsEvent(event)
                    }
                }
            )
            wsManager = manager
            sessionManager.registerTenantTeardown {
                Task { await manager.teardown() }
                studentsController.clear()
                progressController.clear()
                billingController.clear()
                chatController.clear()
            }
            await studentsController.loadStudents()
            await chatController.loadInbox()
            if scenePhase == .active {
                await manager.onForeground()
            }
        }
        .onChange(of: studentsController.activeStudent?.id) { _, studentId in
            guard let studentId else { return }
            Task {
                await progressController.loadProgress(studentId: studentId)
                await billingController.loadBilling(studentId: studentId)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard let wsManager else { return }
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

private struct ParentProgressTabView: View {
    @ObservedObject var studentsController: ParentStudentsController
    @ObservedObject var progressController: ParentProgressController
    let onOpenStudents: () -> Void
    let onOpenChat: () -> Void

    var body: some View {
        NavigationStack {
            List {
                if studentsController.shouldShowStudentPicker {
                    Section("Pilih Anak") {
                        Picker("Anak", selection: Binding(
                            get: { studentsController.activeStudent?.id ?? "" },
                            set: { studentsController.selectActiveStudent($0) }
                        )) {
                            ForEach(studentsController.students) { child in
                                Text(child.fullName).tag(child.id)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                }

                if studentsController.students.isEmpty {
                    Section {
                        Text("Belum ada profil anak. Tambahkan anak terlebih dahulu.")
                        Button("Tambah Anak", action: onOpenStudents)
                    }
                } else {
                    Section("Ringkasan Absensi") {
                        let summary = progressController.attendanceSummary
                        Text("Hadir \(summary.present) • Terlambat \(summary.late) • Izin \(summary.excused) • Alpha \(summary.absent)")
                            .font(.subheadline)
                    }

                    Section("Jadwal 2 Minggu (WIB)") {
                        if progressController.sessions.isEmpty {
                            Text("Belum ada sesi terjadwal.")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(progressController.sessions) { session in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(session.classInfo?.name ?? "Sesi Belajar").font(.headline)
                                    Text("\(session.sessionDate) • \(session.startTime)–\(session.endTime) WIB")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    Section("Rapor Evaluasi") {
                        if progressController.reports.isEmpty {
                            Text("Belum ada rapor.")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(progressController.reports) { report in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(report.title).font(.headline)
                                    if let notes = report.evaluationNotes, !notes.isEmpty {
                                        Text(notes).font(.subheadline)
                                    }
                                    Button("Buka Inbox Chat", action: onOpenChat)
                                        .font(.caption)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Progres")
        }
    }
}

private struct ParentBillingTabView: View {
    @ObservedObject var studentsController: ParentStudentsController
    @ObservedObject var billingController: ParentBillingController

    @State private var cancelTargetId: String?

    var body: some View {
        NavigationStack {
            List {
                if let verified = billingController.lastVerifiedStatus {
                    Section {
                        Text(verified).font(.subheadline).foregroundStyle(.blue)
                    }
                }
                if let err = billingController.errorMessage {
                    Section {
                        Text(err).font(.footnote).foregroundStyle(.red)
                    }
                }
                ForEach(billingController.items) { item in
                    Section(item.label) {
                        Text("Status enrollment: \(item.enrollment.status)")
                            .font(.subheadline)
                        if let tx = item.latestTransaction {
                            Text("\(KelolaKelasFormatters.formatRupiah(tx.grossAmount)) • \(tx.status)")
                                .font(.headline)
                            if item.hasNativeVA, let va = tx.vaNumber {
                                HStack {
                                    Text("VA: \(va)").font(.monospaced(.body)())
                                    Spacer()
                                    Button("Salin") {
                                        UIPasteboard.general.string = va
                                    }
                                }
                            }
                            if item.hasNativeQRIS, let qr = tx.qrString, let image = makeQRImage(qr) {
                                Image(uiImage: image)
                                    .interpolation(.none)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 180, height: 180)
                                ShareLink(item: Image(uiImage: image), preview: SharePreview("QRIS KelolaKelas"))
                            }
                            if item.hasHostedCardCheckout, let urlString = tx.checkoutSessionUrl, let url = URL(string: urlString) {
                                Button("Bayar dengan Kartu") {
                                    startCardCheckout(url: url, transactionId: tx.id)
                                }
                            }
                            Button("Cek Status Pembayaran") {
                                Task { _ = await billingController.refreshTransactionStatus(id: tx.id) }
                            }
                        }
                        if item.enrollment.status == "pending" {
                            Button("Batalkan Pendaftaran Pending", role: .destructive) {
                                cancelTargetId = item.enrollment.id
                            }
                        }
                    }
                }
            }
            .navigationTitle("Tagihan")
            .alert(
                "Batalkan Pendaftaran?",
                isPresented: Binding(
                    get: { cancelTargetId != nil },
                    set: { if !$0 { cancelTargetId = nil } }
                )
            ) {
                Button("Kembali", role: .cancel) { cancelTargetId = nil }
                Button("Ya, Batalkan", role: .destructive) {
                    if let target = cancelTargetId {
                        Task { _ = await billingController.cancelPendingEnrollment(id: target) }
                    }
                    cancelTargetId = nil
                }
            } message: {
                Text("Tindakan ini membatalkan enrollment pending dan tagihan yang belum dibayar.")
            }
        }
    }

    private func makeQRImage(_ content: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(content.utf8)
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    private func startCardCheckout(url: URL, transactionId: String) {
        let session = ASWebAuthenticationSession(
            url: url,
            callbackURLScheme: "kelolakelas"
        ) { _, _ in
            Task { _ = await billingController.refreshTransactionStatus(id: transactionId) }
        }
        session.presentationContextProvider = AuthPresentationAnchor.shared
        session.start()
    }
}

@MainActor
private final class AuthPresentationAnchor: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = AuthPresentationAnchor()

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }
}

private struct ParentChatTabView: View {
    @ObservedObject var chatController: ChatController
    @State private var draft = ""

    var body: some View {
        NavigationStack {
            if let active = chatController.activeConversation {
                VStack {
                    List(chatController.messages) { msg in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(msg.senderKind).font(.caption2).foregroundStyle(.secondary)
                            Text(msg.body)
                        }
                    }
                    if chatController.canComposeInActiveConversation {
                        HStack {
                            TextField("Tulis pesan...", text: $draft)
                                .textFieldStyle(.roundedBorder)
                            Button("Kirim") {
                                let text = draft
                                Task {
                                    if await chatController.sendText(conversationId: active.id, rawText: text) {
                                        draft = ""
                                    }
                                }
                            }
                        }
                        .padding()
                    } else {
                        Text("Percakapan notifikasi sistem hanya dapat dibaca.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding()
                    }
                }
                .navigationTitle(active.kind)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Inbox") { chatController.closeActiveConversation() }
                    }
                }
            } else {
                List(chatController.conversations) { conv in
                    Button {
                        Task { await chatController.openConversation(conv.id) }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(conv.kind) (\(conv.unreadCount) belum dibaca)").font(.headline)
                            Text(conv.lastMessage?.body ?? "Belum ada pesan")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .navigationTitle("Chat")
            }
        }
    }
}

private struct ParentStudentsTabView: View {
    @ObservedObject var studentsController: ParentStudentsController
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var dob = ""

    var body: some View {
        NavigationStack {
            Form {
                if let err = studentsController.errorMessage {
                    Section {
                        Text(err).font(.footnote).foregroundStyle(.red)
                    }
                }
                Section("Tambah Anak") {
                    TextField("Nama depan", text: $firstName)
                    TextField("Nama belakang", text: $lastName)
                    TextField("Tanggal lahir (YYYY-MM-DD)", text: $dob)
                    Button("Simpan Anak") {
                        Task {
                            let ok = await studentsController.saveStudent(
                                editingId: nil,
                                request: StudentUpsertRequest(
                                    firstName: firstName,
                                    lastName: lastName,
                                    dateOfBirth: dob.isEmpty ? nil : dob
                                )
                            )
                            if ok {
                                firstName = ""
                                lastName = ""
                                dob = ""
                            }
                        }
                    }
                }
                Section("Daftar Anak") {
                    ForEach(studentsController.students) { child in
                        HStack {
                            Text(child.fullName)
                            Spacer()
                            Button("Hapus", role: .destructive) {
                                Task { _ = await studentsController.deleteStudent(child.id) }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Anak")
        }
    }
}
