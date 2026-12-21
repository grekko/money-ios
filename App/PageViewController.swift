@preconcurrency import HotwireNative
import MoneyKit
import SwiftUI
import UIKit
import WebKit

/// Hotwire's web view controller, titled by the page's `<title>` while it holds the web view (Hotwire 1.3.1 reads it
/// once, when WebKit may not have it yet; G-HUI-1). Due soon carries the key button to Widget access: decided by the
/// page that rendered, since a tab started at `/` shows Money's Login there until the Main Operator signs in.
/// A page that replaces another keeps showing it until it has rendered; on the same path (a sort, a month) it also
/// keeps the scroll position (ADR 0002).
final class PageViewController: HotwireWebViewController {
    private var titleObservation: NSKeyValueObservation?
    private var previousPage: UIView?
    /// Where the page was scrolled, for a visit to the same path: the swap moves the web view by the bar's height.
    private var offset: CGPoint?

    /// Takes the snapshot and the title of `previous`, the controller this one replaces, before the web view leaves it.
    init(url: URL, replacing previous: UIViewController? = nil) {
        previousPage = previous?.view.snapshotView(afterScreenUpdates: false)
        if let previous = previous as? Visitable, PageSwap.keepsOffset(from: previous.currentVisitableURL, to: url) {
            offset = previous.visitableView.webView?.scrollView.contentOffset
        }
        super.init(url: url)
        navigationItem.title = previous?.navigationItem.title
        // On iPad the top tab bar takes the bar's centre, so the title goes to the leading edge (ADR 0004).
        if UIDevice.current.userInterfaceIdiom == .pad { navigationItem.style = .editor }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private lazy var key: UIBarButtonItem = {
        // The router presents it, as for the widget's tap: one path, one sheet at a time.
        let key = UIBarButtonItem(image: UIImage(systemName: "key"), primaryAction: UIAction { _ in
            MainActor.assumeIsolated { AppRouter.shared.showWidgetAccess() }
        })
        key.accessibilityLabel = String(localized: "Widget access")
        return key
    }()

    override func visitableDidRender() {
        super.visitableDidRender()
        restoreOffset()
        previousPage?.removeFromSuperview()
        previousPage = nil
        let path = visitableView.webView?.url?.path() ?? ""
        navigationItem.rightBarButtonItem = path == "/" || path.isEmpty ? key : nil
        AppRouter.shared.rendered(self, path: path)
    }

    /// Clamped: a shorter result (a filter) would else leave the viewport blank.
    private func restoreOffset() {
        guard let offset, let scrollView = visitableView.webView?.scrollView else { return }
        self.offset = nil
        let inset = scrollView.adjustedContentInset
        scrollView.contentOffset = CGPoint(x: offset.x, y: PageSwap.clamped(
            offset.y, content: scrollView.contentSize.height, viewport: scrollView.bounds.height,
            top: inset.top, bottom: inset.bottom))
    }

    override func visitableDidActivateWebView(_ webView: WKWebView) {
        super.visitableDidActivateWebView(webView)
        titleObservation = webView.observe(\.title, options: [.new]) { [weak self] webView, _ in
            MainActor.assumeIsolated {
                guard let self, let title = webView.title, !title.isEmpty, self.previousPage == nil else { return }
                self.navigationItem.title = title
            }
        }
        // After Hotwire put up its empty screenshot, so the old page goes above it; the spinner stays on top.
        guard let previousPage, previousPage.superview == nil else { return }
        previousPage.frame.origin = .zero
        visitableView.addSubview(previousPage)
    }

    /// Pushed pages share one web view: stop before the next page's title would rename this one.
    override func visitableWillDeactivateWebView() {
        titleObservation = nil
        super.visitableWillDeactivateWebView()
    }
}
