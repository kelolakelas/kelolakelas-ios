import SwiftUI
import CoreImage.CIFilterBuiltins
import KelolaKelasCore

struct GuestCatalogView: View {
    @StateObject private var controller: PublicCatalogController
    let initialClassId: String?
    let initialTenantId: String?
    let onClose: () -> Void

    init(apiClient: APIClient, initialClassId: String?, initialTenantId: String?, onClose: @escaping () -> Void) {
        _controller = StateObject(wrappedValue: PublicCatalogController(api: apiClient))
        self.initialClassId = initialClassId
        self.initialTenantId = initialTenantId
        self.onClose = onClose
    }

    var body: some View {
        NavigationStack {
            CatalogFlowContent(
                controller: controller,
                students: [],
                isAuthenticatedParent: false,
                initialClassId: initialClassId,
                initialTenantId: initialTenantId,
                onRequireLogin: onClose,
                onCheckoutCompleted: {}
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Tutup", action: onClose)
                }
            }
        }
    }
}

struct CatalogFlowContent: View {
    @ObservedObject var controller: PublicCatalogController
    let students: [StudentDTO]
    let isAuthenticatedParent: Bool
    var initialClassId: String?
    var initialTenantId: String?
    var onRequireLogin: () -> Void = {}
    var onCheckoutCompleted: () -> Void = {}

    @State private var searchText = ""

    var body: some View {
        Group {
            if let detail = controller.activeDetail {
                CatalogClassDetailView(
                    controller: controller,
                    detail: detail,
                    students: students,
                    isAuthenticatedParent: isAuthenticatedParent,
                    onRequireLogin: onRequireLogin,
                    onCheckoutCompleted: onCheckoutCompleted
                )
            } else if let tenant = controller.publicTenant {
                List {
                    Section {
                        Text(tenant.name).font(.headline)
                        if let addr = tenant.address, !addr.isEmpty {
                            Text(addr).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    Section("Kelas yang Dibuka") {
                        if controller.tenantClasses.isEmpty {
                            EmptyStateCard(title: "Belum ada kelas terpublikasi")
                        } else {
                            ForEach(controller.tenantClasses) { item in
                                Button {
                                    Task { await controller.openClassDetail(id: item.id) }
                                } label: {
                                    CatalogRow(item: item)
                                }
                            }
                        }
                    }
                }
                .navigationTitle(tenant.name)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Kembali") { controller.closePublicTenant() }
                    }
                }
            } else {
                List {
                    Section {
                        HStack {
                            TextField("Cari kelas atau lembaga", text: $searchText)
                                .onSubmit { Task { await controller.loadCatalog(page: 1, search: searchText) } }
                            Button {
                                Task { await controller.loadCatalog(page: 1, search: searchText) }
                            } label: {
                                Image(systemName: "magnifyingglass")
                            }
                        }
                        Picker("Tipe", selection: Binding(
                            get: { controller.typeFilter ?? "" },
                            set: { newVal in
                                Task { await controller.loadCatalog(page: 1, typeFilter: .some(newVal.isEmpty ? nil : newVal)) }
                            }
                        )) {
                            Text("Semua").tag("")
                            Text("Grup").tag("group")
                            Text("Privat").tag("private")
                        }
                        .pickerStyle(.segmented)
                        Picker("Urutkan", selection: Binding(
                            get: { controller.sort },
                            set: { newVal in Task { await controller.loadCatalog(page: 1, sort: newVal) } }
                        )) {
                            Text("Terbaru").tag("newest")
                            Text("Termurah").tag("price_asc")
                            Text("Termahal").tag("price_desc")
                            Text("A–Z").tag("name_asc")
                        }
                    }

                    if let err = controller.errorMessage {
                        Section { FeedbackBanner(message: err, isError: true) }
                    }

                    if !controller.catalogOpen {
                        EmptyStateCard(title: "Katalog sedang ditutup sementara")
                    } else if controller.items.isEmpty && !controller.isLoading {
                        EmptyStateCard(title: "Tidak ada kelas ditemukan")
                    } else {
                        Section {
                            ForEach(controller.items) { item in
                                Button {
                                    Task { await controller.openClassDetail(id: item.id) }
                                } label: {
                                    CatalogRow(item: item)
                                }
                            }
                            PaginationFooter(hasMore: controller.hasMore, isLoading: controller.isLoading) {
                                Task { await controller.loadCatalog(page: controller.page + 1) }
                            }
                        }
                    }
                }
                .navigationTitle("Katalog Kelas")
                .refreshable { await controller.loadCatalog(page: 1) }
            }
        }
        .task {
            if let initialClassId {
                await controller.openClassDetail(id: initialClassId)
            } else if let initialTenantId {
                await controller.openPublicTenant(id: initialTenantId)
            } else if controller.items.isEmpty {
                await controller.loadCatalog(page: 1)
            }
        }
    }
}

private struct CatalogRow: View {
    let item: CatalogItemDTO

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                StatusBadge(item.isPrivate ? "Privat" : "Grup", tone: item.isPrivate ? .warning : .success)
                Spacer()
                Text(KelolaKelasFormatters.formatRupiah(item.price)).font(.subheadline.bold())
            }
            Text(item.name).font(.headline).foregroundStyle(.primary)
            Text("\(item.tenantName) • \(item.categoryName)").font(.caption).foregroundStyle(.secondary)
            if !item.descriptionText.isEmpty {
                Text(item.descriptionText).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct CatalogClassDetailView: View {
    @ObservedObject var controller: PublicCatalogController
    let detail: CatalogItemDTO
    let students: [StudentDTO]
    let isAuthenticatedParent: Bool
    let onRequireLogin: () -> Void
    let onCheckoutCompleted: () -> Void

    @State private var showCheckoutSheet = false
    @State private var showPrivateRequestSheet = false
    @State private var showSafari = false
    @State private var safariURL: URL?

    var body: some View {
        List {
            if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
            if let msg = controller.feedbackMessage { FeedbackBanner(message: msg, isError: false) }

            Section {
                HStack {
                    StatusBadge(detail.isPrivate ? "Privat" : "Grup", tone: detail.isPrivate ? .warning : .success)
                    StatusBadge(detail.categoryName, tone: .neutral)
                }
                Text(detail.name).font(.title3.bold())
                Text(KelolaKelasFormatters.formatRupiah(detail.price)).font(.headline)
                Button("Lembaga: \(detail.tenantName) →") {
                    Task { await controller.openPublicTenant(id: detail.tenantId) }
                }
                if let addr = detail.tenantAddress, !addr.isEmpty {
                    Text(addr).font(.footnote).foregroundStyle(.secondary)
                }
                if !detail.descriptionText.isEmpty {
                    Text(detail.descriptionText).font(.body)
                }
                if detail.ratingCount > 0, let avg = detail.ratingAverage {
                    Label(String(format: "%.1f (%d ulasan)", avg, detail.ratingCount), systemImage: "star.fill")
                        .font(.footnote)
                }
            }

            if let payment = controller.lastCheckout?.payment {
                Section("Instruksi Pembayaran") {
                    Text("Total: \(KelolaKelasFormatters.formatRupiah(payment.grossAmount))").font(.headline)
                    if let va = payment.vaNumber, !va.isEmpty {
                        Text("Virtual Account: \(va)")
                        Button("Salin Nomor VA") { UIPasteboard.general.string = va }
                    }
                    if let qr = payment.qrString, !qr.isEmpty, let img = generateQRImage(from: qr) {
                        Image(uiImage: img)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 180, height: 180)
                    }
                    if payment.paymentMethod?.uppercased() == "VC",
                       let raw = payment.checkoutSessionUrl, let url = URL(string: raw) {
                        Button("Lanjutkan Bayar Kartu") {
                            safariURL = url
                            showSafari = true
                        }
                    }
                }
            }

            if !detail.isPrivate {
                Section("Jadwal Tersedia") {
                    ForEach(detail.schedules) { s in
                        HStack {
                            VStack(alignment: .leading) {
                                Text("\(dayOfWeekLabel(s.dayOfWeek)) • \(s.startTime.prefix(5))–\(s.endTime.prefix(5))")
                                if let loc = s.location, !loc.isEmpty {
                                    Text(loc).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            StatusBadge(s.isAvailable ? "Sisa \(s.availableSlots)" : "Penuh", tone: s.isAvailable ? .success : .danger)
                        }
                    }
                }
            }

            Section {
                if isAuthenticatedParent {
                    if students.isEmpty {
                        FeedbackBanner(message: "Tambahkan data anak di tab Akun terlebih dahulu.", isError: true)
                    } else if detail.isPrivate {
                        Button("Ajukan Jadwal Privat") { showPrivateRequestSheet = true }
                            .disabled(!detail.isEnrollable || controller.isLoading)
                    } else {
                        Button("Daftar & Bayar") { showCheckoutSheet = true }
                            .disabled(!detail.isEnrollable || !detail.schedules.contains(where: \.isAvailable) || controller.isLoading)
                    }
                } else {
                    Button("Masuk sebagai Orang Tua untuk Mendaftar", action: onRequireLogin)
                }
            }

            Section("Ulasan Kelas") {
                if controller.reviews.isEmpty {
                    Text("Belum ada ulasan").foregroundStyle(.secondary)
                } else {
                    ForEach(controller.reviews) { rev in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(repeating: "★", count: max(1, min(5, rev.rating))))
                            if !rev.comment.isEmpty { Text(rev.comment).font(.footnote) }
                        }
                    }
                    PaginationFooter(hasMore: controller.hasMoreReviews, isLoading: controller.isLoading) {
                        Task { await controller.loadMoreReviews() }
                    }
                }
            }
        }
        .navigationTitle(detail.name)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("Kembali") { controller.closeClassDetail() }
            }
        }
        .sheet(isPresented: $showCheckoutSheet) {
            GroupCheckoutSheet(controller: controller, detail: detail, students: students, onCompleted: onCheckoutCompleted)
        }
        .sheet(isPresented: $showPrivateRequestSheet) {
            PrivateScheduleRequestSheet(controller: controller, detail: detail, students: students, onCompleted: onCheckoutCompleted)
        }
        .sheet(isPresented: $showSafari) {
            if let safariURL { SafariWebView(url: safariURL) }
        }
    }

    private func generateQRImage(from string: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

private struct GroupCheckoutSheet: View {
    @ObservedObject var controller: PublicCatalogController
    let detail: CatalogItemDTO
    let students: [StudentDTO]
    let onCompleted: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var studentId = ""
    @State private var scheduleId = ""
    @State private var cycle = "monthly"
    @State private var method = "VA"
    @State private var voucher = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("Anak", selection: $studentId) {
                    ForEach(students) { s in Text(s.fullName).tag(s.id) }
                }
                Picker("Jadwal", selection: $scheduleId) {
                    ForEach(detail.schedules.filter(\.isAvailable)) { s in
                        Text("\(dayOfWeekLabel(s.dayOfWeek)) \(s.startTime.prefix(5))–\(s.endTime.prefix(5))").tag(s.id)
                    }
                }
                Picker("Siklus", selection: $cycle) {
                    Text("Bulanan").tag("monthly")
                    Text("Triwulan").tag("quarterly")
                    Text("Tahunan").tag("yearly")
                }
                Picker("Metode Bayar", selection: $method) {
                    Text("VA").tag("VA")
                    Text("QRIS (SP)").tag("SP")
                    Text("QRIS (NQ)").tag("NQ")
                    Text("Kartu (VC)").tag("VC")
                }
                Section("Voucher (opsional)") {
                    HStack {
                        TextField("Kode Voucher", text: $voucher)
                            .textInputAutocapitalization(.characters)
                        Button("Cek") {
                            Task { await controller.previewVoucher(classId: detail.id, code: voucher) }
                        }
                    }
                    if let prev = controller.voucherPreview {
                        FeedbackBanner(
                            message: "Diskon \(KelolaKelasFormatters.formatRupiah(prev.discountAmount)) • Total \(KelolaKelasFormatters.formatRupiah(prev.grossAmount))",
                            isError: false
                        )
                    }
                    if let err = controller.voucherError {
                        FeedbackBanner(message: err, isError: true)
                    }
                }
            }
            .navigationTitle("Daftar Kelas")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bayar") {
                        Task {
                            let ok = await controller.checkoutGroupClass(
                                classId: detail.id,
                                studentId: studentId,
                                scheduleId: scheduleId,
                                billingCycle: cycle,
                                paymentMethod: method,
                                voucherCode: voucher.isEmpty ? nil : voucher
                            ) != nil
                            if ok {
                                onCompleted()
                                dismiss()
                            }
                        }
                    }
                    .disabled(studentId.isEmpty || scheduleId.isEmpty)
                }
            }
            .onAppear {
                studentId = students.first?.id ?? ""
                scheduleId = detail.schedules.first(where: \.isAvailable)?.id ?? ""
            }
        }
    }
}

private struct PrivateScheduleRequestSheet: View {
    @ObservedObject var controller: PublicCatalogController
    let detail: CatalogItemDTO
    let students: [StudentDTO]
    let onCompleted: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var studentId = ""
    @State private var method = "VA"
    @State private var note = ""
    @State private var dayOfWeek = 1
    @State private var startTime = "16:00:00"
    @State private var endTime = "17:00:00"
    @State private var slots: [ScheduleSlotDTO] = []

    var body: some View {
        NavigationStack {
            Form {
                Picker("Anak", selection: $studentId) {
                    ForEach(students) { s in Text(s.fullName).tag(s.id) }
                }
                Section("Tambah Slot Usulan") {
                    Picker("Hari", selection: $dayOfWeek) {
                        ForEach(1...7, id: \.self) { d in Text(dayOfWeekLabel(d)).tag(d) }
                    }
                    TextField("Mulai (HH:MM:SS)", text: $startTime)
                    TextField("Selesai (HH:MM:SS)", text: $endTime)
                    Button("Tambah Slot") {
                        if let s = normalizeTime(startTime), let e = normalizeTime(endTime), e > s {
                            slots.append(ScheduleSlotDTO(dayOfWeek: dayOfWeek, startTime: s, endTime: e))
                        }
                    }
                }
                if !slots.isEmpty {
                    Section("Slot Terpilih") {
                        ForEach(Array(slots.enumerated()), id: \.offset) { idx, slot in
                            HStack {
                                Text("\(dayOfWeekLabel(slot.dayOfWeek)) \(slot.startTime.prefix(5))–\(slot.endTime.prefix(5))")
                                Spacer()
                                Button(role: .destructive) { slots.remove(at: idx) } label: {
                                    Image(systemName: "trash")
                                }
                            }
                        }
                    }
                }
                Picker("Metode Bayar", selection: $method) {
                    Text("VA").tag("VA")
                    Text("QRIS (SP)").tag("SP")
                    Text("QRIS (NQ)").tag("NQ")
                    Text("Kartu (VC)").tag("VC")
                }
                TextField("Catatan (opsional)", text: $note)
            }
            .navigationTitle("Usulan Jadwal Privat")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Batal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kirim") {
                        Task {
                            let ok = await controller.submitPrivateScheduleRequest(
                                classId: detail.id,
                                studentId: studentId,
                                billingCycle: "monthly",
                                paymentMethod: method,
                                slots: slots,
                                note: note.isEmpty ? nil : note
                            ) != nil
                            if ok {
                                onCompleted()
                                dismiss()
                            }
                        }
                    }
                    .disabled(studentId.isEmpty || slots.isEmpty)
                }
            }
            .onAppear { studentId = students.first?.id ?? "" }
        }
    }
}
