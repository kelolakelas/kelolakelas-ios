import Foundation
import XCTest
@testable import KelolaKelasCore

private func parentJSON(_ status: Int, _ body: String) -> HTTPResponseData {
    HTTPResponseData(statusCode: status, body: Data(body.utf8))
}

final class LockedInt: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = 0
    @discardableResult
    func increment() -> Int { lock.withLock { storage += 1; return storage } }
    var value: Int { lock.withLock { storage } }
}

final class LockedStrings: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    func append(_ value: String) { lock.withLock { storage.append(value) } }
    var values: [String] { lock.withLock { storage } }
}

final class MockWSConnection: ChatWebSocketConnection, @unchecked Sendable {
    let closedCount: LockedInt
    init(closedCount: LockedInt) { self.closedCount = closedCount }
    func close() { closedCount.increment() }
}

final class MockWSTransport: ChatWebSocketTransport, @unchecked Sendable {
    let connectedURLs = LockedStrings()
    let closedCount = LockedInt()

    func connect(
        url: URL,
        onEvent: @escaping @Sendable (WsEventDTO) -> Void,
        onClose: @escaping @Sendable (Int) -> Void
    ) -> ChatWebSocketConnection {
        connectedURLs.append(url.absoluteString)
        return MockWSConnection(closedCount: closedCount)
    }
}

final class ParentMvpTests: XCTestCase {
    @MainActor
    func testStudentDobValidationRejectsFutureDateWIB() {
        let store = InMemoryTokenStore(initial: StoredTokens(accessToken: "jwt", refreshToken: "ref"))
        let api = APIClient(
            configuration: AppConfiguration(environment: .production),
            tokenStore: store,
            transport: MockHTTPTransport { _ in parentJSON(200, #"{"status":"success","data":{"items":[],"pagination":{}}}"#) }
        )
        let controller = ParentStudentsController(api: api, todayWIBStringProvider: { "2026-12-30" })
        XCTAssertNotNil(controller.validateDateOfBirth("2026-12-31"))
        XCTAssertNil(controller.validateDateOfBirth("2026-12-30"))
        XCTAssertNil(controller.validateDateOfBirth("2015-05-10"))
        XCTAssertNotNil(controller.validateDateOfBirth("invalid"))
    }

    func testAttendanceSummaryCountsAllStatuses() {
        let summary = ParentProgressController.summarizeAttendance([
            AttendanceDTO(id: "1", enrollmentId: "e1", sessionId: "s1", status: "present"),
            AttendanceDTO(id: "2", enrollmentId: "e1", sessionId: "s2", status: "present"),
            AttendanceDTO(id: "3", enrollmentId: "e1", sessionId: "s3", status: "late"),
            AttendanceDTO(id: "4", enrollmentId: "e1", sessionId: "s4", status: "excused"),
            AttendanceDTO(id: "5", enrollmentId: "e1", sessionId: "s5", status: "absent"),
        ])
        XCTAssertEqual(summary, AttendanceSummary(present: 2, late: 1, excused: 1, absent: 1))
        XCTAssertEqual(summary.total, 5)
    }

    func testBillingSelectsLatestByUpdatedAtAndGuardsExpiry() {
        let enrollment = EnrollmentDTO(id: "enr-1", status: "active", billingCycle: "monthly")
        let older = BillingTransactionDTO(id: "tx-old", enrollmentId: "enr-1", grossAmount: 150_000, status: "paid", updatedAt: "2026-11-01T10:00:00Z")
        let renewal = BillingTransactionDTO(
            id: "tx-new",
            enrollmentId: "enr-1",
            grossAmount: 150_000,
            status: "pending",
            paymentMethod: "VA",
            vaNumber: "1234567890",
            invoiceExpiresAt: "2026-12-30T09:00:00Z",
            updatedAt: "2026-12-30T08:00:00Z"
        )
        let after = ParentBillingController.combine(
            enrollments: [enrollment],
            transactions: [older, renewal],
            now: KelolaKelasFormatters.parseRFC3339("2026-12-30T10:00:00Z")!
        )[0]
        XCTAssertEqual(after.latestTransaction?.id, "tx-new")
        XCTAssertTrue(after.isRenewal)
        XCTAssertEqual(after.label, "Tagihan perpanjangan")
        XCTAssertFalse(after.hasNativeVA)

        let before = ParentBillingController.combine(
            enrollments: [enrollment],
            transactions: [older, renewal],
            now: KelolaKelasFormatters.parseRFC3339("2026-12-30T08:30:00Z")!
        )[0]
        XCTAssertTrue(before.hasNativeVA)
    }

    @MainActor
    func testChatRetainsClientMessageIdAndBlocksNotificationSend() async {
        let capturedKeys = LockedStrings()
        let attempts = LockedInt()
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/v1/chat/conversations/conv-notif" {
                return parentJSON(200, #"{"status":"success","data":{"id":"conv-notif","tenant_id":"t1","kind":"notification","unread_count":1}}"#)
            }
            if path == "/api/v1/chat/conversations/conv-staff" {
                return parentJSON(200, #"{"status":"success","data":{"id":"conv-staff","tenant_id":"t1","kind":"staff","unread_count":0}}"#)
            }
            if path.hasSuffix("/messages"), request.httpMethod == "GET" {
                return parentJSON(200, #"{"status":"success","data":[]}"#)
            }
            if path.hasSuffix("/read") {
                return parentJSON(200, #"{"status":"success","data":null}"#)
            }
            if path == "/api/v1/chat/conversations/conv-staff/messages", request.httpMethod == "POST" {
                if let body = request.httpBody,
                   let obj = try? JSONDecoder().decode(SendMessageRequest.self, from: body) {
                    capturedKeys.append(obj.clientMessageId)
                }
                if attempts.increment() == 1 {
                    return parentJSON(503, #"{"status":"error","message":"down"}"#)
                }
                return parentJSON(201, #"{"status":"success","data":{"id":"m-1","conversation_id":"conv-staff","sender_kind":"parent","body":"Halo","client_message_id":"retry-1","created_at":"2026-12-30T10:00:00Z"}}"#)
            }
            return parentJSON(404, #"{"status":"error","message":"not found"}"#)
        }
        let store = InMemoryTokenStore(initial: StoredTokens(accessToken: "jwt", refreshToken: "ref"))
        let api = APIClient(configuration: AppConfiguration(environment: .production), tokenStore: store, transport: transport)
        var counter = 0
        let controller = ChatController(api: api, idGenerator: {
            counter += 1
            return "retry-\(counter)"
        })

        await controller.openConversation("conv-notif")
        XCTAssertFalse(controller.canComposeInActiveConversation)
        let notifSend = await controller.sendText(conversationId: "conv-notif", rawText: "balas")
        XCTAssertFalse(notifSend)

        await controller.openConversation("conv-staff")
        let first = await controller.sendText(conversationId: "conv-staff", rawText: "Halo")
        let second = await controller.sendText(conversationId: "conv-staff", rawText: "Halo")
        XCTAssertFalse(first)
        XCTAssertTrue(second)
        XCTAssertEqual(capturedKeys.values, ["retry-1", "retry-1"])
        let overlong = await controller.sendText(conversationId: "conv-staff", rawText: String(repeating: "x", count: 2001))
        XCTAssertFalse(overlong)
    }

    func testWebSocketLifecycleCatchUpAndFreshTicket() async {
        let ticketCounter = LockedInt()
        let catchUpCounter = LockedInt()
        let transport = MockWSTransport()
        let manager = ChatWebSocketManager(
            apiBaseURL: URL(string: "https://api.kelolakelas.com")!,
            mintTicket: { "ticket-\(ticketCounter.increment())" },
            restCatchUp: { catchUpCounter.increment() },
            transport: transport,
            onEvent: { _ in }
        )

        await manager.onForeground()
        await manager.onBackground()
        await manager.onForeground()

        XCTAssertEqual(catchUpCounter.value, 2)
        XCTAssertEqual(ticketCounter.value, 2)
        XCTAssertGreaterThanOrEqual(transport.closedCount.value, 1)
        XCTAssertEqual(
            transport.connectedURLs.values,
            [
                "wss://api.kelolakelas.com/api/v1/chat/ws?ticket=ticket-1",
                "wss://api.kelolakelas.com/api/v1/chat/ws?ticket=ticket-2",
            ]
        )
    }

    func testPushPayloadRouting() {
        XCTAssertEqual(
            ChatController.routeFromPushPayload(["kind": "chat_message", "conversation_id": "conv-1", "tenant_id": "ten-1"]),
            .chatConversation(conversationId: "conv-1", tenantId: "ten-1")
        )
        XCTAssertEqual(
            ChatController.routeFromPushPayload(["kind": "billing_paid", "transaction_id": "tx-9"]),
            .transactionDetail(transactionId: "tx-9")
        )
        XCTAssertEqual(
            ChatController.routeFromPushPayload(["kind": "schedule_request", "request_id": "sr-2", "tenant_id": "ten-2"]),
            .scheduleRequestDetail(requestId: "sr-2", tenantId: "ten-2")
        )
    }
}
