import Foundation

@MainActor
public final class TeacherReportsController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var reports: [ReportDTO] = []
    @Published public var errorMessage: String?

    private let api: APIClient

    public init(api: APIClient) {
        self.api = api
    }

    public func loadReports(gate: PermissionGate) async {
        guard gate.canViewReports else {
            reports = []
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            reports = try await api.listReports(page: 1, pageSize: 50).items
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func createReport(_ request: CreateReportRequest, gate: PermissionGate) async -> Bool {
        guard gate.canCreateReports else { return false }
        do {
            _ = try await api.createReport(request)
            await loadReports(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func updateReport(id: String, request: UpdateReportRequest, gate: PermissionGate) async -> Bool {
        guard gate.canUpdateReports else { return false }
        do {
            _ = try await api.updateReport(id: id, request: request)
            await loadReports(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func deleteReport(id: String, gate: PermissionGate) async -> Bool {
        guard gate.canDeleteReports else { return false }
        do {
            try await api.deleteReport(id: id)
            await loadReports(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func clear() {
        reports = []
        errorMessage = nil
    }
}
