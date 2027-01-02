import XCTest
@testable import KelolaKelasCore

final class CatalogAndCheckoutTests: XCTestCase {
    func testCatalogFlexibleDescriptionAndCheckoutIdempotencyHeader() async throws {
        let lock = NSLock()
        var recordedIdemKeys: [String] = []
        var checkoutCalls = 0

        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/v1/catalog/classes" {
                let body = """
                {"status":"success","data":{"catalog_open":true,"items":[{"id":"c1","tenant_id":"t1","tenant_name":"Bimbel Maju","category_id":"cat1","category_name":"Matematika","name":"Kelas Aljabar","description":{"text":"Belajar aljabar"},"type":"group","price":150000,"is_enrollable":true,"schedules":[]}],"pagination":{"page":1,"page_size":12,"total_items":1,"total_pages":1}}}
                """
                return HTTPResponseData(statusCode: 200, body: Data(body.utf8), headers: [:])
            }
            if path == "/api/v1/catalog/classes/c1/voucher-preview" {
                let body = """
                {"status":"error","message":"Voucher tidak valid","code":"voucher_rejected"}
                """
                return HTTPResponseData(statusCode: 422, body: Data(body.utf8), headers: [:])
            }
            if path == "/api/v1/catalog/classes/c1/enrollments" {
                let key = request.value(forHTTPHeaderField: "Idempotency-Key") ?? ""
                let count: Int = lock.withLock {
                    recordedIdemKeys.append(key)
                    checkoutCalls += 1
                    return checkoutCalls
                }
                if count == 1 {
                    return HTTPResponseData(statusCode: 503, body: Data(#"{"status":"error","message":"temp"}"#.utf8), headers: [:])
                }
                let body = """
                {"status":"success","data":{"enrollment":{"id":"e1","tenant_id":"t1","student_id":"s1","class_id":"c1","status":"pending","billing_cycle":"monthly"},"payment":{"transaction_id":"tx1","gross_amount":150000,"status":"pending","payment_method":"VA","va_number":"1234567890"}}}
                """
                return HTTPResponseData(statusCode: 201, body: Data(body.utf8), headers: [:])
            }
            return HTTPResponseData(statusCode: 404, body: Data(), headers: [:])
        }

        let client = APIClient(
            configuration: AppConfiguration(environment: .production),
            tokenStore: InMemoryTokenStore(initial: StoredTokens(accessToken: "jwt-p", refreshToken: "ref-p", sessionId: "s1")),
            transport: transport
        )

        let controller = await PublicCatalogController(api: client, idempotencyKeyGenerator: { "idem-1" })
        await controller.loadCatalog(search: "aljabar")
        let count = await controller.items.count
        let desc = await controller.items.first?.descriptionText
        XCTAssertEqual(count, 1)
        XCTAssertEqual(desc, "Belajar aljabar")

        await controller.previewVoucher(classId: "c1", code: "BAD")
        let voucherErr = await controller.voucherError
        XCTAssertEqual(voucherErr, "Voucher tidak valid")

        let first = await controller.checkoutGroupClass(classId: "c1", studentId: "s1", scheduleId: "sch1", billingCycle: "monthly", paymentMethod: "VA", voucherCode: nil)
        XCTAssertNil(first)
        let second = await controller.checkoutGroupClass(classId: "c1", studentId: "s1", scheduleId: "sch1", billingCycle: "monthly", paymentMethod: "VA", voucherCode: nil)
        XCTAssertNotNil(second)
        let keys = lock.withLock { recordedIdemKeys }
        XCTAssertEqual(keys, ["idem-1", "idem-1"])
    }

    func testHttp422AndDomainCodes() {
        let err = ErrorMapper.fromHTTPStatus(422, serverMessage: "Invalid voucher", code: "voucher_rejected")
        XCTAssertEqual(err.errorCode, "voucher_rejected")
        XCTAssertEqual(ErrorMapper.userMessage(for: err), "Invalid voucher")

        let dup = ErrorMapper.fromHTTPStatus(409, serverMessage: "dup", code: "duplicate_enrollment")
        XCTAssertEqual(ErrorMapper.userMessage(for: dup), "Siswa sudah memiliki pendaftaran aktif atau tertunda pada kelas ini.")
    }
}
