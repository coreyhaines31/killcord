// Fixtures follow Cursor's documented billing items response:
// https://cursor.com/docs/account/teams/admin-api ("Get billing items")
import Foundation
@testable import KillCordCore
import Testing

@Suite struct CursorProviderTests {
    static func page(_ items: [(String, String)], next: String? = nil) -> String {
        let data = items.map { time, cost in
            #"{"billingItemId":"b-\#(time)","eventTime":"\#(time)","product":"cursor","chargeCategory":"usage","#
                + #""usageType":"on_demand","usage":{},"pricing":{"currency":"USD","contracted":"\#(cost)"}}"#
        }.joined(separator: ",")
        let pagination = next.map { #"{"hasMore":true,"nextCursor":"\#($0)"}"# } ?? #"{"hasMore":false}"#
        return #"{"data":[\#(data)],"pagination":\#(pagination)}"#
    }

    @Test func addsUpOnDemandAndCreditUsageSplitAtUTCMidnight() async throws {
        // testNow is 2026-11-15 18:30 UTC.
        let onDemand = Self.page([("2026-11-15T00:00:00.000Z", "1.2500000000"),
                                  ("2026-11-14T23:59:59.999Z", "2.5000000000")])
        let credits = Self.page([("2026-11-15T12:00:00.000Z", "0.0421500000"),
                                 ("2026-11-02T08:00:00.000Z", "-0.5000000000")])
        let http = MockHTTPClient { request in
            HTTPResponse(status: 200, json: request.query("usageType") == ["credits"] ? credits : onDemand)
        }
        let snapshot = try await CursorProvider(http: http).fetchSpend(FakeKeys.credentials(.cursor), now: testNow)
        #expect(http.requests.count == 2)
        for request in http.requests {
            #expect(request.method == .get)
            #expect(request.url.host == "api.cursor.com")
            #expect(request.url.path == "/v2/teams/billing-items")
            #expect(request.query("startTime") == ["2026-11-01T00:00:00Z"])
            #expect(request.query("endTime") == ["2026-11-16T00:00:00Z"])
            #expect(request.query("chargeCategory") == ["usage"])
            #expect(request.headers["Authorization"]
                == "Basic \(Data("\(FakeKeys.cursor):".utf8).base64EncodedString())")
        }
        #expect(Set(http.requests.flatMap { $0.query("usageType") }) == ["on_demand", "credits"])
        #expect(snapshot.today == usd("1.29215"))
        #expect(snapshot.month == usd("3.29215"))
        #expect(!snapshot.isEstimate)
    }

    @Test func followsTheCursorWithTheSameParameters() async throws {
        let http = MockHTTPClient { request in
            if request.query("usageType") == ["credits"] { return HTTPResponse(status: 200, json: Self.page([])) }
            let json = request.query("cursor") == ["c2"]
                ? Self.page([("2026-11-03T00:00:00.000Z", "0.5")])
                : Self.page([("2026-11-15T10:00:00.000Z", "2")], next: "c2")
            return HTTPResponse(status: 200, json: json)
        }
        let snapshot = try await CursorProvider(http: http).fetchSpend(FakeKeys.credentials(.cursor), now: testNow)
        #expect(http.requests.count == 3)
        #expect(snapshot.month == usd("2.50"))
        #expect(snapshot.today == usd("2.00"))
    }

    @Test func tooManyPagesIsALabeledFloor() async throws {
        let http = MockHTTPClient { _ in
            HTTPResponse(status: 200, json: Self.page([("2026-11-15T10:00:00.000Z", "1")], next: "again"))
        }
        let snapshot = try await CursorProvider(http: http).fetchSpend(FakeKeys.credentials(.cursor), now: testNow)
        #expect(http.requests.count == 2 * CursorProvider.maxPages)
        #expect(snapshot.isEstimate)
        #expect(snapshot.month == Money(Decimal(2 * CursorProvider.maxPages)))
    }

    @Test func aNonEnterpriseTeamSaysSo() async {
        let body = #"{"error":"Forbidden","message":"Enterprise access required"}"#
        let http = MockHTTPClient { _ in HTTPResponse(status: 403, json: body) }
        await #expect(throws: SpendError.planNotSupported("Cursor's Admin API, which Kill Cord reads, is only for "
            + "Enterprise teams.")) {
            try await CursorProvider(http: http).fetchSpend(FakeKeys.credentials(.cursor), now: testNow)
        }
    }

    @Test func aRejectedKeyIsAnInvalidKey() async {
        let body = #"{"error":"Unauthorized","message":"Invalid API key"}"#
        let http = MockHTTPClient { _ in HTTPResponse(status: 401, json: body) }
        await #expect(throws: SpendError.invalidKey) {
            try await CursorProvider(http: http).fetchSpend(FakeKeys.credentials(.cursor), now: testNow)
        }
    }

    @Test func aNonDollarItemIsAnUnexpectedResponse() async {
        let json = Self.page([("2026-11-15T10:00:00.000Z", "1")]).replacingOccurrences(of: "USD", with: "EUR")
        let http = MockHTTPClient { _ in HTTPResponse(status: 200, json: json) }
        await #expect(throws: SpendError.unexpectedResponse) {
            try await CursorProvider(http: http).fetchSpend(FakeKeys.credentials(.cursor), now: testNow)
        }
    }
}
