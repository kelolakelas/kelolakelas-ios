import Foundation

@MainActor
public final class ParentStudentsController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var students: [StudentDTO] = []
    @Published public private(set) var activeStudentId: String?
    @Published public var errorMessage: String?

    private let api: APIClient
    private let todayWIBStringProvider: () -> String

    public init(
        api: APIClient,
        todayWIBStringProvider: @escaping () -> String = {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = KelolaKelasFormatters.wibTimeZone
            formatter.dateFormat = "yyyy-MM-dd"
            return formatter.string(from: Date())
        }
    ) {
        self.api = api
        self.todayWIBStringProvider = todayWIBStringProvider
    }

    public var activeStudent: StudentDTO? {
        students.first(where: { $0.id == activeStudentId }) ?? students.first
    }

    public var shouldShowStudentPicker: Bool {
        students.count > 1
    }

    public func validateDateOfBirth(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = KelolaKelasFormatters.wibTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        guard formatter.date(from: trimmed) != nil else {
            return "Format tanggal lahir harus YYYY-MM-DD."
        }
        let today = todayWIBStringProvider()
        if trimmed > today {
            return "Tanggal lahir tidak boleh di masa depan (WIB)."
        }
        return nil
    }

    public func loadStudents() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let page = try await api.listStudents()
            students = page.items
            if activeStudentId == nil || !students.contains(where: { $0.id == activeStudentId }) {
                activeStudentId = students.first?.id
            }
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func selectActiveStudent(_ id: String) {
        if students.contains(where: { $0.id == id }) {
            activeStudentId = id
        }
    }

    public func saveStudent(editingId: String?, request: StudentUpsertRequest) async -> Bool {
        if let dobError = validateDateOfBirth(request.dateOfBirth) {
            errorMessage = dobError
            return false
        }
        guard !request.firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "Nama depan anak wajib diisi."
            return false
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            if let editingId {
                _ = try await api.updateStudent(id: editingId, payload: request)
            } else {
                _ = try await api.createStudent(request)
            }
            await loadStudents()
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func deleteStudent(_ id: String) async -> Bool {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await api.deleteStudent(id: id)
            await loadStudents()
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func clear() {
        students = []
        activeStudentId = nil
        errorMessage = nil
    }
}
