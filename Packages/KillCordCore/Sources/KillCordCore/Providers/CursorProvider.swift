// Cursor team spend today and this month, added up from the team's billing items. Covers everything billed to
// the team (Cursor, Grok Bot and other products) beyond what the plan includes.
// Reference: https://cursor.com/docs/account/teams/admin-api ("Get billing items")
// Auth: https://cursor.com/docs/api ("Use your API key as the username in basic authentication (leave password
// empty)"). Spend limits: https://cursor.com/help/account-and-billing/spend-limits
//
// GET https://api.cursor.com/v2/teams/billing-items?startTime=<RFC 3339>&endTime=<RFC 3339>&chargeCategory=usage
//       &usageType=<on_demand|credits>&pageSize=500[&cursor=<pagination.nextCursor>]
//   headers: Authorization: Basic base64(<key>:)
//   200:     { "data": [{ "eventTime": "2026-10-07T14:03:27.512Z", "product": "grok-bot", "chargeCategory": "usage",
//                         "usageType": "on_demand", "pricing": { "currency": "USD", "contracted": "0.0421500000" },
//                         … }],
//              "pagination": { "hasMore": true, "nextCursor": "…" } }
// Items come newest first. `contracted` is "Cost in US dollars, as a decimal string … Can be negative". The range
// can't exceed 31 days, and the endpoint allows 60 requests a minute per team. It takes "a Team API key with the
// `read:*` or `admin:*` scope". The Admin API is for Enterprise teams. Errors: { "code": "error", "message": "…" }.
import Foundation

public struct CursorProvider: SpendProvider {
    public let id = ProviderID.cursor
    static let itemsURL = URL(string: "https://api.cursor.com/v2/teams/billing-items")!
    /// Usage billed beyond the plan. `included` and `free` usage costs the team nothing extra.
    static let billedUsageTypes = ["on_demand", "credits"]
    /// 12,500 items per usage type. Both types together stay under Cursor's 60 requests a minute; past that, the
    /// reading says it's partial rather than paging on.
    static let maxPages = 25
    static let pageSize = 500

    private let api: APIRequester

    public init(http: HTTPClient) {
        api = APIRequester(http: http, missingScopeHint: "Use a Team API key with the read:* scope.")
    }

    struct Page: Decodable {
        let data: [Item]
        let pagination: Pagination

        struct Item: Decodable {
            let eventTime: String
            let pricing: Pricing
        }

        struct Pricing: Decodable {
            let currency: String
            let contracted: FlexibleDecimal
        }

        struct Pagination: Decodable {
            let hasMore: Bool
            let nextCursor: String?
        }
    }

    public func validate(_ credentials: ProviderCredentials, now: Date) async throws {
        _ = try await fetchSpend(credentials, now: now)
    }

    public func fetchSpend(_ credentials: ProviderCredentials, now: Date) async throws -> SpendSnapshot {
        let key = try credentials.require("apiKey")
        let basic = Data("\(key):".utf8).base64EncodedString()
        let window = window(now)
        var today = Decimal(0)
        var month = Decimal(0)
        var complete = true
        for usageType in Self.billedUsageTypes {
            var cursor: String?
            var finished = false
            for _ in 0..<Self.maxPages {
                var query = [
                    URLQueryItem(name: "startTime", value: ISO8601.string(window.monthStart)),
                    // The start of tomorrow, so the range is never empty, even at the first second of the month.
                    URLQueryItem(name: "endTime", value: ISO8601.string(window.dayEnd)),
                    URLQueryItem(name: "chargeCategory", value: "usage"),
                    URLQueryItem(name: "usageType", value: usageType),
                    URLQueryItem(name: "pageSize", value: String(Self.pageSize))
                ]
                if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
                let page: Page
                do {
                    page = try await api.get(Page.self, Self.itemsURL.adding(query),
                                             headers: ["Authorization": "Basic \(basic)"])
                } catch SpendError.missingScope {
                    // Cursor answers 403 "Enterprise access required" when the plan has no Admin API.
                    throw SpendError.planNotSupported("Cursor's Admin API, which Kill Cord reads, is only for "
                        + "Enterprise teams.")
                }
                for item in page.data {
                    guard item.pricing.currency == "USD", let time = ISO8601.date(item.eventTime) else {
                        throw SpendError.unexpectedResponse
                    }
                    month += item.pricing.contracted.value
                    if time >= window.dayStart { today += item.pricing.contracted.value }
                }
                guard page.pagination.hasMore, let next = page.pagination.nextCursor, !next.isEmpty else {
                    finished = true
                    break
                }
                cursor = next
            }
            // More items than Kill Cord pages through. Newest first, so the newest are counted and the month is a
            // floor, so the reading is labeled.
            complete = complete && finished
        }
        return SpendSnapshot(provider: id, today: Money(today), month: Money(month), isEstimate: !complete,
                             fetchedAt: now)
    }
}
