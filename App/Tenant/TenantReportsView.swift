import SwiftUI
import KelolaKelasCore

struct TenantReportsView: View {
    @ObservedObject var controller: TeacherReportsController
    let gate: PermissionGate
    let onOpenChat: (String) -> Void

    @State private var searchText = ""
    @State private var showForm = false
    @State private var editing: ReportDTO?
    @State private var deleteTarget: ReportDTO?

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Cari laporan...", text: $searchText)
                        .onSubmit { Task { await controller.loadReports(gate: gate, search: searchText, page: 1) } }
                    Button { Task { await controller.loadReports(gate: gate, search: searchText, page: 1) } } label: {
                        Image(systemName: "magnifyingglass")
                    }
                }
            }
            if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
            if let msg = controller.feedbackMessage { FeedbackBanner(message: msg, isError: false) }
            if controller.reports.isEmpty && !controller.isLoading {
                EmptyStateCard(title: "Belum ada laporan evaluasi")
            } else {
                ForEach(controller.reports) { report in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(report.title).font(.headline)
                        if let score = report.score { Text("Skor: \(score)").font(.caption) }
                        if let notes = report.evaluationNotes, !notes.isEmpty {
                            Text(notes).font(.footnote).foregroundStyle(.secondary)
                        }
                        HStack {
                            if gate.canManageChat { Button("Chat") { onOpenChat(report.id) } }
                            if gate.canUpdateReports {
                                Button("Edit") { editing = report; showForm = true }
                            }
                            if gate.canDeleteReports {
                                Button("Hapus", role: .destructive) { deleteTarget = report }
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.vertical, 2)
                }
                PaginationFooter(hasMore: controller.hasMore, isLoading: controller.isLoading) {
                    Task { await controller.loadReports(gate: gate, page: controller.page + 1) }
                }
            }
        }
        .navigationTitle("Laporan Evaluasi")
        .toolbar {
            if gate.canCreateReports {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { editing = nil; showForm = true } label: { Image(systemName: "plus") }
                }
            }
        }
        .task {
            await controller.loadReports(gate: gate)
            if gate.canCreateReports { await controller.loadEnrollmentOptions(gate: gate) }
        }
        .sheet(isPresented: $showForm) {
            ReportFormSheet(initial: editing, options: controller.enrollmentOptions) { enrollmentId, title, notes, score in
                Task {
                    if let target = editing {
                        _ = await controller.updateReport(id: target.id, request: UpdateReportRequest(title: title, evaluationNotes: notes, score: score), gate: gate)
                    } else {
                        _ = await controller.createReport(CreateReportRequest(enrollmentId: enrollmentId, title: title, evaluationNotes: notes, score: score), gate: gate)
                    }
                }
            }
        }
        .alert("Hapus Laporan?", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } })) {
            Button("Hapus", role: .destructive) {
                if let target = deleteTarget { Task { _ = await controller.deleteReport(id: target.id, gate: gate) } }
                deleteTarget = nil
            }
            Button("Batal", role: .cancel) { deleteTarget = nil }
        }
    }
}

private struct ReportFormSheet: View {
    let initial: ReportDTO?
    let options: [EnrollmentOption]
    let onSave: (String, String, String?, Double?) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var enrollmentId = ""
    @State private var title = ""
    @State private var notes = ""
    @State private var scoreText = ""

    var body: some View {
        NavigationStack {
            Form {
                if initial == nil {
                    if options.isEmpty {
                        TextField("ID Enrollment", text: $enrollmentId)
                    } else {
                        Picker("Siswa / Kelas", selection: $enrollmentId) {
                            ForEach(options) { o in Text(o.label).tag(o.enrollmentId) }
                        }
                    }
                }
                TextField("Judul Laporan", text: $title)
                TextField("Skor (opsional)", text: $scoreText).keyboardType(.decimalPad)
                TextField("Catatan Evaluasi", text: $notes, axis: .vertical).lineLimit(3...6)
            }
            .navigationTitle(initial == nil ? "Buat Laporan" : "Edit Laporan")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        onSave(enrollmentId, title, notes.isEmpty ? nil : notes, Double(scoreText))
                        dismiss()
                    }
                    .disabled(title.isEmpty || (initial == nil && enrollmentId.isEmpty))
                }
            }
            .onAppear {
                enrollmentId = initial?.enrollmentId ?? options.first?.enrollmentId ?? ""
                title = initial?.title ?? ""
                notes = initial?.evaluationNotes ?? ""
                scoreText = initial?.score.map { String($0) } ?? ""
            }
        }
    }
}
