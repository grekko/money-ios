import Foundation
import MoneyKit
import Testing

@Suite("Push reminders (PR-1 to PR-3)")
struct PushTests {
    let a = Data([0xAA, 0x01]), b = Data([0xBB, 0x02])
    let base = URL(string: "https://money.grekko.de")!

    @Test func targetIsASafePathElseDueSoon() {
        func path(_ v: Any?) -> String { PushLink.path(userInfo: v.map { ["path": $0] } ?? [:]) }
        #expect(path("/contracts/12") == "/contracts/12")
        #expect(path(nil) == "/")
        for bad in ["contracts", "//evil.com", "https://evil.com/", "/a b", "/a\\b", 5] as [Any] { #expect(path(bad) == "/") }
    }

    @Test func requestAndAnswers() throws {
        let api = NativeAPI(base: base)
        let request = api.registerDevice(token: a, environment: .sandbox)
        #expect(request.url?.absoluteString == "https://money.grekko.de/native/devices")
        let body = try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: String]
        #expect(body == ["apns_token": "aa01", "environment": "sandbox"])
        func answer(_ status: Int, _ type: String) -> NativeAPI.Result {
            api.classify(HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": type]))
        }
        #expect(answer(204, "") == .ok)
        #expect(answer(200, "application/json") == .ok)
        #expect(answer(201, "application/json") == .ok)
        // The sign-in is missing: a redirect to the Login (not followed), 401, 403.
        #expect(answer(302, "text/html") == .retry(302))
        #expect(answer(303, "application/json") == .retry(303))
        #expect(answer(401, "text/html") == .retry(401))
        #expect(answer(403, "text/html") == .retry(403))
        // Money refused it, or is down.
        #expect(answer(404, "text/html") == .rejected(404))
        #expect(answer(415, "") == .rejected(415))
        #expect(answer(422, "application/json") == .rejected(422))
        #expect(answer(500, "text/html") == .retry(500))
        #expect(answer(503, "text/html") == .retry(503))
        #expect(api.classify(nil) == .retry(nil))
    }

    @Test func registrationFlow() {
        var reg = DeviceRegistration()
        #expect(reg.signedInPageLoaded(.authorized) == .registerForAPNs)
        #expect(reg.didReceive(token: a) == a)
        // Overlapping loads and duplicate tokens send nothing while in flight.
        #expect(reg.signedInPageLoaded(.authorized) == .none)
        #expect(reg.didReceive(token: a) == nil)
        // A rotation in flight sends one follow-up after success.
        #expect(reg.didReceive(token: b) == nil)
        #expect(reg.sendFinished(a, .ok) == b)
        #expect(reg.sendFinished(b, .ok) == nil)
        #expect(reg.signedInPageLoaded(.authorized) == .none)
        #expect(reg.didReceive(token: b) == nil)  // acknowledged
    }

    @Test func permissionAndRetry() {
        var reg = DeviceRegistration()
        #expect(reg.signedInPageLoaded(.notDetermined) == .askPermission)
        #expect(reg.signedInPageLoaded(.notDetermined) == .none)  // the prompt is open
        let register = reg.permissionFinished(granted: true)
        #expect(register)
        #expect(reg.signedInPageLoaded(.authorized) == .registerForAPNs)
        #expect(reg.didReceive(token: a) == a)
        // A network error, 5xx, 401, 403 or redirect: no tight loop, the next signed-in load sends again.
        #expect(reg.sendFinished(a, .retry(500)) == nil)
        #expect(reg.signedInPageLoaded(.authorized) == .send(a))
        #expect(reg.sendFinished(a, .retry(nil)) == nil)
        #expect(reg.signedInPageLoaded(.authorized) == .send(a))
        #expect(reg.sendFinished(a, .ok) == nil)
    }

    @Test func deniedThenEnabledInSettings() {
        var denied = DeviceRegistration()
        #expect(denied.signedInPageLoaded(.notDetermined) == .askPermission)
        let register = denied.permissionFinished(granted: false)
        #expect(!register)
        #expect(denied.signedInPageLoaded(.other) == .none)
        #expect(denied.signedInPageLoaded(.authorized) == .registerForAPNs)  // enabled later in Settings
    }

    @Test func notificationsTurnedOffAfterTheTokenArrived() {
        var reg = DeviceRegistration()
        #expect(reg.signedInPageLoaded(.authorized) == .registerForAPNs)
        #expect(reg.didReceive(token: a) == a)
        #expect(reg.sendFinished(a, .retry(nil)) == nil)
        // Denied now, with the token stored: the unsent token still goes out, and nothing asks or registers again.
        #expect(reg.signedInPageLoaded(.other) == .send(a))
        #expect(reg.sendFinished(a, .ok) == nil)
        #expect(reg.signedInPageLoaded(.other) == .none)
    }

    @Test func permissionFinishedWithAnExistingTokenDoesNotRegisterAgain() {
        var reg = DeviceRegistration()
        #expect(reg.didReceive(token: a) == a)
        #expect(reg.signedInPageLoaded(.notDetermined) == .askPermission)
        let register = reg.permissionFinished(granted: true)
        #expect(!register)
    }

    @Test func aRefusedTokenIsNotSentAgainUntilItChanges() {
        var reg = DeviceRegistration()
        #expect(reg.signedInPageLoaded(.authorized) == .registerForAPNs)
        #expect(reg.didReceive(token: a) == a)
        #expect(reg.sendFinished(a, .rejected(404)) == nil)
        #expect(reg.signedInPageLoaded(.authorized) == .none)
        #expect(reg.signedInPageLoaded(.authorized) == .none)
        #expect(reg.didReceive(token: a) == nil)
        // APNs rotates the token: that one is tried.
        #expect(reg.didReceive(token: b) == b)
        #expect(reg.sendFinished(b, .rejected(422)) == nil)
        #expect(reg.signedInPageLoaded(.authorized) == .none)
    }
}
