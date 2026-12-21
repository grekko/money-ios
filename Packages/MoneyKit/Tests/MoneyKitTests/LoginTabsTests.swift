import MoneyKit
import Testing

@Suite("Reload the other tabs after a sign-in (SB-9)")
struct LoginTabsTests {
    @Test func signingInReloadsTheOtherTabsThatShowedTheLogin() {
        var tabs = LoginTabs()
        #expect(tabs.rendered("/session/new", in: "/") == [])
        #expect(tabs.rendered("/session/new", in: "/gaps") == [])
        #expect(tabs.rendered("/session/new", in: "/contracts") == [])
        #expect(tabs.rendered("/contracts/12", in: "/contracts") == ["/", "/gaps"])
        // Once: their own signed-in renders reload nothing.
        #expect(tabs.rendered("/", in: "/") == [])
        #expect(tabs.rendered("/gaps", in: "/gaps") == [])
    }

    @Test func tabsThatShowedNoLoginStay() {
        var tabs = LoginTabs()
        #expect(tabs.rendered("/", in: "/") == [])
        #expect(tabs.rendered("/session/new", in: "/contracts") == [])
        #expect(tabs.rendered("/contracts", in: "/contracts") == [])
    }

    @Test func anotherTabsPageIsNoSignIn() {
        // Only the tab that showed the Login and now shows something else signed in.
        var tabs = LoginTabs()
        #expect(tabs.rendered("/session/new", in: "/gaps") == [])
        #expect(tabs.rendered("/", in: "/") == [])
        #expect(tabs.rendered("/gaps", in: "/gaps") == [])
    }
}
