import MoneyKit
import UIKit
import WebKit

/// Money's own Login page (`/session/new`) in a plain web view on the default data store, the window's root while there
/// is no session (spec SB-1, SB-9, ADR 0005). The session cookie it sets is the one every tab, sheet and native
/// request uses. Done at the first Money page that isn't the Login: a wrong password lands on it again and stays.
/// Turbo submits the form with a fetch and moves the URL itself, so the URL is watched, not only the navigations.
final class LoginViewController: UIViewController, WKNavigationDelegate {
    private let done: () -> Void
    private var finished = false
    private var urlObservation: NSKeyValueObservation?
    private lazy var webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())

    init(done: @escaping () -> Void) {
        self.done = done
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        webView.navigationDelegate = self
        urlObservation = webView.observe(\.url) { [weak self] webView, _ in
            MainActor.assumeIsolated { self?.check(webView.url) }
        }
        view = webView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        load()
    }

    private func load() {
        webView.load(URLRequest(url: LinkPolicy.loginURL(base: AppConfig.base)))
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let target = action.request.url, action.targetFrame?.isMainFrame ?? false else { return .allow }
        if AppConfig.destination(of: target) == .external {
            if LinkPolicy.opensOutside(target) { await UIApplication.shared.open(target) }
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        check(webView.url)
    }

    /// A non-2xx answer (a 502 while the NAS is down) is no Login page: "Can't reach Money" covers it (SB-6).
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if response.isForMainFrame, let status = (response.response as? HTTPURLResponse)?.statusCode,
           !(200..<300).contains(status) {
            showConnectionError()
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showConnectionError()
    }

    private func showConnectionError() {
        guard !finished else { return }
        ConnectionErrorView.present(on: self) { [weak self] in self?.load() }
    }

    private func check(_ landed: URL?) {
        guard !finished, let landed, AppConfig.destination(of: landed) == .app,
              !LinkPolicy.isLogin(landed, base: AppConfig.base) else { return }
        finished = true
        log.info("Login done at \(landed.path(), privacy: .public)")
        done()
    }
}
