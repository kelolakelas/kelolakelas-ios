import SwiftUI
import UIKit

enum StatusTone {
    case success, warning, danger, neutral
}

func statusTone(for status: String) -> StatusTone {
    switch status.lowercased() {
    case "paid", "active", "approved", "completed", "present", "open":
        return .success
    case "pending", "processing", "requested", "late", "excused", "suspended":
        return .warning
    case "failed", "expired", "cancelled", "rejected", "declined", "absent", "refunded", "dropped", "closed":
        return .danger
    default:
        return .neutral
    }
}

struct StatusBadge: View {
    let text: String
    let tone: StatusTone

    init(_ text: String, tone: StatusTone = .neutral) {
        self.text = text
        self.tone = tone
    }

    var body: some View {
        let (bg, fg): (Color, Color) = {
            switch tone {
            case .success: return (KelolaKelasColors.successBg, KelolaKelasColors.successText)
            case .warning: return (KelolaKelasColors.warningBg, KelolaKelasColors.warningText)
            case .danger: return (KelolaKelasColors.dangerBg, KelolaKelasColors.dangerText)
            case .neutral: return (Color(.secondarySystemFill), .secondary)
            }
        }()
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(bg)
            .foregroundStyle(fg)
            .clipShape(Capsule())
    }
}

struct FeedbackBanner: View {
    let message: String
    let isError: Bool

    var body: some View {
        Text(message)
            .font(.footnote.weight(.medium))
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isError ? KelolaKelasColors.dangerBg : KelolaKelasColors.successBg)
            .foregroundStyle(isError ? KelolaKelasColors.dangerText : KelolaKelasColors.successText)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct EmptyStateCard: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
    }
}

struct KelolaKelasBrandHeader: View {
    var subtitle: String?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "graduationcap.fill")
                .font(.title2)
                .foregroundStyle(KelolaKelasColors.forestInk)
                .frame(width: 44, height: 44)
                .background(KelolaKelasColors.brandLime)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text("KelolaKelas").font(.title2.bold())
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct PaginationFooter: View {
    let hasMore: Bool
    let isLoading: Bool
    var label: String = "Muat lebih banyak"
    let action: () -> Void

    var body: some View {
        if hasMore {
            Button(action: action) {
                HStack {
                    Spacer()
                    Text(isLoading ? "Memuat..." : label)
                    Spacer()
                }
            }
            .disabled(isLoading)
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

func dayOfWeekLabel(_ day: Int) -> String {
    switch day {
    case 1: return "Senin"
    case 2: return "Selasa"
    case 3: return "Rabu"
    case 4: return "Kamis"
    case 5: return "Jumat"
    case 6: return "Sabtu"
    case 7: return "Minggu"
    default: return "Hari \(day)"
    }
}

func attendanceStatusLabel(_ status: String) -> String {
    switch status.lowercased() {
    case "present": return "Hadir"
    case "late": return "Terlambat"
    case "excused": return "Izin"
    case "absent": return "Tidak Hadir"
    default: return status
    }
}

func normalizeTime(_ raw: String) -> String? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.range(of: #"^\d{2}:\d{2}:\d{2}$"#, options: .regularExpression) != nil {
        return trimmed
    }
    if trimmed.range(of: #"^\d{2}:\d{2}$"#, options: .regularExpression) != nil {
        return "\(trimmed):00"
    }
    return nil
}
