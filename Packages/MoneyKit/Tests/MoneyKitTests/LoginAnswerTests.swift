import Foundation
import MoneyKit
import Testing

@Suite("The Login screen's answers (SB-1, SB-6, SB-9)")
struct LoginAnswerTests {
    private let base = URL(string: "https://money.grekko.de")!
    private func answer(_ path: String, _ status: Int) -> LoginAnswer {
        LoginAnswer(url: URL(string: path, relativeTo: base)!.absoluteURL, status: status, base: base)
    }

    @Test func theLoginFormAndAWrongPasswordShowTheForm() {
        #expect(answer("/session/new", 200) == .form)
        #expect(answer("/session/new?alert=1", 200) == .form)
    }

    @Test func anErrorAnswerOnTheLoginOrItsSubmitFails() {
        #expect(answer("/session", 502) == .failed)
        #expect(answer("/session", 500) == .failed)
        #expect(answer("/session/new", 502) == .failed)
        #expect(answer("/session/new", 404) == .failed)
    }

    @Test func anyOtherMoneyPageMeansTheSignInWentThrough() {
        #expect(answer("/", 200) == .done)
        #expect(answer("/contracts/12", 200) == .done)
        // The return URL answers an error: Money's session is there all the same.
        #expect(answer("/costs", 404) == .done)
        #expect(answer("/contracts?fail=1", 500) == .done)
    }

    @Test func anotherSiteIsNoAnswer() {
        #expect(LoginAnswer(url: URL(string: "https://evil.example/")!, status: 200, base: base) == .form)
    }
}
