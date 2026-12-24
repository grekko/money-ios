import Foundation
import MoneyKit

/// Where the app points. Release builds always use money.grekko.de; Debug builds can be pointed at the local stub
/// (`bin/stub-server`) with `xcrun simctl spawn <udid> defaults write de.grekko.money-ios baseURL http://127.0.0.1:<port>`.
enum AppConfig {
    static let base: URL = debugBase ?? URL(string: "https://money.grekko.de")!

    static let api = NativeAPI(base: base)

    static func destination(of url: URL) -> LinkPolicy.Destination {
        LinkPolicy.destination(of: url, base: base)
    }

    /// A relative path on Money, e.g. from a widget tap.
    static func url(path: String) -> URL {
        LinkPolicy.url(path: path, base: base)
    }
}
