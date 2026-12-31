import Foundation
import XCTest
@testable import KelolaKelasCore

private func tenantJSON(_ status: Int, _ body: String) -> HTTPResponseData {
    HTTPResponseData(statusCode: status, body: Data(body.utf8))
}

final class TenantOpsMvpTests: XCTestCase {
    func testPermissionGateEnforcesKel214AndFailClosed() {
        let nilGate = PermissionGate.from(nil)
        XCTAssertFalse(nilGate.canViewSessions)
        XCTAssertFalse(nilGate.canRecordAttendance)
        XCTAssertFalse(nilGate.canRescheduleOrSubstitute)

        let noMemberRead = PermissionGate.from(
            OwnMembershipResponse(memberId: "m1", roleId: "r1", roleName: "Teacher", permissions: ["schedule:read", "schedule:update", "attendance:create"])
        )
        XCTAssertTrue(noMemberRead.canViewSessions)
        XCTAssertTrue(noMemberRead.canRecordAttendance)
        XCTAssertFalse(noMemberRead.canRescheduleOrSubstitute)
        XCTAssertTrue(noMemberRead.missingMemberReadForSubstitute)

        let fullGate = PermissionGate.from(
            OwnMembershipResponse(memberId: "m1", roleId: "r1", roleName: "Admin", permissions: ["schedule:read", "schedule:update", "member:read", "enrollment:read", "enrollment:update", "chat:manage", "billing:read"])
        )
        XCTAssertTrue(fullGate.canEditSession(SessionDTO(id: "s1", status: "scheduled")))
        XCTAssertFalse(fullGate.canEditSession(SessionDTO(id: "s2", status: "cancelled")))
        XCTAssertTrue(fullGate.canSendPaymentLink)
    }

    @MainActor
    func testBulkAttendanceSubmitsAllItemsInSingleRequest() async {
        let bulkCalls = LockedInt()
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/v1/sessions/sess-1/attendees" {
                return tenantJSON(200, #"{"status":"success","data":[{"enrollment_id":"e1","first_name":"Ani"},{"enrollment_id":"e2","first_name":"Budi"}]}"#)
            }
            if path == "/api/v1/attendance/bulk", request.httpMethod == "POST" {
                bulkCalls.increment()
                return tenantJSON(201, #"{"status":"success","data":{"session_id":"sess-1","attendances":[{"id":"a1","enrollment_id":"e1","session_id":"sess-1","status":"present"},{"id":"a2","enrollment_id":"e2","session_id":"sess-1","status":"present"}]}}"#)
            }
            return tenantJSON(404, #"{"status":"error","message":"not found"}"#)
        }
        let store = InMemoryTokenStore(initial: StoredTokens(accessToken: "jwt", refreshToken: "ref"))
        let api = APIClient(configuration: AppConfiguration(environment: .production), tokenStore: store, transport: transport)
        let gate = PermissionGate.from(OwnMembershipResponse(memberId: "m1", roleId: "r1", roleName: "Teacher", permissions: ["schedule:read", "attendance:create"]))
        let controller = TeacherSessionsController(api: api)

        await controller.openSession(SessionDTO(id: "sess-1", status: "scheduled"), gate: gate)
        controller.markAllPresent()
        let saved = await controller.submitBulkAttendance(gate: gate)

        XCTAssertTrue(saved)
        XCTAssertEqual(bulkCalls.value, 1)
        XCTAssertEqual(controller.feedbackMessage, "Absensi tersimpan: 2/2 siswa.")
    }

    @MainActor
    func testPrivateSubsetApprovalEnforcesCapAndHandlesStale409() async {
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/v1/schedule-requests/req-2/approve" {
                return tenantJSON(409, #"{"status":"error","message":"proposal changed"}"#)
            }
            if path == "/api/v1/schedule-requests/req-2" {
                return tenantJSON(200, #"{"status":"success","data":{"id":"req-2","status":"pending","private_slot_limit":1,"slots":[{"day_of_week":2,"start_time":"15:00:00","end_time":"16:00:00"}]}}"#)
            }
            return tenantJSON(404, #"{"status":"error","message":"not found"}"#)
        }
        let store = InMemoryTokenStore(initial: StoredTokens(accessToken: "jwt", refreshToken: "ref"))
        let api = APIClient(configuration: AppConfiguration(environment: .production), tokenStore: store, transport: transport)
        let gate = PermissionGate.from(OwnMembershipResponse(memberId: "m1", roleId: "r1", roleName: "Admin", permissions: ["enrollment:read", "enrollment:update"]))
        let controller = TenantScheduleRequestsController(api: api)

        controller.openRequest(ScheduleRequestDTO(
            id: "req-1",
            status: "pending",
            privateSlotLimit: 1,
            slots: [
                ScheduleSlotDTO(dayOfWeek: 1, startTime: "14:00:00", endTime: "15:00:00"),
                ScheduleSlotDTO(dayOfWeek: 3, startTime: "14:00:00", endTime: "15:00:00"),
            ]
        ))
        XCTAssertFalse(controller.canSubmitApproval)
        controller.toggleSlotSelection(0)
        controller.toggleSlotSelection(1)
        XCTAssertEqual(controller.selectedSlotIndexes, [1])

        controller.openRequest(ScheduleRequestDTO(
            id: "req-2",
            status: "pending",
            privateSlotLimit: 2,
            slots: [
                ScheduleSlotDTO(dayOfWeek: 1, startTime: "14:00:00", endTime: "15:00:00"),
                ScheduleSlotDTO(dayOfWeek: 2, startTime: "14:00:00", endTime: "15:00:00"),
                ScheduleSlotDTO(dayOfWeek: 3, startTime: "14:00:00", endTime: "15:00:00"),
            ]
        ))
        controller.toggleSlotSelection(0)
        controller.toggleSlotSelection(1)
        controller.toggleSlotSelection(2)
        XCTAssertEqual(controller.selectedSlotIndexes, [0, 1])

        let approved = await controller.approveActiveRequest(gate: gate)
        XCTAssertFalse(approved)
        XCTAssertEqual(controller.activeRequest?.privateSlotLimit, 1)
        XCTAssertTrue(controller.selectedSlotIndexes.isEmpty)

        XCTAssertNil(TenantScheduleRequestsController.formatBadgeCount(0))
        XCTAssertEqual(TenantScheduleRequestsController.formatBadgeCount(42), "42")
        XCTAssertEqual(TenantScheduleRequestsController.formatBadgeCount(120), "99+")
    }

    func testCrossTenantPushRequiresExplicitSwitch() {
        let target = PushDeepLinkTarget.scheduleRequestDetail(requestId: "sr-1", tenantId: "ten-other")
        XCTAssertEqual(
            CrossTenantPushHandler.evaluate(target: target, activeTenantId: "ten-current"),
            .requireTenantSwitch(targetTenantId: "ten-other", target: target)
        )
        XCTAssertEqual(
            CrossTenantPushHandler.evaluate(target: target, activeTenantId: "ten-other"),
            .openDirectly
        )
    }
}
