#if !DEBUG
import Foundation

// The Release counterparts of App/Debug: no overrides, no hooks.
extension AppConfig {
    static var debugBase: URL? { nil }
}

enum DebugHooks {
    static func run() {}
}
#endif
