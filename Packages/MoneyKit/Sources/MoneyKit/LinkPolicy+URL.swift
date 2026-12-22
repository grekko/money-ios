import Foundation

extension LinkPolicy {
    /// A relative path on Money (from a reminder or widget tap) glued onto Money's address; the base itself for
    /// anything that isn't a safe path on it.
    /// The `sameOrigin` check is the backstop behind `AppLink.safe`, not dead code.
    public static func url(path: String, base: URL) -> URL {
        guard let path = AppLink.safe(path), let url = URL(string: path, relativeTo: base)?.absoluteURL,
              sameOrigin(url, base) else { return base }
        return url
    }

    /// Money's Login page, which the app shows as its own screen (ADR 0005).
    public static func loginURL(base: URL) -> URL {
        url(path: "/session/new", base: base)
    }

    /// Money's Login or its failed submit, on Money's own host: a page that landed here means no session.
    public static func isLogin(_ url: URL, base: URL) -> Bool {
        sameOrigin(url, base) && !MoneyTab.signedIn(path: MoneyTab.path(of: url))
    }
}
