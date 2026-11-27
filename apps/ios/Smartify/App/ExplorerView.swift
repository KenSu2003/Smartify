import SwiftUI
import WebKit

struct ExplorerView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            OfflineExplorer().background(SmartifyStyle.background)
                .navigationTitle("Explore bracelet").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() }.labelStyle(.iconOnly).accessibilityLabel("Done") } }
        }
        .interactiveDismissDisabled()
    }
}

private struct OfflineExplorer: UIViewRepresentable {
    @Environment(\.dynamicTypeSize) private var textSize
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        // Keep a canvas touch sequence out of the sheet's native pan gesture.
        configuration.userContentController.addUserScript(WKUserScript(source: """
            for (const name of ['touchstart', 'touchmove']) {
                document.addEventListener(name, event => {
                    if (event.target.closest?.('canvas[data-interactive="true"]')) event.preventDefault();
                }, { passive: false });
            }
            """, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        // The WebView handles model interaction; native screens own BLE commands.
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false; view.backgroundColor = .clear
        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Explorer") {
            view.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            view.loadHTMLString("<html lang='en'><body style='background:#0c0e12;color:#f0f3fa;font:17px system-ui;padding:24px'>Bracelet explorer unavailable.</body></html>", baseURL: nil)
        }
        return view
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {
        context.coordinator.largeText = textSize >= .xxxLarge
        uiView.evaluateJavaScript("window.smartifySetLargeText?.(\(context.coordinator.largeText));", completionHandler: nil)
    }
    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) { uiView.stopLoading(); uiView.navigationDelegate = nil }
    final class Coordinator: NSObject, WKNavigationDelegate {
        var largeText = false
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.evaluateJavaScript("window.smartifySetLargeText?.(\(largeText));", completionHandler: nil)
        }
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
            let root = Bundle.main.bundleURL.appendingPathComponent("Explorer").standardizedFileURL.path + "/"
            decisionHandler(url.isFileURL && url.standardizedFileURL.path.hasPrefix(root) || url.absoluteString == "about:blank" ? .allow : .cancel)
        }
    }
}
