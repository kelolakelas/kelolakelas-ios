import Foundation

public struct PushTokenUpsertRequest: Codable, Sendable, Equatable {
    public let token: String
    public let platform: String
    public let provider: String
    public let appVersion: String?

    enum CodingKeys: String, CodingKey {
        case token
        case platform
        case provider
        case appVersion = "app_version"
    }

    public init(token: String, platform: String = "ios", provider: String = "apns", appVersion: String? = nil) {
        self.token = token
        self.platform = platform
        self.provider = provider
        self.appVersion = appVersion
    }
}

public struct PushTokenDeleteRequest: Codable, Sendable, Equatable {
    public let token: String?

    public init(token: String? = nil) {
        self.token = token
    }
}

public struct PushTokenDeleteResponse: Codable, Sendable, Equatable {
    public let revokedCount: Int

    enum CodingKeys: String, CodingKey {
        case revokedCount = "revoked_count"
    }
}
