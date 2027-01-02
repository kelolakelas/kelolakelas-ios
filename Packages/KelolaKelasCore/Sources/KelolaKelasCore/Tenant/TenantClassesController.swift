import Foundation

@MainActor
public final class TenantClassesController: ObservableObject {
    @Published public private(set) var isLoading = false
    @Published public private(set) var categories: [CategoryDTO] = []
    @Published public private(set) var classes: [ClassEntityDTO] = []
    @Published public private(set) var teachers: [MemberDTO] = []
    @Published public private(set) var activeClass: ClassEntityDTO?
    @Published public private(set) var activeClassSchedules: [ClassScheduleDTO] = []
    @Published public var feedbackMessage: String?
    @Published public var errorMessage: String?

    private let api: APIClient
    private let idempotencyKeyGenerator: () -> String

    public init(api: APIClient, idempotencyKeyGenerator: @escaping () -> String = { UUID().uuidString }) {
        self.api = api
        self.idempotencyKeyGenerator = idempotencyKeyGenerator
    }

    public func loadAll(gate: PermissionGate) async {
        guard gate.canViewClasses else {
            errorMessage = "Anda tidak memiliki izin melihat daftar kelas."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let catPage = try await api.listCategories(page: 1, pageSize: 100)
            let clsPage = try await api.listClasses(page: 1, pageSize: 100)
            categories = catPage.items
            classes = clsPage.items
            if gate.canViewMembers, let memPage = try? await api.listMembers(page: 1, pageSize: 100, status: "active") {
                teachers = memPage.items.filter {
                    let r = $0.role?.name.lowercased() ?? ""
                    return r == "teacher" || r == "creator"
                }
            } else {
                teachers = []
            }
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func openClassEditor(classId: String, gate: PermissionGate) async {
        isLoading = true
        errorMessage = nil
        feedbackMessage = nil
        defer { isLoading = false }
        do {
            let detail = try await api.getClassDetail(id: classId)
            activeClass = detail
            if gate.canViewSessions {
                activeClassSchedules = (try? await api.listClassSchedules(classId: classId).items) ?? []
            } else {
                activeClassSchedules = []
            }
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
        }
    }

    public func closeClassEditor() {
        activeClass = nil
        activeClassSchedules = []
    }

    public func createCategory(name: String, description: String, gate: PermissionGate) async -> Bool {
        guard gate.canCreateCategories else { return false }
        do {
            _ = try await api.createCategory(CreateCategoryRequest(name: name, description: FlexibleTextValue.optional(from: description)))
            feedbackMessage = "Kategori berhasil dibuat."
            await loadAll(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func updateCategory(id: String, name: String, description: String, gate: PermissionGate) async -> Bool {
        guard gate.canUpdateCategories else { return false }
        do {
            _ = try await api.updateCategory(id: id, payload: UpdateCategoryRequest(name: name, description: FlexibleTextValue.optional(from: description)))
            feedbackMessage = "Kategori berhasil diperbarui."
            await loadAll(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func deleteCategory(id: String, gate: PermissionGate) async -> Bool {
        guard gate.canDeleteCategories else { return false }
        do {
            try await api.deleteCategory(id: id)
            feedbackMessage = "Kategori berhasil dihapus."
            await loadAll(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func createClassWithCategory(_ request: CreateClassWithCategoryRequest, gate: PermissionGate) async -> Bool {
        guard gate.canCreateClasses else { return false }
        do {
            _ = try await api.createClassWithCategory(request, idempotencyKey: idempotencyKeyGenerator())
            feedbackMessage = "Kelas baru berhasil dibuat."
            await loadAll(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func updateClass(id: String, _ request: UpdateClassRequest, gate: PermissionGate) async -> Bool {
        guard gate.canUpdateClasses else { return false }
        do {
            activeClass = try await api.updateClass(id: id, payload: request)
            feedbackMessage = "Kelas berhasil diperbarui."
            await loadAll(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func togglePublished(_ cls: ClassEntityDTO, gate: PermissionGate) async -> Bool {
        guard gate.canUpdateClasses else { return false }
        do {
            let updated = try await api.setClassPublished(id: cls.id, isPublished: !cls.isPublished)
            feedbackMessage = updated.isPublished ? "Kelas dipublikasikan." : "Kelas disembunyikan."
            await loadAll(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func deleteClass(id: String, gate: PermissionGate) async -> Bool {
        guard gate.canDeleteClasses else { return false }
        do {
            try await api.deleteClass(id: id)
            activeClass = nil
            feedbackMessage = "Kelas berhasil dihapus."
            await loadAll(gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func addSchedule(classId: String, item: ScheduleItemRequest, gate: PermissionGate) async -> Bool {
        guard gate.canCreateSchedules else { return false }
        do {
            _ = try await api.createSchedules(CreateSchedulesRequest(classId: classId, schedules: [item]))
            feedbackMessage = "Jadwal berhasil ditambahkan."
            await openClassEditor(classId: classId, gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func updateSchedulePermanent(classId: String, payload: PermanentScheduleUpdateRequest, gate: PermissionGate) async -> Bool {
        guard gate.canUpdateSchedules else { return false }
        do {
            _ = try await api.updateSchedulePermanent(payload)
            feedbackMessage = "Perubahan jadwal permanen tersimpan."
            await openClassEditor(classId: classId, gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func deleteSchedule(classId: String, scheduleId: String, gate: PermissionGate) async -> Bool {
        guard gate.canDeleteSchedules else { return false }
        do {
            try await api.deleteSchedule(id: scheduleId)
            feedbackMessage = "Jadwal berhasil dihapus."
            await openClassEditor(classId: classId, gate: gate)
            return true
        } catch {
            errorMessage = ErrorMapper.userMessage(for: error)
            return false
        }
    }

    public func clear() {
        categories = []
        classes = []
        teachers = []
        activeClass = nil
        activeClassSchedules = []
        feedbackMessage = nil
        errorMessage = nil
    }
}
