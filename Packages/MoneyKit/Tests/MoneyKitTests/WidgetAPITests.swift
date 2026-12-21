import Foundation
import MoneyKit
import Testing

@Suite("Due soon widget: request and answer (DW-5 to DW-7, DW-12)")
struct WidgetAPITests {
    let api = WidgetAPI(base: URL(string: "https://money.grekko.de")!)

    func answer(_ status: Int, url: String = "https://money.grekko.de/api/v1/widget", type: String? = "application/json") -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: url)!, statusCode: status, httpVersion: nil, headerFields: type.map { ["Content-Type": $0] })!
    }

    @Test func sendsTheBearerTokenAlone() throws {
        let request = try #require(api.request(token: "b"))
        #expect(request.url?.absoluteString == "https://money.grekko.de/api/v1/widget")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer b")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
        // No Cloudflare service token on the iPhone.
        #expect(request.allHTTPHeaderFields?.keys.contains { $0.lowercased().hasPrefix("cf-access") } == false)
    }

    @Test func noRequestWithoutAToken() {
        // DW-5
        #expect(api.request(token: nil) == nil)
        #expect(api.request(token: "") == nil)
    }

    @Test func dataOn200() throws {
        let data = try widgetFixture()
        guard case .dueSoon(let dueSoon) = api.outcome(data: data, response: answer(200)) else {
            Issue.record("expected data")
            return
        }
        #expect(dueSoon.count == 6)
        #expect(dueSoon.deadlines.count == 5)
        // The JSON type may carry a charset.
        if case .dueSoon = api.outcome(data: data, response: answer(200, type: "application/json; charset=utf-8")) {} else {
            Issue.record("expected data with a charset")
        }
    }

    @Test func accessMissingOn401403AndAnyRedirect() throws {
        // DW-6. NoRedirects hands the 3xx over with the request's own URL: a 3xx is not expected and never followed.
        for status in [401, 403, 301, 302, 307] {
            #expect(api.outcome(data: Data(), response: answer(status)) == .accessMissing, "status \(status)")
        }
        #expect(api.outcome(data: Data("Forbidden".utf8), response: answer(403, type: "text/html")) == .accessMissing)
    }

    @Test func keepsTheLastAnswerOtherwise() throws {
        // DW-7
        #expect(api.outcome(data: nil, response: nil) == .keepLast)
        #expect(api.outcome(data: Data(), response: answer(429)) == .keepLast)
        #expect(api.outcome(data: Data(), response: answer(502)) == .keepLast)
        #expect(api.outcome(data: Data("<html>".utf8), response: answer(200, type: "text/html")) == .keepLast)
    }

    @Test func aValidBodyWithoutAJSONTypeIsNotData() throws {
        // The Content-Type check itself: the body decodes, the type says it is a page.
        #expect(api.outcome(data: try widgetFixture(), response: answer(200, type: "text/html")) == .keepLast)
        #expect(api.outcome(data: try widgetFixture(), response: answer(200, type: "text/plain")) == .keepLast)
        // No Content-Type header at all.
        #expect(api.outcome(data: try widgetFixture(), response: answer(200, type: nil)) == .keepLast)
    }

    @Test func anotherOriginNeverCounts() throws {
        // DW-12: another host, even with a 200, a 403 or a redirect there.
        let login = "https://login.example.com/login"
        #expect(api.outcome(data: try widgetFixture(), response: answer(200, url: login)) == .keepLast)
        #expect(api.outcome(data: Data(), response: answer(403, url: login)) == .keepLast)
        #expect(api.outcome(data: Data(), response: answer(302, url: login)) == .keepLast)
        // The same host on another scheme or port isn't Money either.
        #expect(api.outcome(data: try widgetFixture(), response: answer(200, url: "http://money.grekko.de/api/v1/widget")) == .keepLast)
        #expect(api.outcome(data: try widgetFixture(), response: answer(200, url: "https://money.grekko.de:8443/api/v1/widget")) == .keepLast)
    }

    @Test func aMalformedDateKeepsTheLastAnswer() throws {
        // A date that isn't a day never reads as "today": the whole answer is refused.
        let bad = String(decoding: try widgetFixture(), as: UTF8.self).replacingOccurrences(of: "2026-12-14", with: "2026-13-45")
        #expect(api.outcome(data: Data(bad.utf8), response: answer(200)) == .keepLast)
    }
}

@Suite("Widget access: pasting the token (DW-11)")
struct WidgetPasteTests {
    @Test func oneLineIsTheToken() {
        #expect(WidgetToken.parse("bearer") == "bearer")
        #expect(WidgetToken.parse("  bearer \r\n") == "bearer")
        #expect(WidgetToken.parse("\n\nbearer\n") == "bearer")
    }

    @Test func anythingElseIsRefused() {
        #expect(WidgetToken.parse("") == nil)
        #expect(WidgetToken.parse(" \n ") == nil)
        // Two lines: the three-line paste of an older build is no token.
        #expect(WidgetToken.parse("a\nb") == nil)
        #expect(WidgetToken.parse("bearer\nid\nsecret") == nil)
        // A token never holds a space: a pasted sentence isn't one.
        #expect(WidgetToken.parse("hello there") == nil)
    }
}
