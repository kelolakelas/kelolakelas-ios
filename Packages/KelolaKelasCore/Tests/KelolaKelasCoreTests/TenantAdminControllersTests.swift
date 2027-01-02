import XCTest
@testable import KelolaKelasCore

final class TenantAdminControllersTests: XCTestCase {
    func testSalesSummaryFromToAndCsvExport() async throws {
        let lock = NSLock()
        var recordedQueries: [String] = []
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            let query = request.url?.query ?? ""
            lock.withLock { recordedQueries.append("\(path)?\(query)") }
            if path == "/api/v1/billing/transactions/summary" {
                let body = """
                {"status":"success","data":{"from":"2026-12-02","to":"2026-12-31","totals":[{"currency":"IDR","transaction_count":3,"gross_amount":300000,"net_amount":285000}]}}
                """
                return HTTPResponseData(statusCode: 200, body: Data(body.utf8), headers: [:])
            }
            if path == "/api/v1/billing/transactions/export" {
                return HTTPResponseData(statusCode: 200, body: Data("order_id,gross\nORD-1,150000\n".utf8), headers: ["Content-Type": "text/csv"])
            }
            return HTTPResponseData(statusCode: 404, body: Data(), headers: [:])
        }

        let client = APIClient(
            configuration: AppConfiguration(environment: .production),
            tokenStore: InMemoryTokenStore(initial: StoredTokens(accessToken: "jwt-a", refreshToken: "ref-a", sessionId: "s1")),
            transport: transport
        )
        let gate = PermissionGate(permissions: ["billing:read"])
        let fixedDate = ISO8601DateFormatter().date(from: "2026-12-31T00:00:00Z")!
        let overview = await TenantOverviewController(api: client, nowProvider: { fixedDate })
        await overview.load(gate: gate)
        let gross = await overview.salesSummary?.totals.first?.grossAmount
        XCTAssertEqual(gross, 300_000)

        let queries = lock.withLock { recordedQueries }
        XCTAssertTrue(queries.contains { $0.contains("from=2026-12-02") && $0.contains("to=2026-12-31") })

        let txController = await TenantTransactionsController(api: client, nowProvider: { fixedDate })
        let csv = await txController.exportCSV(gate: gate)
        XCTAssertEqual(csv, "order_id,gross\nORD-1,150000\n")
    }

    func testFinanceWithdrawalUsesBodyIdempotencyKey() async throws {
        let lock = NSLock()
        var withdrawalBody = ""
        let transport = MockHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/v1/billing/wallet" {
                return HTTPResponseData(statusCode: 200, body: Data(#"{"status":"success","data":{"available_balance":250000,"pending_balance":0}}"#.utf8), headers: [:])
            }
            if path == "/api/v1/billing/ledger" {
                return HTTPResponseData(statusCode: 200, body: Data(#"{"status":"success","data":{"items":[],"pagination":{"page":1,"page_size":20,"total_items":0,"total_pages":0}}}"#.utf8), headers: [:])
            }
            if path == "/api/v1/billing/bank-accounts" {
                return HTTPResponseData(statusCode: 200, body: Data(#"{"status":"success","data":{"items":[{"id":"b1","bank_code":"BCA","account_number":"****1234","account_name":"Bimbel","is_primary":true}]}}"#.utf8), headers: [:])
            }
            if path == "/api/v1/billing/withdrawals", request.httpMethod == "GET" {
                return HTTPResponseData(statusCode: 200, body: Data(#"{"status":"success","data":{"items":[],"pagination":{"page":1,"page_size":20,"total_items":0,"total_pages":0}}}"#.utf8), headers: [:])
            }
            if path == "/api/v1/billing/withdrawals", request.httpMethod == "POST" {
                let raw = String(data: request.httpBody ?? Data(), encoding: .utf8) ?? ""
                lock.withLock { withdrawalBody = raw }
                return HTTPResponseData(statusCode: 201, body: Data(#"{"status":"success","data":{"id":"w1","amount":100000,"admin_fee":0,"net_amount":100000,"status":"requested","bank_code":"BCA","account_name":"Bimbel","account_number":"****1234"}}"#.utf8), headers: [:])
            }
            return HTTPResponseData(statusCode: 404, body: Data(), headers: [:])
        }

        let client = APIClient(
            configuration: AppConfiguration(environment: .production),
            tokenStore: InMemoryTokenStore(initial: StoredTokens(accessToken: "jwt-a", refreshToken: "ref-a", sessionId: "s1")),
            transport: transport
        )
        let gate = PermissionGate(permissions: ["billing:read", "billing:withdraw"])
        let finance = await TenantFinanceController(api: client, idempotencyKeyGenerator: { "wd-key-1" })
        await finance.load(gate: gate)
        let ok = await finance.requestWithdrawal(amount: 100_000, gate: gate)
        XCTAssertTrue(ok)
        let body = lock.withLock { withdrawalBody }
        XCTAssertTrue(body.contains("\"idempotency_key\":\"wd-key-1\""))
    }
}
