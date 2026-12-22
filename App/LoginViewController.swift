@preconcurrency import HotwireNative
import MoneyKit
import UIKit
import WebKit

/// Money's own Login page (`/session/new`) in a plain web view on the default data store, the window's root while there
/// is no session (spec SB-1, SB-9, ADR 0005). The session cookie it sets is the one every tab, sheet and native
/// request uses. The form is a real navigation (Turbo Drive off for it), so every answer passes the delegate: done at
/// the first Money page that isn't the Login, whatever it answers (the return URL Money kept can be an error page);
/// "Can't reach Money" when the Login or its submit fails (`LoginAnswer`). The tabs' user agent, so Money renders the
/// app's layout.
final class LoginViewController: UIViewController, WKNavigationDelegate {
    private let done: () -> Void
    private var finished = false
    private lazy var webView: WKWebView = {
        let configuration = WKWebViewConfiguration()
        configuration.applicationNameForUserAgent = Hotwire.config.userAgent
        configuration.userContentController.addUserScript(WKUserScript(
            source: #"document.querySelectorAll("form").forEach(form => form.setAttribute("data-turbo", "false"))"#,
            injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        return WKWebView(frame: .zero, configuration: configuration)
    }()

    init(done: @escaping () -> Void) {
        self.done = done
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        webView.navigationDelegate = self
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

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        guard response.isForMainFrame, !finished, let url = response.response.url else { return .allow }
        let status = (response.response as? HTTPURLResponse)?.statusCode ?? 200
        switch LoginAnswer(url: url, status: status, base: AppConfig.base) {
        case .form:
            return .allow
        case .failed:
            showConnectionError()
            return .allow
        case .done:
            finished = true
            log.info("Login done at \(url.path(), privacy: .public)")
            done()
            return .cancel  // the Tab Bar loads its own page
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { showConnectionError() }
    }

    private func showConnectionError() {
        guard !finished else { return }
        ConnectionErrorView.present(on: self) { [weak self] in self?.load() }
    }
}
