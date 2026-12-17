import SwiftUI
import WebKit

/// Thin native shell around the Jarvis web app. It is deliberately dumb: no settings,
/// no tabs, no chrome. The server owns the interface.
struct WebView: UIViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.websiteDataStore = .default()

        let hook = "document.documentElement.classList.add('native');"
        config.userContentController.addUserScript(
            WKUserScript(source: hook, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        )

        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.keyboardDismissMode = .interactive
        view.isOpaque = false
        view.backgroundColor = UIColor(red: 0.043, green: 0.043, blue: 0.051, alpha: 1)
        view.scrollView.backgroundColor = view.backgroundColor

        let base = view.value(forKey: "userAgent") as? String ?? ""
        view.customUserAgent = base + " JarvisApp/1.0"

        let refresh = UIRefreshControl()
        refresh.tintColor = .secondaryLabel
        refresh.addTarget(context.coordinator, action: #selector(Coordinator.refresh(_:)), for: .valueChanged)
        view.scrollView.refreshControl = refresh
        context.coordinator.refreshControl = refresh

        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        weak var refreshControl: UIRefreshControl?

        @objc func refresh(_ sender: UIRefreshControl) {
            (sender.superview as? UIScrollView)?.webView?.reload()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { sender.endRefreshing() }
        }

        private func isInternal(_ url: URL) -> Bool {
            guard let host = url.host else { return false }
            return host.hasSuffix("rohanhandore.com")
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor nav: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let target = nav.request.url else { return decisionHandler(.allow) }
            if target.scheme == "http" || target.scheme == "https" {
                if !isInternal(target) {
                    UIApplication.shared.open(target)
                    return decisionHandler(.cancel)
                }
                return decisionHandler(.allow)
            }
            UIApplication.shared.open(target)
            decisionHandler(.cancel)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            refreshControl?.endRefreshing()
        }

        func webView(_ webView: WKWebView,
                     requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                     initiatedByFrame frame: WKFrameInfo,
                     type: WKMediaCaptureType,
                     decisionHandler: @escaping (WKPermissionDecision) -> Void) {
            decisionHandler(.grant)
        }

        func webView(_ webView: WKWebView,
                     createWebViewWith configuration: WKWebViewConfiguration,
                     for nav: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            if nav.targetFrame == nil, let target = nav.request.url {
                if isInternal(target) {
                    webView.load(nav.request)
                } else {
                    UIApplication.shared.open(target)
                }
            }
            return nil
        }
    }
}

private extension UIScrollView {
    var webView: WKWebView? {
        subviews.compactMap { $0 as? WKWebView }.first
    }
}
