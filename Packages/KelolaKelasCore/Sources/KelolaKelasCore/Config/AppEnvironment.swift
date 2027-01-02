import Foundation

public enum AppEnvironment: String, CaseIterable, Sendable {
    case production

    public var apiBaseURL: URL {
        URL(string: "https://api.kelolakelas.com")!
    }

    public var webBaseURL: URL {
        URL(string: "https://www.kelolakelas.com")!
    }

    public var displayName: String { "Production" }

    public static func from(apiBaseURLString: String?, webBaseURLString: String? = nil) -> AppConfiguration {
        let trimmedAPI = apiBaseURLString?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let apiURL: URL
        if let url = URL(string: trimmedAPI), let scheme = url.scheme, scheme == "https" || scheme == "http", url.host != nil {
            apiURL = url
        } else {
            apiURL = URL(string: "https://api.kelolakelas.com")!
        }

        let trimmedWeb = webBaseURLString?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let webURL: URL
        if let url = URL(string: trimmedWeb), let scheme = url.scheme, scheme == "https" || scheme == "http", url.host != nil {
            webURL = url
        } else {
            webURL = URL(string: "https://www.kelolakelas.com")!
        }

        return AppConfiguration(environment: .production, apiBaseURL: apiURL, webBaseURL: webURL)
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
