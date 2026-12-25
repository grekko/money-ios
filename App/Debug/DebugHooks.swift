#if DEBUG
import Foundation

// Debug-only test hooks (excluded from Release by EXCLUDED_SOURCE_FILE_NAMES "Debug*.swift"; bin/release-gate checks
// it with the entries in bin/release-gate-list.txt).

extension AppConfig {
    /// `defaults write de.grekko.money-ios baseURL http://127.0.0.1:<port>`: bin/stub-server instead of money.grekko.de.
    static var debugBase: URL? { DebugDefaults.baseURL }
}

enum DebugDefaults {
    static var baseURL: URL? { UserDefaults.standard.string(forKey: "baseURL").flatMap(URL.init(string:)) }
}

enum DebugHooks {
    static func run() {
        // bin/release-gate looks for this line: it marks a binary that holds the Debug hooks, also once stripped.
        log.debug("money-debug-hooks-compiled, base \(AppConfig.base.absoluteString, privacy: .public)")
    }
}
#endif
