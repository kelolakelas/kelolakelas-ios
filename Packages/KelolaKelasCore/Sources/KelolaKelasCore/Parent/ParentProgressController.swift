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
    @Published public private(set) var sessions: [SessionDTO] = []
    @Published public private(set) var attendances: [AttendanceDTO] = []
    @Published public private(set) var attendanceSummary = AttendanceSummary()
    @Published public private(set) var reports: [ReportDTO] = []
    @Published public private(set) var hasMoreSessions = false
    @Published public private(set) var hasMoreReports = false
    @Published public var errorMessage: String?

    private let api: APIClient

    public init(api: APIClient) {
        self.api = api
    }

    public func loadProgress(studentId: String, page: Int = 1) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let calendar = Calendar(identifier: .gregorian)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = KelolaKelasFormatters.wibTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        let today = Date()
        let end = calendar.date(byAdding: .day, value: 13, to: today) ?? today

        do {
            let sessionsPage = try await api.listSessions(
                from: formatter.string(from: today),
                to: formatter.string(from: end),
                studentId: studentId,
                page: page,
                pageSize: 50
            )
            let attendancePage = try await api.listAttendance(studentId: studentId, page: 1, pageSize: 100)
            let reportsPage = try await api.listReports(studentId: studentId, page: page, pageSize: 50)

            sessions = sessionsPage.items
            attendances = attendancePage.items
            attendanceSummary = Self.summarizeAttendance(attendancePage.items)
            reports = reportsPage.items
            hasMoreSessions = sessionsPage.pagination.page < sessionsPage.pagination.totalPages
            hasMoreReports = reportsPage.pagination.page < reportsPage.pagination.totalPages
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func clear() {
        sessions = []
        attendances = []
        attendanceSummary = AttendanceSummary()
        reports = []
        hasMoreSessions = false
        hasMoreReports = false
        errorMessage = nil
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
