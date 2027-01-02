import SwiftUI
import KelolaKelasCore

struct TenantClassesView: View {
    @ObservedObject var controller: TenantClassesController
    let gate: PermissionGate

    @State private var showCreateClass = false
    @State private var showCategorySheet = false
    @State private var editingCategory: CategoryDTO?
    @State private var deleteClassTarget: ClassEntityDTO?

    var body: some View {
        Group {
            if let cls = controller.activeClass {
                TenantClassEditorView(controller: controller, cls: cls, gate: gate)
            } else {
                List {
                    if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
                    if let msg = controller.feedbackMessage { FeedbackBanner(message: msg, isError: false) }

                    Section("Kategori") {
                        if gate.canCreateCategories {
                            Button { editingCategory = nil; showCategorySheet = true } label: {
                                Label("Tambah Kategori", systemImage: "plus")
                            }
                        }
                        ForEach(controller.categories) { cat in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(cat.name).font(.headline)
                                    if !cat.descriptionText.isEmpty {
                                        Text(cat.descriptionText).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                if gate.canUpdateCategories {
                                    Button { editingCategory = cat; showCategorySheet = true } label: { Image(systemName: "pencil") }
                                }
                                if gate.canDeleteCategories {
                                    Button(role: .destructive) {
                                        Task { _ = await controller.deleteCategory(id: cat.id, gate: gate) }
                                    } label: { Image(systemName: "trash") }
                                }
                            }
                            .buttonStyle(.borderless)
                        }
                    }

                    Section("Daftar Kelas") {
                        if controller.classes.isEmpty && !controller.isLoading {
                            EmptyStateCard(title: "Belum ada kelas")
                        } else {
                            ForEach(controller.classes) { cls in
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack {
                                        Text(cls.name).font(.headline)
                                        Spacer()
                                        StatusBadge(cls.isPublished ? "Publik" : "Draf", tone: cls.isPublished ? .success : .neutral)
                                    }
                                    Text("\(cls.isPrivate ? "Privat" : "Grup") • \(KelolaKelasFormatters.formatRupiah(cls.price))").font(.caption)
                                    HStack {
                                        Button("Edit") { Task { await controller.openClassEditor(classId: cls.id, gate: gate) } }
                                        if gate.canUpdateClasses {
                                            Button(cls.isPublished ? "Sembunyikan" : "Publikasikan") {
                                                Task { _ = await controller.togglePublished(cls, gate: gate) }
                                            }
                                        }
                                        if gate.canDeleteClasses {
                                            Button("Hapus", role: .destructive) { deleteClassTarget = cls }
                                        }
                                    }
                                    .buttonStyle(.bordered)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }
                .navigationTitle("Kelas & Kategori")
                .toolbar {
                    if gate.canCreateClasses {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button { showCreateClass = true } label: { Image(systemName: "plus") }
                        }
                    }
                }
            }
        }
        .task { await controller.loadAll(gate: gate) }
        .sheet(isPresented: $showCategorySheet) {
            CategoryFormSheet(initial: editingCategory) { name, desc in
                Task {
                    if let cat = editingCategory {
                        _ = await controller.updateCategory(id: cat.id, name: name, description: desc, gate: gate)
                    } else {
                        _ = await controller.createCategory(name: name, description: desc, gate: gate)
                    }
                }
            }
        }
        .sheet(isPresented: $showCreateClass) {
            CreateClassSheet(categories: controller.categories, teachers: controller.teachers) { req in
                Task { _ = await controller.createClassWithCategory(req, gate: gate) }
            }
        }
        .alert("Hapus Kelas?", isPresented: Binding(get: { deleteClassTarget != nil }, set: { if !$0 { deleteClassTarget = nil } })) {
            Button("Hapus", role: .destructive) {
                if let target = deleteClassTarget { Task { _ = await controller.deleteClass(id: target.id, gate: gate) } }
                deleteClassTarget = nil
            }
            Button("Batal", role: .cancel) { deleteClassTarget = nil }
        }
    }
}

private struct TenantClassEditorView: View {
    @ObservedObject var controller: TenantClassesController
    let cls: ClassEntityDTO
    let gate: PermissionGate

    @State private var name = ""
    @State private var price = ""
    @State private var desc = ""
    @State private var enrollmentStatus = "open"
    @State private var showAddSchedule = false

    var body: some View {
        List {
            if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
            if let msg = controller.feedbackMessage { FeedbackBanner(message: msg, isError: false) }
            Section("Detail Kelas") {
                TextField("Nama Kelas", text: $name)
                TextField("Harga (IDR)", text: $price).keyboardType(.numberPad)
                TextField("Deskripsi", text: $desc, axis: .vertical).lineLimit(2...5)
                Picker("Status", selection: $enrollmentStatus) {
                    Text("open").tag("open")
                    Text("closed").tag("closed")
                    Text("full").tag("full")
                    Text("archived").tag("archived")
                }
                if gate.canUpdateClasses {
                    Button("Simpan Perubahan") {
                        Task {
                            _ = await controller.updateClass(
                                id: cls.id,
                                UpdateClassRequest(
                                    name: name,
                                    price: Int64(price),
                                    description: FlexibleTextValue.optional(from: desc),
                                    enrollmentStatus: enrollmentStatus
                                ),
                                gate: gate
                            )
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            Section("Jadwal") {
                if gate.canCreateSchedules && !cls.isPrivate {
                    Button("Tambah Jadwal Grup") { showAddSchedule = true }
                }
                ForEach(controller.activeClassSchedules) { s in
                    HStack {
                        VStack(alignment: .leading) {
                            Text("\(dayOfWeekLabel(s.dayOfWeek)) • \(s.startTime.prefix(5))–\(s.endTime.prefix(5))")
                            Text("Kapasitas: \(s.capacity) \(s.location ?? "")").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if gate.canDeleteSchedules {
                            Button(role: .destructive) {
                                Task { _ = await controller.deleteSchedule(classId: cls.id, scheduleId: s.id, gate: gate) }
                            } label: { Image(systemName: "trash") }
                        }
                    }
                }
            }
        }
        .navigationTitle(cls.name)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Kembali") { controller.closeClassEditor() }
            }
        }
        .onAppear {
            name = cls.name
            price = String(cls.price)
            desc = cls.descriptionText
            enrollmentStatus = cls.enrollmentStatus
        }
        .sheet(isPresented: $showAddSchedule) {
            AddScheduleSheet { item in
                Task { _ = await controller.addSchedule(classId: cls.id, item: item, gate: gate) }
            }
        }
    }
}

private struct CategoryFormSheet: View {
    let initial: CategoryDTO?
    let onSave: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var desc = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nama Kategori", text: $name)
                TextField("Deskripsi (opsional)", text: $desc)
            }
            .navigationTitle(initial == nil ? "Tambah Kategori" : "Edit Kategori")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") { onSave(name, desc); dismiss() }.disabled(name.isEmpty)
                }
            }
            .onAppear { name = initial?.name ?? ""; desc = initial?.descriptionText ?? "" }
        }
    }
}

private struct CreateClassSheet: View {
    let categories: [CategoryDTO]
    let teachers: [MemberDTO]
    let onCreate: (CreateClassWithCategoryRequest) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var useNewCategory = false
    @State private var categoryId = ""
    @State private var newCategoryName = ""
    @State private var name = ""
    @State private var type = "group"
    @State private var price = ""
    @State private var slotLimit = "1"
    @State private var desc = ""
    @State private var teacherId = ""

    var body: some View {
        NavigationStack {
            Form {
                Toggle("Buat Kategori Baru", isOn: $useNewCategory)
                if useNewCategory || categories.isEmpty {
                    TextField("Nama Kategori Baru", text: $newCategoryName)
                } else {
                    Picker("Kategori", selection: $categoryId) {
                        ForEach(categories) { c in Text(c.name).tag(c.id) }
                    }
                }
                TextField("Nama Kelas", text: $name)
                Picker("Tipe", selection: $type) {
                    Text("Grup").tag("group")
                    Text("Privat").tag("private")
                }
                .pickerStyle(.segmented)
                TextField("Harga (IDR)", text: $price).keyboardType(.numberPad)
                if type == "private" {
                    TextField("Batas Slot Disetujui", text: $slotLimit).keyboardType(.numberPad)
                }
                TextField("Deskripsi (opsional)", text: $desc)
                if !teachers.isEmpty {
                    Picker("Pengajar Utama", selection: $teacherId) {
                        ForEach(teachers) { t in Text(t.fullName).tag(t.id) }
                    }
                }
            }
            .navigationTitle("Buat Kelas Baru")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Buat") {
                        let createNew = useNewCategory || categories.isEmpty
                        onCreate(
                            CreateClassWithCategoryRequest(
                                categoryId: createNew ? nil : categoryId,
                                category: createNew ? CreateCategoryRequest(name: newCategoryName) : nil,
                                classPayload: NewClassPayload(
                                    name: name,
                                    type: type,
                                    price: Int64(price) ?? 0,
                                    description: FlexibleTextValue.optional(from: desc),
                                    privateSlotLimit: type == "private" ? max(1, Int(slotLimit) ?? 1) : nil
                                ),
                                teacherIds: teacherId.isEmpty ? [] : [teacherId]
                            )
                        )
                        dismiss()
                    }
                    .disabled(name.isEmpty || teacherId.isEmpty)
                }
            }
            .onAppear {
                categoryId = categories.first?.id ?? ""
                teacherId = teachers.first?.id ?? ""
                useNewCategory = categories.isEmpty
            }
        }
    }
}

private struct AddScheduleSheet: View {
    let onSave: (ScheduleItemRequest) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var dayOfWeek = 1
    @State private var startTime = "16:00:00"
    @State private var endTime = "17:00:00"
    @State private var capacity = "10"
    @State private var location = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("Hari", selection: $dayOfWeek) {
                    ForEach(1...7, id: \.self) { d in Text(dayOfWeekLabel(d)).tag(d) }
                }
                TextField("Mulai (HH:MM:SS)", text: $startTime)
                TextField("Selesai (HH:MM:SS)", text: $endTime)
                TextField("Kapasitas", text: $capacity).keyboardType(.numberPad)
                TextField("Lokasi (opsional)", text: $location)
            }
            .navigationTitle("Tambah Jadwal")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        onSave(
                            ScheduleItemRequest(
                                dayOfWeek: dayOfWeek,
                                startTime: normalizeTime(startTime) ?? "16:00:00",
                                endTime: normalizeTime(endTime) ?? "17:00:00",
                                capacity: max(1, Int(capacity) ?? 1),
                                location: location.isEmpty ? nil : location
                            )
                        )
                        dismiss()
                    }
                }
            }
        }
    }
}
