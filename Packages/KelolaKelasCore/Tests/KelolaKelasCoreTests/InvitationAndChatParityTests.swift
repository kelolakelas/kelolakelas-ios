import XCTest
@testable import KelolaKelasCore

final class InvitationAndChatParityTests: XCTestCase {
    func testInvitationVerifyAcceptAnd204Revoke() async throws {
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/v1/invitations/verify" {
                let body = """
                {"status":"success","data":{"id":"i1","tenant_id":"t1","role_id":"r1","email":"guru@test.com","token":"tok-1","tenant_name":"Bimbel Jaya","role_name":"Teacher","existing_account":true}}
                """
                return HTTPResponseData(statusCode: 200, body: Data(body.utf8), headers: [:])
            }
            if path == "/api/v1/invitations/accept" {
                let body = """
                {"status":"success","data":{"tenant_id":"t1","member_id":"m1","role_id":"r1"}}
                """
                return HTTPResponseData(statusCode: 200, body: Data(body.utf8), headers: [:])
            }
            if path == "/api/v1/invitations/i1", request.httpMethod == "DELETE" {
                return HTTPResponseData(statusCode: 204, body: Data(), headers: [:])
            }
            return HTTPResponseData(statusCode: 404, body: Data(), headers: [:])
        }

        let client = APIClient(
            configuration: AppConfiguration(environment: .production),
            tokenStore: InMemoryTokenStore(initial: StoredTokens(accessToken: "jwt-u", refreshToken: "ref-u", sessionId: "s1")),
            transport: transport
        )
        let controller = await InvitationController(api: client)
        await controller.verify(token: "tok-1")
        let tenantName = await controller.invitation?.tenantName
        XCTAssertEqual(tenantName, "Bimbel Jaya")
        let accepted = await controller.acceptExistingAccount()
        XCTAssertEqual(accepted?.tenantId, "t1")
        try await client.revokeInvitation(id: "i1")
    }

    func testChatChronologicalOrderAndInactiveInboxWsUpdate() async {
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/v1/chat/conversations" {
                let body = """
                {"status":"success","data":[{"id":"c1","tenant_id":"t1","kind":"staff","unread_count":0,"created_at":"2026-12-01T08:00:00Z"},{"id":"c2","tenant_id":"t1","kind":"report","unread_count":1,"created_at":"2026-12-01T09:00:00Z"}]}
                """
                return HTTPResponseData(statusCode: 200, body: Data(body.utf8), headers: [:])
            }
            if path == "/api/v1/chat/conversations/c1" {
                return HTTPResponseData(statusCode: 200, body: Data(#"{"status":"success","data":{"id":"c1","tenant_id":"t1","kind":"staff","unread_count":0}}"#.utf8), headers: [:])
            }
            if path == "/api/v1/chat/conversations/c1/messages" {
                let body = """
                {"status":"success","data":[{"id":"m2","conversation_id":"c1","sender_kind":"staff","body":"Kedua","created_at":"2026-12-01T10:02:00Z"},{"id":"m1","conversation_id":"c1","sender_kind":"parent","body":"Pertama","created_at":"2026-12-01T10:01:00Z"}]}
                """
                return HTTPResponseData(statusCode: 200, body: Data(body.utf8), headers: [:])
            }
            if path == "/api/v1/chat/conversations/c1/read" {
                return HTTPResponseData(statusCode: 200, body: Data(#"{"status":"success","data":null}"#.utf8), headers: [:])
            }
            return HTTPResponseData(statusCode: 404, body: Data(), headers: [:])
        }

        let client = APIClient(
            configuration: AppConfiguration(environment: .production),
            tokenStore: InMemoryTokenStore(initial: StoredTokens(accessToken: "jwt-u", refreshToken: "ref-u", sessionId: "s1")),
            transport: transport
        )
        let chat = await ChatController(api: client)
        await chat.loadInbox()
        await chat.openConversation("c1")
        let ids = await chat.messages.map(\.id)
        XCTAssertEqual(ids, ["m1", "m2"])

        let incoming = ChatMessageDTO(id: "m3", conversationId: "c2", senderUserId: "u9", senderKind: "staff", body: "Baru", createdAt: "2026-12-01T10:05:00Z")
        await chat.applyWsEvent(WsEventDTO(type: "message.created", conversationId: "c2", message: incoming, userId: nil, readAt: nil))
        let updatedUnread = await chat.conversations.first(where: { $0.id == "c2" })?.unreadCount
        XCTAssertEqual(updatedUnread, 2)
    }

    func testPlatformAdminRoutesToWebOnlyAndTeardownUnregisters() async {
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/v1/auth/me" {
                let body = """
                {"status":"success","data":{"user_id":"pa-1","email":"ops@kelolakelas.com","first_name":"Ops","last_name":"Admin","is_parent":false,"is_platform_admin":true,"membership_count":0,"has_multiple_memberships":false}}
                """
                return HTTPResponseData(statusCode: 200, body: Data(body.utf8), headers: [:])
            }
            if path == "/api/v1/auth/memberships" {
                return HTTPResponseData(statusCode: 200, body: Data(#"{"status":"success","data":[]}"#.utf8), headers: [:])
            }
            return HTTPResponseData(statusCode: 200, body: Data(#"{"status":"success","data":{"revoked_all":false}}"#.utf8), headers: [:])
        }

        let client = APIClient(
            configuration: AppConfiguration(environment: .production),
            tokenStore: InMemoryTokenStore(initial: StoredTokens(accessToken: "jwt-pa", refreshToken: "ref-pa", sessionId: "s1")),
            transport: transport
        )
        let manager = await SessionManager(apiClient: client)
        var calls = 0
        let token = await manager.registerTenantTeardown { calls += 1 }
        await manager.unregisterTenantTeardown(token)
        await manager.bootstrap()
        let state = await manager.state
        if case .platformAdminWebOnly = state {
            // expected
        } else {
            XCTFail("Expected platformAdminWebOnly, got \(state)")
        }
        await manager.logout()
        XCTAssertEqual(calls, 0)
    }
}
