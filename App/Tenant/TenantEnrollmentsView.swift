import SwiftUI
import KelolaKelasCore

struct TenantEnrollmentsView: View {
    @ObservedObject var controller: TenantEnrollmentsController
    let gate: PermissionGate

    var body: some View {
        List {
            Picker("Status", selection: Binding(
                get: { controller.statusFilter },
                set: { s in Task { await controller.load(gate: gate, statusFilter: s, page: 1) } }
            )) {
                ForEach(TenantEnrollmentsController.statusFilters, id: \.self) { s in
                    Text(s.capitalized).tag(s)
                }
            }
            if let err = controller.errorMessage { FeedbackBanner(message: err, isError: true) }
            if controller.rows.isEmpty && !controller.isLoading {
                EmptyStateCard(title: "Belum ada pendaftaran siswa")
            } else {
                ForEach(controller.rows) { row in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(row.enrollment.student?.fullName ?? "Siswa #\(row.enrollment.studentId.prefix(6))").font(.headline)
                            Spacer()
                            StatusBadge(row.enrollment.status, tone: statusTone(for: row.enrollment.status))
                        }
                        Text(row.enrollment.classInfo?.name ?? "Kelas #\(row.enrollment.classId.prefix(6))").font(.caption)
                        if let tx = row.latestTransaction {
                            HStack {
                                Text(KelolaKelasFormatters.formatRupiah(tx.grossAmount)).font(.caption)
                                Spacer()
                                StatusBadge("Bayar: \(tx.status)", tone: statusTone(for: tx.status))
                            }
                        }
                    }
                }
                PaginationFooter(hasMore: controller.hasMore, isLoading: controller.isLoading) {
                    Task { await controller.load(gate: gate, page: controller.page + 1) }
                }
            }
        }
        .navigationTitle("Daftar Pendaftaran")
        .task { await controller.load(gate: gate) }
        .refreshable { await controller.load(gate: gate) }
    }
}
