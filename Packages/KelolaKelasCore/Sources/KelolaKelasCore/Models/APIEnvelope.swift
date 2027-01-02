import Foundation

public struct APIEnvelope<T: Decodable & Sendable>: Decodable, Sendable {
    public let status: String
    public let message: String?
    public let data: T?
    public let code: String?

    public init(status: String = "success", message: String? = nil, data: T? = nil, code: String? = nil) {
        self.status = status
        self.message = message
        self.data = data
        self.code = code
    }
}

public struct EmptyData: Decodable, Sendable {
    public init() {}
}
