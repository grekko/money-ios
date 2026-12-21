import Foundation

/// A URLSession delegate that never follows a redirect, so the caller sees the 3xx itself ("Widget access missing",
/// DW-6), and no header, the bearer token included, travels to a redirect target. Used by the widget's call.
final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}
