import Foundation

/// Money's read-only bearer token `widget_api.token` (GLOSSARY "Widget token"), the only secret the Due soon widget
/// sends. Kept in the shared Keychain; never logged or shown.
public enum WidgetToken {
    /// What the Widget access screen's paste holds (DW-11): one non-empty line, trimmed, without spaces. Nil otherwise.
    public static func parse(_ text: String) -> String? {
        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard lines.count == 1, let token = lines.first, !token.contains(where: \.isWhitespace) else { return nil }
        return token
    }
}

/// The Due soon widget's request and how it reads the answer (`rails-companion-ios/reference/native-api.md`,
/// "The widget pattern"): Money's `/api/v1/widget`, which only the bearer token guards. The caller refuses redirects (`NoRedirects`), so a 3xx reaches `outcome`.
public struct WidgetAPI: Sendable {
    public enum Outcome: Equatable, Sendable {
        case dueSoon(DueSoon)
        /// No token, 401 (wrong token), 403 or a 3xx (not expected; never followed): "Widget access missing".
        case accessMissing
        /// Offline, HTML, 429, 5xx, or another host answered: keep the last good answer, "not updated".
        case keepLast
    }

    public let base: URL

    public init(base: URL) { self.base = base }

    /// Nil without a token: nothing to send (DW-5).
    public func request(token: String?) -> URLRequest? {
        guard let token, !token.isEmpty else { return nil }
        var request = URLRequest(url: URL(string: "/api/v1/widget", relativeTo: base)!.absoluteURL, timeoutInterval: 15)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    /// Only an answer from the base URL's origin (scheme, host, port) counts (DW-12). From there: 401, 403 and any 3xx
    /// are access missing (DW-6); 200 counts as data only with a JSON Content-Type, so an HTML error page never
    /// reaches the decoder.
    public func outcome(data: Data?, response: URLResponse?) -> Outcome {
        guard let http = response as? HTTPURLResponse, let url = http.url, LinkPolicy.sameOrigin(url, base) else { return .keepLast }
        if [401, 403].contains(http.statusCode) || (300..<400).contains(http.statusCode) { return .accessMissing }
        let isJSON = http.value(forHTTPHeaderField: "Content-Type")?.lowercased().contains("json") ?? false
        guard http.statusCode == 200, isJSON, let data, let dueSoon = try? DueSoon.decode(data) else { return .keepLast }
        return .dueSoon(dueSoon)
    }
}
