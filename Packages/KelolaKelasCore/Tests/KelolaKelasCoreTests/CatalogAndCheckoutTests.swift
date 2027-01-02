import XCTest
@testable import KelolaKelasCore

private final class CheckoutCaptureBox: @unchecked Sendable {
    private let lock = NSLock()
    private var recordedIdemKeys: [String] = []
    private var checkoutCalls = 0

    func recordCheckoutAttempt(idempotencyKey: String) -> Int {
        lock.lock()
        defer { lock.unlock() }
        recordedIdemKeys.append(idempotencyKey)
        checkoutCalls += 1
        return checkoutCalls
    }

    var idempotencyKeys: [String] {
        lock.lock()
        defer { lock.unlock() }
        return recordedIdemKeys
    }
}

final class CatalogAndCheckoutTests: XCTestCase {
    @MainActor
    func testCatalogFlexibleDescriptionAndCheckoutIdempotencyHeader() async throws {
        let capture = CheckoutCaptureBox()

        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/v1/catalog/classes" {
                let body = """
                {"status":"success","data":{"catalog_open":true,"items":[{"id":"c1","tenant_id":"t1","tenant_name":"Bimbel Maju","category_id":"cat1","category_name":"Matematika","name":"Kelas Aljabar","description":{"text":"Belajar aljabar"},"type":"group","price":150000,"is_enrollable":true,"schedules":[]}],"pagination":{"page":1,"page_size":12,"total_items":1,"total_pages":1}}}
                """
                return HTTPResponseData(statusCode: 200, headers: [:], body: Data(body.utf8))
            }
            if path == "/api/v1/catalog/classes/c1/voucher-preview" {
                let body = """
                {"status":"error","message":"Voucher tidak valid","code":"voucher_rejected"}
                """
                return HTTPResponseData(statusCode: 422, headers: [:], body: Data(body.utf8))
            }
            if path == "/api/v1/catalog/classes/c1/enrollments" {
                let key = request.value(forHTTPHeaderField: "Idempotency-Key") ?? ""
                let count = capture.recordCheckoutAttempt(idempotencyKey: key)
                if count == 1 {
                    return HTTPResponseData(statusCode: 503, headers: [:], body: Data(#"{"status":"error","message":"temp"}"#.utf8))
                }
                let body = """
                {"status":"success","data":{"enrollment":{"id":"e1","tenant_id":"t1","student_id":"s1","class_id":"c1","status":"pending","billing_cycle":"monthly"},"payment":{"transaction_id":"tx1","gross_amount":150000,"status":"pending","payment_method":"VA","va_number":"1234567890"}}}
                """
                return HTTPResponseData(statusCode: 201, headers: [:], body: Data(body.utf8))
            }
            return HTTPResponseData(statusCode: 404, headers: [:], body: Data())
        }

        let client = APIClient(
            configuration: AppConfiguration(environment: .production),
            tokenStore: InMemoryTokenStore(initial: StoredTokens(accessToken: "jwt-p", refreshToken: "ref-p", sessionId: "s1")),
            transport: transport
        )

        let controller = PublicCatalogController(api: client, idempotencyKeyGenerator: { "idem-1" })
        await controller.loadCatalog(search: "aljabar")
        XCTAssertEqual(controller.items.count, 1)
        XCTAssertEqual(controller.items.first?.descriptionText, "Belajar aljabar")

        await controller.previewVoucher(classId: "c1", code: "BAD")
        XCTAssertEqual(controller.voucherError, "Voucher tidak valid")

        let first = await controller.checkoutGroupClass(classId: "c1", studentId: "s1", scheduleId: "sch1", billingCycle: "monthly", paymentMethod: "VA", voucherCode: nil)
        XCTAssertNil(first)
        let second = await controller.checkoutGroupClass(classId: "c1", studentId: "s1", scheduleId: "sch1", billingCycle: "monthly", paymentMethod: "VA", voucherCode: nil)
        XCTAssertNotNil(second)
        XCTAssertEqual(capture.idempotencyKeys, ["idem-1", "idem-1"])
    }

    func testHttp422AndDomainCodes() {
        let err = ErrorMapper.fromHTTPStatus(422, serverMessage: "Invalid voucher", code: "voucher_rejected")
        XCTAssertEqual(err.errorCode, "voucher_rejected")
        XCTAssertEqual(ErrorMapper.userMessage(for: err), "Invalid voucher")

        let dup = ErrorMapper.fromHTTPStatus(409, serverMessage: "dup", code: "duplicate_enrollment")
        XCTAssertEqual(ErrorMapper.userMessage(for: dup), "Siswa sudah memiliki pendaftaran aktif atau tertunda pada kelas ini.")
    }
}
