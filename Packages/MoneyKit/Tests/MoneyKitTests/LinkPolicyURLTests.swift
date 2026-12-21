import Foundation
import Testing
import MoneyKit

private let bases = [URL(string: "https://money.grekko.de")!, URL(string: "http://localhost:62091")!]

@Suite struct LinkPolicyURLTests {
    @Test(arguments: bases, ["/contracts/12", "/contracts?sort=amount", "/%2F%2Fevil.example"])
    func joinsAPathOntoTheBase(base: URL, path: String) {
        #expect(LinkPolicy.url(path: path, base: base).absoluteString == base.absoluteString + path)
    }

    /// The dot segments go, leaving a `//` path: still on the base's host.
    @Test(arguments: bases)
    func aDotSegmentPathStaysOnTheBase(base: URL) {
        #expect(LinkPolicy.url(path: "/..//evil.example/x", base: base).absoluteString
                == base.absoluteString + "//evil.example/x")
    }

    @Test(arguments: bases, ["//evil.example/x", "/\\evil.example", "https://evil.example", "https:/evil.example",
                             "http:/evil.example", "javascript:alert(1)", ""])
    func neverLeavesTheBase(base: URL, path: String) {
        #expect(LinkPolicy.url(path: path, base: base) == base)
    }
}
