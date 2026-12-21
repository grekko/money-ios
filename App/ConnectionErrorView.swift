import SwiftUI
import UIKit

/// Shown when a page can't load (spec SB-6), with the approved copy instead of Hotwire's default.
struct ConnectionErrorView: View {
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(String(localized: "Can't reach Money"), systemImage: "wifi.exclamationmark")
        } actions: {
            Button(String(localized: "Try again"), action: retry)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }

    @MainActor
    static func shows(on controller: UIViewController) -> Bool {
        controller.children.contains { $0 is UIHostingController<ConnectionErrorView> }
    }

    @MainActor
    static func present(on controller: UIViewController, retry: (() -> Void)?) {
        controller.children.filter { $0 is UIHostingController<ConnectionErrorView> }.forEach { $0.removeFromParent(); $0.view.removeFromSuperview() }
        var host: UIHostingController<ConnectionErrorView>?
        host = UIHostingController(rootView: ConnectionErrorView {
            host?.view.removeFromSuperview()
            host?.removeFromParent()
            retry?()
        })
        guard let host else { return }
        controller.addChild(host)
        host.view.frame = controller.view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        controller.view.addSubview(host.view)
        host.didMove(toParent: controller)
    }
}
