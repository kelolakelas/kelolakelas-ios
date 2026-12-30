import Foundation

public enum APIError: Error, Sendable, Equatable {
    case unauthorized(String?)
    case sessionExpired
    case forbidden(String?)
    case notFound(String?)
    case conflict(String?)
    case rateLimited
    case serviceUnavailable(String?)
    case validation(String)
    case networkUnavailable
    case decoding
    case cancelled
    case server(Int, String?)

    public var isAuthFailure: Bool {
        switch self {
        case .unauthorized, .sessionExpired:
            return true
        default:
            return false
        }
    }

    public var isConnectivityFailure: Bool {
        if case .networkUnavailable = self { return true }
        return false
    }
}

public enum ErrorMapper {
    public static func fromHTTPStatus(_ statusCode: Int, serverMessage: String?) -> APIError {
        let message = serverMessage?.trimmingCharacters(in: .whitespacesAndNewlines)
        let nonEmpty = (message?.isEmpty == false) ? message : nil
        switch statusCode {
        case 400:
            return .validation(nonEmpty ?? "Permintaan tidak valid. Periksa kembali data Anda.")
        case 401:
            return .unauthorized(nonEmpty)
        case 403:
            return .forbidden(nonEmpty)
        case 404:
            return .notFound(nonEmpty)
        case 409:
            return .conflict(nonEmpty)
        case 429:
            return .rateLimited
        case 503:
            return .serviceUnavailable(nonEmpty)
        default:
            return .server(statusCode, nonEmpty)
        }
    }

    public static func userMessage(for error: Error) -> String {
        guard let apiError = error as? APIError else {
            if error is CancellationError {
                return "Permintaan dibatalkan."
            }
            return "Terjadi kesalahan. Silakan coba lagi."
        }
        return userMessage(for: apiError)
    }

    public static func userMessage(for error: APIError) -> String {
        switch error {
        case .sessionExpired:
            return "Sesi Anda telah berakhir. Silakan masuk kembali."
        case .unauthorized(let msg):
            if let lower = msg?.lowercased(), lower.contains("invalid email or password") {
                return "Email atau kata sandi salah."
            }
            return "Sesi tidak valid atau kredensial salah. Silakan masuk kembali."
        case .forbidden(let msg):
            if let lower = msg?.lowercased(), lower.contains("closed") {
                return "Pendaftaran tenant baru sedang ditutup sementara."
            }
            return "Anda tidak memiliki izin untuk melakukan tindakan ini."
        case .notFound:
            return "Data yang diminta tidak ditemukan."
        case .conflict(let msg):
            if let lower = msg?.lowercased(), lower.contains("email") {
                return "Email sudah terdaftar. Gunakan email lain atau masuk."
            }
            if let lower = msg?.lowercased(), lower.contains("session id required") {
                return "Sesi lama perlu diperbarui. Silakan masuk kembali."
            }
            return "Terjadi konflik data. Muat ulang dan coba lagi."
        case .rateLimited:
            return "Terlalu banyak percobaan. Tunggu sebentar lalu coba lagi."
        case .serviceUnavailable:
            return "Layanan sedang sibuk atau dalam pemeliharaan. Coba beberapa saat lagi."
        case .validation(let msg):
            if msg.lowercased().contains("invalid or expired reset token") {
                return "Tautan atur ulang kata sandi tidak valid atau sudah kedaluwarsa."
            }
            return msg
        case .networkUnavailable:
            return "Tidak dapat terhubung ke server. Periksa koneksi internet Anda."
        case .decoding:
            return "Format respons server tidak sesuai. Silakan coba lagi."
        case .cancelled:
            return "Permintaan dibatalkan."
        case .server:
            return "Terjadi gangguan pada server. Silakan coba beberapa saat lagi."
        }
    }
}

public enum RedactingLogger {
    private static let secretPatterns: [NSRegularExpression] = [
        try! NSRegularExpression(pattern: "(?i)(bearer\\s+)[A-Za-z0-9\\-._~+/]+=*"),
        try! NSRegularExpression(pattern: "(?i)(\"(?:token|refresh_token|access_token|ticket)\"\\s*:\\s*\")[^\"]+(\")"),
        try! NSRegularExpression(pattern: "\\beyJ[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,}\\b"),
        try! NSRegularExpression(pattern: "\\b[0-9a-fA-F]{64}\\b"),
    ]

    public static func sanitize(_ raw: String) -> String {
        var result = raw
        for (index, regex) in secretPatterns.enumerated() {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            switch index {
            case 0:
                result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "$1[REDACTED]")
            case 1:
                result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "$1[REDACTED]$2")
            default:
                result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "[REDACTED]")
            }
        }
        return result
    }
}
