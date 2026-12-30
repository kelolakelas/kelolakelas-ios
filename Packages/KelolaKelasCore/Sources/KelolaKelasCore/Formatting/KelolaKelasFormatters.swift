import Foundation

public enum KelolaKelasFormatters {
    public static let wibTimeZone = TimeZone(identifier: "Asia/Jakarta")!
    public static let indonesianLocale = Locale(identifier: "id_ID")

    public static func parseRFC3339(_ raw: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: raw) {
            return date
        }
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: raw)
    }

    public static func formatDateWIB(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = indonesianLocale
        formatter.timeZone = wibTimeZone
        formatter.dateFormat = "dd MMM yyyy"
        return formatter.string(from: date)
    }

    public static func formatDateTimeWIB(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = indonesianLocale
        formatter.timeZone = wibTimeZone
        formatter.dateFormat = "dd MMM yyyy, HH:mm 'WIB'"
        return formatter.string(from: date)
    }

    public static func formatRupiah(_ amount: Int64) -> String {
        let isNegative = amount < 0
        let absAmount = abs(amount)
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = "."
        formatter.decimalSeparator = ","
        formatter.maximumFractionDigits = 0
        let digits = formatter.string(from: NSNumber(value: absAmount)) ?? String(absAmount)
        return isNegative ? "-Rp \(digits)" : "Rp \(digits)"
    }
}
