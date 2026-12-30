import Foundation
import XCTest
@testable import KelolaKelasCore

final class MockHTTPTransport: HTTPTransport, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) async throws -> HTTPResponseData

    private let lock = NSLock()
    private var recordedRequests: [URLRequest] = []
    private let handler: Handler

    init(handler: @escaping Handler) {
        self.handler = handler
    }

    func send(_ request: URLRequest) async throws -> HTTPResponseData {
        lock.lock()
        recordedRequests.append(request)
        lock.unlock()
        return try await handler(request)
    }

    var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recordedRequests
    }

    func count(path: String) -> Int {
        requests.filter { $0.url?.path == path }.count
    }
}

final class MockPushAPI: PushTokenAPIProtocol, @unchecked Sendable {
    private let lock = NSLock()
    var registeredPayloads: [PushTokenUpsertRequest] = []
    var unregisterCalls: [String?] = []
    var shouldFailUnregister = false

    func registerPushToken(_ payload: PushTokenUpsertRequest) async throws {
        lock.lock()
        registeredPayloads.append(payload)
        lock.unlock()
    }

    func unregisterPushToken(token: String?) async throws -> PushTokenDeleteResponse {
        lock.lock()
        unregisterCalls.append(token)
        let fail = shouldFailUnregister
        lock.unlock()
        if fail {
            throw APIError.networkUnavailable
        }
        return PushTokenDeleteResponse(revokedCount: 1)
    }
}

final class TokenRefreshAndAPIClientTests: XCTestCase {
    private func jsonResponse(_ status: Int, _ body: String) -> HTTPResponseData {
        HTTPResponseData(statusCode: status, body: Data(body.utf8))
    }

    func testFiveConcurrent401RequestsTriggerSingleRefresh() async throws {
        let store = InMemoryTokenStore(
            initial: StoredTokens(
                accessToken: "old-access",
                refreshToken: "old-refresh",
                sessionId: "sid-1"
            )
        )
        let transport = MockHTTPTransport { [weak self] request in
            let path = request.url?.path ?? ""
            if path == "/api/v1/auth/refresh" {
                try await Task.sleep(nanoseconds: 80_000_000)
                return self?.jsonResponse(
                    200,
                    """
                    {"status":"success","data":{"token":"new-access","tenant_id":"00000000-0000-0000-0000-000000000000","session_id":"sid-1","refresh_token":"new-refresh","access_expires_at":"2026-12-31T00:00:00Z","refresh_expires_at":"2027-01-30T00:00:00Z"}}
                    """
                ) ?? HTTPResponseData(statusCode: 500)
            }
            if request.value(forHTTPHeaderField: "Authorization") == "Bearer new-access" {
                return self?.jsonResponse(
                    200,
                    """
                    {"status":"success","data":{"user_id":"u-1","email":"parent@kelolakelas.com","first_name":"Budi","last_name":"Santoso","is_parent":true,"is_platform_admin":false,"membership_count":0,"has_multiple_memberships":false}}
                    """
                ) ?? HTTPResponseData(statusCode: 500)
            }
            return self?.jsonResponse(401, #"{"status":"error","message":"expired"}"#) ?? HTTPResponseData(statusCode: 401)
        }

        let client = APIClient(
            configuration: AppConfiguration(environment: .dev),
            tokenStore: store,
            transport: transport
        )

        let results = try await withThrowingTaskGroup(of: AuthMeResponse.self) { group in
            for _ in 0..<5 {
                group.addTask { try await client.fetchMe() }
            }
            var collected: [AuthMeResponse] = []
            for try await item in group {
                collected.append(item)
            }
            return collected
        }

        XCTAssertEqual(results.count, 5)
        XCTAssertEqual(transport.count(path: "/api/v1/auth/refresh"), 1)
        XCTAssertEqual(store.load()?.accessToken, "new-access")
        XCTAssertEqual(store.load()?.refreshToken, "new-refresh")
        // Ensure zero browser Origin headers ever left the client.
        for req in transport.requests {
            XCTAssertNil(req.value(forHTTPHeaderField: "Origin"))
        }
    }

    func testRefresh401ClearsStoreAndMarksSessionExpired() async {
        let store = InMemoryTokenStore(
            initial: StoredTokens(accessToken: "old-access", refreshToken: "revoked-refresh", sessionId: "sid-1")
        )
        let expiredFlag = LockedBool()
        let transport = MockHTTPTransport { [weak self] request in
            if request.url?.path == "/api/v1/auth/refresh" {
                return self?.jsonResponse(401, #"{"status":"error","message":"Invalid or expired refresh token"}"#) ?? HTTPResponseData(statusCode: 401)
            }
            return self?.jsonResponse(401, #"{"status":"error","message":"expired"}"#) ?? HTTPResponseData(statusCode: 401)
        }
        let client = APIClient(
            configuration: AppConfiguration(environment: .dev),
            tokenStore: store,
            transport: transport,
            onSessionExpired: { expiredFlag.setTrue() }
        )

        do {
            _ = try await client.fetchMe()
            XCTFail("Expected sessionExpired")
        } catch let error as APIError {
            XCTAssertEqual(error, .sessionExpired)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        XCTAssertNil(store.load())
        XCTAssertTrue(expiredFlag.value)
    }

    func testLogoutDuringInFlightRefreshWinsAndNeverRestoresToken() async {
        let store = InMemoryTokenStore(
            initial: StoredTokens(accessToken: "old-access", refreshToken: "old-refresh", sessionId: "sid-1")
        )
        let coordinator = TokenRefreshCoordinator(
            tokenStore: store,
            refreshExecutor: { _ in
                try await Task.sleep(nanoseconds: 120_000_000)
                return RefreshResponse(
                    token: "late-access",
                    tenantId: nil,
                    sessionId: "sid-1",
                    refreshToken: "late-refresh",
                    accessExpiresAt: nil,
                    refreshExpiresAt: nil
                )
            }
        )

        let refreshTask = Task {
            try await coordinator.refreshIfNeeded(failedAccessToken: "old-access")
        }
        try? await Task.sleep(nanoseconds: 25_000_000)
        await coordinator.invalidateForLogout()

        do {
            _ = try await refreshTask.value
            XCTFail("Expected cancelled error after logout")
        } catch let error as APIError {
            XCTAssertEqual(error, .cancelled)
        } catch is CancellationError {
            // Also acceptable if cancelled inside sleep.
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertNil(store.load())
    }

    func testRedactingLoggerScrubsTokens() {
        let jwt = "eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyX2lkIjoidTEifQ.abcdefghijklmnop"
        let hex64 = String(repeating: "a", count: 64)
        let raw = "Authorization: Bearer \(jwt) {\"refresh_token\":\"\(hex64)\"}"
        let safe = RedactingLogger.sanitize(raw)
        XCTAssertFalse(safe.contains(jwt))
        XCTAssertFalse(safe.contains(hex64))
        XCTAssertTrue(safe.contains("[REDACTED]"))
    }
}

final class LockedBool: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = false
    func setTrue() { lock.lock(); flag = true; lock.unlock() }
    var value: Bool { lock.lock(); defer { lock.unlock() }; return flag }
}
