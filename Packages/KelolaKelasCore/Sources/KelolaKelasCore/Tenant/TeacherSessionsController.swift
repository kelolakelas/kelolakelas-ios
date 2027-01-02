import Foundation

public enum SessionDateFilter: String, CaseIterable, Sendable, Identifiable {
    case all, today, week
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .all: return "Semua"
        case .today: return "Hari Ini"
        case .week: return "7 Hari"
        }
    }
}

@MainActor
public final class TeacherSessionsController: ObservableObject {
    public static let validStatuses: Set<String> = ["present", "late", "excused", "absent"]

    @Published public private(set) var isLoading = false
    @Published public private(set) var dateFilter: SessionDateFilter = .all
    @Published public private(set) var sessions: [SessionDTO] = []
    @Published public private(set) var activeSession: SessionDTO?
    @Published public private(set) var attendees: [SessionAttendeeDTO] = []
    @Published public private(set) var draftStatuses: [String: String] = [:]
    @Published public private(set) var tutors: [TutorOptionDTO] = []
    @Published public var feedbackMessage: String?
    @Published public var errorMessage: String?

    private let api: APIClient

    public init(api: APIClient) {
        self.api = api
    }

    public func loadMySessions(gate: PermissionGate, filter: SessionDateFilter? = nil) async {
        guard gate.canViewSessions else {
            errorMessage = "Anda tidak memiliki izin melihat jadwal sesi."
            return
        }
        let targetFilter = filter ?? dateFilter
        dateFilter = targetFilter
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        let (from, to) = Self.dateRange(for: targetFilter)
        do {
            sessions = try await api.listSessions(from: from, to: to, mine: true, page: 1, pageSize: 50).items
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func openSession(_ session: SessionDTO, gate: PermissionGate) async {
        isLoading = true
        activeSession = session
        attendees = []
        draftStatuses = [:]
        feedbackMessage = nil
        errorMessage = nil
        defer { isLoading = false }

        do {
            let list = try await api.listSessionAttendees(sessionId: session.id)
            attendees = list
            draftStatuses = Dictionary(uniqueKeysWithValues: list.map { ($0.enrollmentId, $0.attendanceStatus ?? "present") })
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }

        if gate.canRescheduleOrSubstitute && tutors.isEmpty {
            if let page = try? await api.listTutors() {
                tutors = page.items
            }
        }
    }

    public func closeActiveSession() {
        activeSession = nil
        attendees = []
        draftStatuses = [:]
        feedbackMessage = nil
        errorMessage = nil
    }

    public func setDraftStatus(enrollmentId: String, status: String) {
        guard Self.validStatuses.contains(status) else { return }
        draftStatuses[enrollmentId] = status
    }

    public func markAllPresent() {
        draftStatuses = Dictionary(uniqueKeysWithValues: attendees.map { ($0.enrollmentId, "present") })
    }

    public func submitBulkAttendance(gate: PermissionGate) async -> Bool {
        guard gate.canRecordAttendance else {
            errorMessage = "Anda tidak memiliki izin mencatat absensi."
            return false
        }
        guard let session = activeSession else { return false }
        let items = draftStatuses.map { BulkAttendanceItem(enrollmentId: $0.key, status: $0.value) }
        guard !items.isEmpty else { return false }

        isLoading = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isLoading = false }

        do {
            let response = try await api.submitBulkAttendance(BulkAttendanceRequest(sessionId: session.id, items: items))
            feedbackMessage = "Absensi tersimpan: \(response.attendances.count)/\(items.count) siswa."
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func reschedule(session: SessionDTO, request: RescheduleSessionRequest, gate: PermissionGate) async -> Bool {
        guard gate.canEditSession(session) else {
            errorMessage = "Aksi reschedule tidak tersedia untuk sesi atau izin Anda."
            return false
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let updated = try await api.rescheduleSession(sessionId: session.id, request: request)
            activeSession = updated
            feedbackMessage = "Jadwal sesi berhasil diperbarui."
            await loadMySessions(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func assignSubstitute(session: SessionDTO, tutorId: String, gate: PermissionGate) async -> Bool {
        guard gate.canEditSession(session) else {
            errorMessage = "Aksi guru pengganti membutuhkan izin schedule:update dan member:read."
            return false
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let updated = try await api.assignSubstituteTutor(sessionId: session.id, tutorId: tutorId)
            activeSession = updated
            feedbackMessage = "Guru pengganti berhasil diperbarui."
            await loadMySessions(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func clear() {
        sessions = []
        activeSession = nil
        attendees = []
        draftStatuses = [:]
        tutors = []
        feedbackMessage = nil
        errorMessage = nil
    }

    private static func dateRange(for filter: SessionDateFilter) -> (String?, String?) {
        guard filter != .all else { return (nil, nil) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = KelolaKelasFormatters.wibTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        let today = Date()
        switch filter {
        case .all: return (nil, nil)
        case .today:
            let s = formatter.string(from: today)
            return (s, s)
        case .week:
            let end = Calendar(identifier: .gregorian).date(byAdding: .day, value: 6, to: today) ?? today
            return (formatter.string(from: today), formatter.string(from: end))
        }
    }
}
