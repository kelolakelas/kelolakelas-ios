import Foundation

public enum AppEnvironment: String, CaseIterable, Sendable {
    case production

    public var apiBaseURL: URL {
        switch self {
        case .production:
            return URL(string: "https://api.kelolakelas.com")!
        }
    }

    public var webBaseURL: URL {
        URL(string: "https://www.kelolakelas.com")!
    }

    public var displayName: String {
        switch self {
        case .production: return "Production"
        }
    }

    public static func from(apiBaseURLString: String?) -> AppConfiguration {
        let trimmed = apiBaseURLString?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let url = URL(string: trimmed), let scheme = url.scheme, scheme == "https" || scheme == "http", url.host != nil {
            return AppConfiguration(
                environment: inferEnvironment(from: url),
                apiBaseURL: url,
                webBaseURL: URL(string: "https://www.kelolakelas.com")!
            )
        }
        return AppConfiguration(environment: .production)
    }

    private static func inferEnvironment(from _: URL) -> AppEnvironment {
        .production
    }
}

public struct AppConfiguration: Sendable, Equatable {
    public let environment: AppEnvironment
    public let apiBaseURL: URL
    public let webBaseURL: URL
    public let appVersion: String

    public init(
        environment: AppEnvironment = .production,
        apiBaseURL: URL? = nil,
        webBaseURL: URL? = nil,
        appVersion: String = "1.0.0"
    ) {
        self.environment = environment
        self.apiBaseURL = apiBaseURL ?? environment.apiBaseURL
        self.webBaseURL = webBaseURL ?? environment.webBaseURL
        self.appVersion = appVersion
    }
}
