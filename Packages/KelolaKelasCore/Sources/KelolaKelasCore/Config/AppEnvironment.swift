import Foundation

public enum AppEnvironment: String, CaseIterable, Sendable {
    case dev
    case staging
    case production

    public var apiBaseURL: URL {
        switch self {
        case .dev:
            return URL(string: "https://dev-api.kelolakelas.com")!
        case .staging:
            return URL(string: "https://staging-api.kelolakelas.com")!
        case .production:
            return URL(string: "https://api.kelolakelas.com")!
        }
    }

    public var webBaseURL: URL {
        URL(string: "https://www.kelolakelas.com")!
    }

    public var displayName: String {
        switch self {
        case .dev: return "Development"
        case .staging: return "Staging"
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
        return AppConfiguration(environment: .dev)
    }

    private static func inferEnvironment(from url: URL) -> AppEnvironment {
        let host = url.host?.lowercased() ?? ""
        if host.contains("dev-api") { return .dev }
        if host.contains("staging-api") { return .staging }
        return .production
    }
}

public struct AppConfiguration: Sendable, Equatable {
    public let environment: AppEnvironment
    public let apiBaseURL: URL
    public let webBaseURL: URL
    public let appVersion: String

    public init(
        environment: AppEnvironment = .dev,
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
