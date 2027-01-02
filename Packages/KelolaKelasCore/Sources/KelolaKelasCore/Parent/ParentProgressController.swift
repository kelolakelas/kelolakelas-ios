import Foundation

public struct AttendanceSummary: Sendable, Equatable {
    public let present: Int
    public let late: Int
    public let excused: Int
    public let absent: Int
    public var total: Int { present + late + excused + absent }

    public init(present: Int = 0, late: Int = 0, excused: Int = 0, absent: Int = 0) {
        self.present = present
        self.late = late
        self.excused = excused
        self.absent = absent
    }
}

@MainActor
public final class ParentProgressController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var activeStudentId: String?
    @Published public private(set) var sessions: [SessionDTO] = []
    @Published public private(set) var sessionsPage = 1
    @Published public private(set) var attendances: [AttendanceDTO] = []
    @Published public private(set) var attendanceSummary = AttendanceSummary()
    @Published public private(set) var reports: [ReportDTO] = []
    @Published public private(set) var reportsPage = 1
    @Published public private(set) var activeReportDetail: ReportDTO?
    @Published public private(set) var hasMoreSessions = false
    @Published public private(set) var hasMoreReports = false
    @Published public var errorMessage: String?

    private let api: APIClient

    public init(api: APIClient) {
        self.api = api
    }

    public func loadProgress(studentId: String, page: Int = 1) async {
        activeStudentId = studentId
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let (from, to) = Self.twoWeekWindow()
        do {
            let sessionsResult = try await api.listSessions(from: from, to: to, studentId: studentId, page: page, pageSize: 50)
            let attendanceResult = try await api.listAttendance(studentId: studentId, page: 1, pageSize: 100)
            let reportsResult = try await api.listReports(studentId: studentId, page: page, pageSize: 50)

            sessions = sessionsResult.items
            sessionsPage = sessionsResult.pagination.page
            attendances = attendanceResult.items
            attendanceSummary = Self.summarizeAttendance(attendanceResult.items)
            reports = reportsResult.items
            reportsPage = reportsResult.pagination.page
            hasMoreSessions = sessionsResult.pagination.page < sessionsResult.pagination.totalPages
            hasMoreReports = reportsResult.pagination.page < reportsResult.pagination.totalPages
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func loadMoreSessions() async {
        guard let studentId = activeStudentId, hasMoreSessions, !isLoading else { return }
        let (from, to) = Self.twoWeekWindow()
        do {
            let page = try await api.listSessions(from: from, to: to, studentId: studentId, page: sessionsPage + 1, pageSize: 50)
            var seen = Set(sessions.map(\.id))
            sessions.append(contentsOf: page.items.filter { seen.insert($0.id).inserted })
            sessionsPage = page.pagination.page
            hasMoreSessions = page.pagination.page < page.pagination.totalPages
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func loadMoreReports() async {
        guard let studentId = activeStudentId, hasMoreReports, !isLoading else { return }
        do {
            let page = try await api.listReports(studentId: studentId, page: reportsPage + 1, pageSize: 50)
            var seen = Set(reports.map(\.id))
            reports.append(contentsOf: page.items.filter { seen.insert($0.id).inserted })
            reportsPage = page.pagination.page
            hasMoreReports = page.pagination.page < page.pagination.totalPages
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func openReportDetail(id: String) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            activeReportDetail = try await api.getReport(id: id)
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func closeReportDetail() {
        activeReportDetail = nil
    }

    public func clear() {
        activeStudentId = nil
        sessions = []
        sessionsPage = 1
        attendances = []
        attendanceSummary = AttendanceSummary()
        reports = []
        reportsPage = 1
        activeReportDetail = nil
        hasMoreSessions = false
        hasMoreReports = false
        errorMessage = nil
    }

    private static func twoWeekWindow() -> (String, String) {
        let calendar = Calendar(identifier: .gregorian)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = KelolaKelasFormatters.wibTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        let today = Date()
        let end = calendar.date(byAdding: .day, value: 13, to: today) ?? today
        return (formatter.string(from: today), formatter.string(from: end))
    }

    public nonisolated static func summarizeAttendance(_ items: [AttendanceDTO]) -> AttendanceSummary {
        var present = 0
        var late = 0
        var excused = 0
        var absent = 0
        for item in items {
            switch item.status.lowercased() {
            case "present": present += 1
            case "late": late += 1
            case "excused": excused += 1
            case "absent": absent += 1
            default: break
            }
        }
        return AttendanceSummary(present: present, late: late, excused: excused, absent: absent)
    }
}
