import Foundation

public struct EnrollmentOption: Sendable, Equatable, Identifiable {
    public var id: String { enrollmentId }
    public let enrollmentId: String
    public let label: String
}

@MainActor
public final class TeacherReportsController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var reports: [ReportDTO] = []
    @Published public private(set) var page = 1
    @Published public private(set) var hasMore = false
    @Published public private(set) var searchQuery = ""
    @Published public private(set) var enrollmentOptions: [EnrollmentOption] = []
    @Published public var feedbackMessage: String?
    @Published public var errorMessage: String?

    private let api: APIClient

    public init(api: APIClient) {
        self.api = api
    }

    public func loadReports(gate: PermissionGate, search: String? = nil, page: Int = 1) async {
        guard gate.canViewReports else {
            reports = []
            return
        }
        let query = search ?? searchQuery
        searchQuery = query
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let result = try await api.listReports(
                search: query.isEmpty ? nil : query,
                page: page,
                pageSize: 20
            )
            if page <= 1 {
                reports = result.items
            } else {
                var seen = Set(reports.map(\.id))
                reports.append(contentsOf: result.items.filter { seen.insert($0.id).inserted })
            }
            self.page = result.pagination.page
            hasMore = result.pagination.page < result.pagination.totalPages
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func loadEnrollmentOptions(gate: PermissionGate) async {
        var options: [EnrollmentOption] = []
        var seen = Set<String>()
        if gate.canViewEnrollments, let page = try? await api.listEnrollments(page: 1, pageSize: 50) {
            for e in page.items where seen.insert(e.id).inserted {
                let studentName = e.student?.fullName ?? String(e.studentId.prefix(8))
                let className = e.classInfo?.name ?? String(e.classId.prefix(8))
                options.append(EnrollmentOption(enrollmentId: e.id, label: "\(studentName) — \(className)"))
            }
        }
        if options.isEmpty, gate.canViewSessions, let sessions = try? await api.listSessions(mine: true, page: 1, pageSize: 20) {
            for s in sessions.items.prefix(8) {
                if let attendees = try? await api.listSessionAttendees(sessionId: s.id) {
                    for a in attendees where seen.insert(a.enrollmentId).inserted {
                        let cls = s.classInfo?.name ?? ""
                        options.append(EnrollmentOption(enrollmentId: a.enrollmentId, label: "\(a.fullName) — \(cls)"))
                    }
                }
            }
        }
        enrollmentOptions = options
    }

    public func createReport(_ request: CreateReportRequest, gate: PermissionGate) async -> Bool {
        guard gate.canCreateReports else { return false }
        isLoading = true
        errorMessage = nil
        do {
            _ = try await api.createReport(request)
            feedbackMessage = "Laporan evaluasi berhasil dibuat."
            await loadReports(gate: gate)
            return true
        } catch {
            isLoading = false
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func updateReport(id: String, request: UpdateReportRequest, gate: PermissionGate) async -> Bool {
        guard gate.canUpdateReports else { return false }
        isLoading = true
        errorMessage = nil
        do {
            _ = try await api.updateReport(id: id, request: request)
            feedbackMessage = "Laporan evaluasi berhasil diperbarui."
            await loadReports(gate: gate)
            return true
        } catch {
            isLoading = false
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func deleteReport(id: String, gate: PermissionGate) async -> Bool {
        guard gate.canDeleteReports else { return false }
        isLoading = true
        errorMessage = nil
        do {
            try await api.deleteReport(id: id)
            feedbackMessage = "Laporan evaluasi berhasil dihapus."
            await loadReports(gate: gate)
            return true
        } catch {
            isLoading = false
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func clear() {
        reports = []
        enrollmentOptions = []
        searchQuery = ""
        feedbackMessage = nil
        errorMessage = nil
    }
}
