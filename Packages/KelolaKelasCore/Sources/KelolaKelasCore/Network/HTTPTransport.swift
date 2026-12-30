import Foundation

public struct HTTPResponseData: Sendable {
    public let statusCode: Int
    public let headers: [String: String]
    public let body: Data

    public init(statusCode: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
    }
}

public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> HTTPResponseData
}

public final class URLSessionTransport: HTTPTransport, @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func send(_ request: URLRequest) async throws -> HTTPResponseData {
        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw APIError.networkUnavailable
            }
            var normalizedHeaders: [String: String] = [:]
            for (key, value) in httpResponse.allHeaderFields {
                normalizedHeaders[String(describing: key).lowercased()] = String(describing: value)
            }
            return HTTPResponseData(
                statusCode: httpResponse.statusCode,
                headers: normalizedHeaders,
                body: data
            )
        } catch is CancellationError {
            throw APIError.cancelled
        } catch let error as URLError {
            if error.code == .cancelled {
                throw APIError.cancelled
            }
            throw APIError.networkUnavailable
        } catch let apiError as APIError {
            throw apiError
        } catch {
            throw APIError.networkUnavailable
        }
    }
}
