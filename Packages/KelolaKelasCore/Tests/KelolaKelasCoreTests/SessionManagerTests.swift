import Foundation
import XCTest
@testable import KelolaKelasCore

final class SessionManagerTests: XCTestCase {
    private static func json(_ status: Int, _ body: String) -> HTTPResponseData {
        HTTPResponseData(statusCode: status, body: Data(body.utf8))
    }

    @MainActor
    func testParentBootstrapSkipsMembershipEndpoints() async {
        let store = InMemoryTokenStore(
            initial: StoredTokens(accessToken: "parent-jwt", refreshToken: "ref-1", sessionId: "sid-1")
        )
        let transport = MockHTTPTransport { request in
            if request.url?.path == "/api/v1/auth/me" {
                return Self.json(
                    200,
                    """
                    {"status":"success","data":{"user_id":"p-1","email":"ibu@kelolakelas.com","first_name":"Siti","last_name":"Rahma","is_parent":true,"is_platform_admin":false,"membership_count":0,"has_multiple_memberships":false}}
                    """
                )
            }
            return Self.json(403, #"{"status":"error","message":"forbidden"}"#)
        }
        let client = APIClient(configuration: AppConfiguration(environment: .production), tokenStore: store, transport: transport)
        let manager = SessionManager(apiClient: client)

        await manager.bootstrap()

        guard case .parent(let user) = manager.state else {
            return XCTFail("Expected parent state, got \(manager.state)")
        }
        XCTAssertEqual(user.email, "ibu@kelolakelas.com")
        XCTAssertEqual(transport.count(path: "/api/v1/auth/memberships"), 0)
        XCTAssertEqual(transport.count(path: "/api/v1/members/me/membership"), 0)
    }

    @MainActor
    func testZeroMembershipsShowsExplicitEmptyState() async {
        let store = InMemoryTokenStore(
            initial: StoredTokens(accessToken: "staff-jwt", refreshToken: "ref-1", sessionId: "sid-1")
        )
        let transport = MockHTTPTransport { request in
            switch request.url?.path {
            case "/api/v1/auth/me":
                return Self.json(
                    200,
                    """
                    {"status":"success","data":{"user_id":"t-1","email":"guru@kelolakelas.com","first_name":"Andi","last_name":"Wijaya","is_parent":false,"is_platform_admin":false,"membership_count":0,"has_multiple_memberships":false}}
                    """
                )
            case "/api/v1/auth/memberships":
                return Self.json(200, #"{"status":"success","data":[]}"#)
            default:
                return Self.json(404, #"{"status":"error","message":"not found"}"#)
            }
        }
        let client = APIClient(configuration: AppConfiguration(environment: .production), tokenStore: store, transport: transport)
        let manager = SessionManager(apiClient: client)

        await manager.bootstrap()

        guard case .noActiveMemberships = manager.state else {
            return XCTFail("Expected noActiveMemberships, got \(manager.state)")
        }
    }

    @MainActor
    func testMembership503IsFailClosedAndRetryable() async {
        let store = InMemoryTokenStore(
            initial: StoredTokens(accessToken: "staff-jwt", refreshToken: "ref-1", sessionId: "sid-1")
        )
        let transport = MockHTTPTransport { request in
            switch request.url?.path {
            case "/api/v1/auth/me":
                return Self.json(
                    200,
                    """
                    {"status":"success","data":{"user_id":"t-1","email":"admin@kelolakelas.com","first_name":"Dina","last_name":"Putri","is_parent":false,"is_platform_admin":false,"tenant_id":"ten-1","membership_count":1,"has_multiple_memberships":false}}
                    """
                )
            case "/api/v1/auth/memberships":
                return Self.json(
                    200,
                    """
                    {"status":"success","data":[{"tenant_id":"ten-1","tenant_name":"Bimbel Maju","member_id":"mem-1","role_id":"role-1","role_name":"Admin"}]}
                    """
                )
            case "/api/v1/members/me/membership":
                return Self.json(503, #"{"status":"error","message":"unavailable"}"#)
            default:
                return Self.json(404, #"{"status":"error","message":"not found"}"#)
            }
        }
        let client = APIClient(configuration: AppConfiguration(environment: .production), tokenStore: store, transport: transport)
        let manager = SessionManager(apiClient: client)

        await manager.bootstrap()

        guard case .tenantOps(_, let memberships, let activeMembership, let errorMsg) = manager.state else {
            return XCTFail("Expected tenantOps state, got \(manager.state)")
        }
        XCTAssertEqual(memberships.count, 1)
        XCTAssertNil(activeMembership)
        XCTAssertNotNil(errorMsg)
    }

    @MainActor
    func testSwitchTenantRunsTeardownBeforeLoadingNewTenant() async {
        let store = InMemoryTokenStore(
            initial: StoredTokens(accessToken: "jwt-ten-1", refreshToken: "ref-1", sessionId: "sid-1")
        )
        var teardownCount = 0
        let transport = MockHTTPTransport { request in
            switch request.url?.path {
            case "/api/v1/auth/tenant":
                return Self.json(
                    200,
                    """
                    {"status":"success","data":{"token":"jwt-ten-2","session_id":"sid-1","access_expires_at":"2026-12-31T00:00:00Z","membership":{"tenant_id":"ten-2","tenant_name":"Les Hebat","member_id":"mem-2","role_id":"role-2","role_name":"Teacher"}}}
                    """
                )
            case "/api/v1/auth/me":
                return Self.json(
                    200,
                    """
                    {"status":"success","data":{"user_id":"t-1","email":"guru@kelolakelas.com","first_name":"Andi","last_name":"Wijaya","is_parent":false,"is_platform_admin":false,"tenant_id":"ten-2","membership_count":2,"has_multiple_memberships":true}}
                    """
                )
            case "/api/v1/auth/memberships":
                return Self.json(
                    200,
                    """
                    {"status":"success","data":[{"tenant_id":"ten-1","tenant_name":"Bimbel Maju","member_id":"mem-1","role_id":"role-1","role_name":"Admin"},{"tenant_id":"ten-2","tenant_name":"Les Hebat","member_id":"mem-2","role_id":"role-2","role_name":"Teacher"}]}
                    """
                )
            case "/api/v1/members/me/membership":
                return Self.json(
                    200,
                    """
                    {"status":"success","data":{"member_id":"mem-2","role_id":"role-2","role_name":"Teacher","permissions":["chat:manage"]}}
                    """
                )
            default:
                return Self.json(404, #"{"status":"error","message":"not found"}"#)
            }
        }
        let client = APIClient(configuration: AppConfiguration(environment: .production), tokenStore: store, transport: transport)
        let manager = SessionManager(apiClient: client)
        manager.registerTenantTeardown { teardownCount += 1 }

        await manager.switchTenant(to: "ten-2")

        XCTAssertEqual(teardownCount, 1)
        XCTAssertEqual(store.load()?.accessToken, "jwt-ten-2")
        guard case .tenantOps(let user, _, let active, nil) = manager.state else {
            return XCTFail("Expected clean tenantOps state, got \(manager.state)")
        }
        XCTAssertEqual(user.tenantId, "ten-2")
        XCTAssertEqual(active?.hasPermission("chat:manage"), true)
    }

    @MainActor
    func testNetworkErrorOnBootstrapPreservesTokens() async {
        let store = InMemoryTokenStore(
            initial: StoredTokens(accessToken: "valid-jwt", refreshToken: "ref-1", sessionId: "sid-1")
        )
        let transport = MockHTTPTransport { _ in
            throw APIError.networkUnavailable
        }
        let client = APIClient(configuration: AppConfiguration(environment: .production), tokenStore: store, transport: transport)
        let manager = SessionManager(apiClient: client)

        await manager.bootstrap()

        guard case .bootstrapError = manager.state else {
            return XCTFail("Expected bootstrapError, got \(manager.state)")
        }
        XCTAssertNotNil(store.load())
    }

    @MainActor
    func testOfflineLogoutStillClearsLocalTokens() async {
        let store = InMemoryTokenStore(
            initial: StoredTokens(accessToken: "valid-jwt", refreshToken: "ref-1", sessionId: "sid-1")
        )
        let transport = MockHTTPTransport { _ in
            throw APIError.networkUnavailable
        }
        let pushAPI = MockPushAPI()
        pushAPI.shouldFailUnregister = true
        let client = APIClient(configuration: AppConfiguration(environment: .production), tokenStore: store, transport: transport)
        let pushManager = PushRegistrationManager(api: pushAPI)
        let manager = SessionManager(apiClient: client, pushManager: pushManager)

        await manager.logout()

        XCTAssertNil(store.load())
        XCTAssertEqual(manager.state, .unauthenticated(message: nil))
    }
}
