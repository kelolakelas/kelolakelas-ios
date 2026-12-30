import Foundation
import XCTest
@testable import KelolaKelasCore

final class DeepLinkPushAndFormatterTests: XCTestCase {
    @MainActor
    func testDeepLinkParsingAndPendingRoute() {
        let router = DeepLinkRouter()

        let resetURL = URL(string: "https://www.kelolakelas.com/reset-password?token=abc123")!
        XCTAssertTrue(router.handle(resetURL, isAuthenticated: false))
        XCTAssertEqual(router.activeRoute, .resetPassword(token: "abc123"))

        let chatURL = URL(string: "https://www.kelolakelas.com/dashboard/parent/chat?conversation_id=conv-9")!
        XCTAssertTrue(router.handle(chatURL, isAuthenticated: false))
        XCTAssertEqual(router.pendingProtectedRoute, .parentChat(conversationId: "conv-9"))

        router.consumePendingRouteIfAuthenticated()
        XCTAssertEqual(router.activeRoute, .parentChat(conversationId: "conv-9"))
        XCTAssertNil(router.pendingProtectedRoute)

        let inviteURL = URL(string: "https://kelolakelas.com/invitations/tok-xyz")!
        XCTAssertEqual(DeepLinkParser.parse(inviteURL), .invitation(token: "tok-xyz"))

        let enrollURL = URL(string: "kelolakelas://dashboard/parent/enrollments?enrollment_id=enr-1")!
        XCTAssertEqual(DeepLinkParser.parse(enrollURL), .parentEnrollments(enrollmentId: "enr-1"))

        let foreignURL = URL(string: "https://evil.example.com/reset-password?token=bad")!
        XCTAssertNil(DeepLinkParser.parse(foreignURL))
    }

    func testPushTokenQueuedBeforeLoginAndSyncedAfterGrant() async {
        let api = MockPushAPI()
        let manager = PushRegistrationManager(api: api, appVersion: "1.2.3")

        await manager.onDeviceTokenReceived("apns-token-0123456789", isAuthenticated: false)
        XCTAssertEqual(api.registeredPayloads.count, 0)

        await manager.updatePermissionStatus(.denied, isAuthenticated: true)
        XCTAssertEqual(api.registeredPayloads.count, 0)

        await manager.updatePermissionStatus(.granted, isAuthenticated: true)
        XCTAssertEqual(api.registeredPayloads.count, 1)
        XCTAssertEqual(api.registeredPayloads.first?.platform, "ios")
        XCTAssertEqual(api.registeredPayloads.first?.provider, "apns")
        XCTAssertEqual(api.registeredPayloads.first?.appVersion, "1.2.3")

        await manager.unregisterBeforeLogout()
        XCTAssertEqual(api.unregisterCalls, ["apns-token-0123456789"])
    }

    func testWIBAndRupiahFormatters() {
        let date = KelolaKelasFormatters.parseRFC3339("2026-12-30T10:15:00Z")
        XCTAssertNotNil(date)
        XCTAssertEqual(KelolaKelasFormatters.formatDateTimeWIB(date!), "30 Des 2026, 17:15 WIB")
        XCTAssertEqual(KelolaKelasFormatters.formatRupiah(150_000), "Rp 150.000")
        XCTAssertEqual(KelolaKelasFormatters.formatRupiah(-50_000), "-Rp 50.000")
    }

    func testIndonesianErrorMapping() {
        XCTAssertEqual(
            ErrorMapper.userMessage(for: .unauthorized("Invalid email or password")),
            "Email atau kata sandi salah."
        )
        XCTAssertEqual(
            ErrorMapper.userMessage(for: .sessionExpired),
            "Sesi Anda telah berakhir. Silakan masuk kembali."
        )
        XCTAssertEqual(
            ErrorMapper.userMessage(for: .networkUnavailable),
            "Tidak dapat terhubung ke server. Periksa koneksi internet Anda."
        )
    }
}
