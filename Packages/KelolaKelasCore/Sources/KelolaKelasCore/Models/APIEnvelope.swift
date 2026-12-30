import Foundation

public struct APIEnvelope<T: Decodable & Sendable>: Decodable, Sendable {
    public let status: String
    public let message: String?
    public let data: T?

    public init(status: String, message: String? = nil, data: T? = nil) {
        self.status = status
        self.message = message
        self.data = data
    }
}

public struct EmptyData: Decodable, Sendable, Equatable {
    public init() {}
}
