import SwiftUI
import WebKit

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Renders Blackboard's HTML bodies with clean native sans-serif typography
/// (respecting Dynamic Type) and a fully transparent background so it blends
/// seamlessly into any parent card without a "doubled ring" or inner white box.
struct HTMLView: View {
    let html: String
    var baseURL: URL? = URL(string: "https://course.pku.edu.cn")
    var autoSize: Bool = false
    var minHeight: CGFloat = 44

    @Environment(\.colorScheme) private var colorScheme
    @State private var measuredHeight: CGFloat = 44
    @State private var isLoaded = false

    private var bodyFontSize: CGFloat {
        #if os(iOS)
        return UIFont.preferredFont(forTextStyle: .subheadline).pointSize
        #else
        return 14
        #endif
    }

    var body: some View {
        PlatformWebView(
            html: document,
            baseURL: baseURL,
            isDark: colorScheme == .dark,
            autoSize: autoSize,
            onHeightChange: { height in
                if autoSize && height > 0 && abs(height - measuredHeight) > 1 {
                    measuredHeight = max(minHeight, height)
                }
            },
            onLoaded: {
                if !isLoaded {
                    withAnimation(.easeOut(duration: 0.16)) {
                        isLoaded = true
                    }
                }
            }
        )
        .frame(height: autoSize ? max(minHeight, measuredHeight) : nil)
        .opacity(isLoaded ? 1 : 0.01)
        .overlay {
            if !isLoaded {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, minHeight: minHeight)
            }
        }
        .background(Color.clear)
    }

    private var document: String {
        let dark = colorScheme == .dark
        let px = String(format: "%.1f", bodyFontSize)
        return """
        <!DOCTYPE html>
        <html class="\(dark ? "dark" : "light")">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
        <style>
        :root { color-scheme: light dark; }
        * { box-sizing: border-box; }
        html, body {
            margin: 0;
            padding: 0;
            background: transparent !important;
        }
        body {
            padding: \(autoSize ? "14px 16px" : "16px 20px 28px");
            font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif;
            font-size: \(px)px;
            line-height: 1.68;
            word-wrap: break-word;
            overflow-wrap: break-word;
            -webkit-text-size-adjust: 100%;
            color: #1c1c1e;
        }
        html.dark body { color: #e8e8ea; }
        body > *:first-child { margin-top: 0; }
        body > *:last-child { margin-bottom: 0; }
        h1, h2, h3, h4 { line-height: 1.35; margin: 1.1em 0 0.45em; font-weight: 650; }
        h1 { font-size: 1.35em; } h2 { font-size: 1.2em; } h3 { font-size: 1.1em; }
        p { margin: 0.6em 0; }
        ul, ol { padding-left: 1.35em; margin: 0.6em 0; }
        li { margin: 0.22em 0; }
        a { color: #A6192E; text-decoration: none; }
        html.dark a { color: #F08A98; }
        img, video, svg { max-width: 100%; height: auto; border-radius: 8px; }
        table { width: 100%; border-collapse: collapse; margin: 0.9em 0; font-size: 0.94em; display: block; overflow-x: auto; }
        th, td { border: 1px solid rgba(127,127,127,0.30); padding: 7px 9px; text-align: left; }
        th { background: rgba(127,127,127,0.08); }
        blockquote { margin: 0.9em 0; padding: 3px 12px; border-left: 3px solid #A6192E; color: inherit; opacity: 0.82; }
        pre { overflow-x: auto; background: rgba(127,127,127,0.10); padding: 10px 12px; border-radius: 8px; }
        code { font-family: "SF Mono", Menlo, monospace; font-size: 0.9em; background: rgba(127,127,127,0.12); padding: 1px 4px; border-radius: 4px; }
        hr { border: none; border-top: 1px solid rgba(127,127,127,0.24); margin: 1.2em 0; }
        ::selection { background: rgba(166,25,46,0.22); }
        .vtbegenerated { display: block; }
        </style>
        </head>
        <body><div id="sb-root">\(html)</div></body>
        </html>
        """
    }
}

#if os(iOS)
private struct PlatformWebView: UIViewRepresentable {
    let html: String
    let baseURL: URL?
    let isDark: Bool
    let autoSize: Bool
    let onHeightChange: (CGFloat) -> Void
    let onLoaded: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.dataDetectorTypes = []
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.contentInset = .zero
        webView.scrollView.isScrollEnabled = !autoSize
        webView.scrollView.bounces = !autoSize
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        webView.scrollView.isScrollEnabled = !autoSize
        webView.scrollView.bounces = !autoSize
        context.coordinator.autoSize = autoSize
        context.coordinator.onHeightChange = onHeightChange
        context.coordinator.onLoaded = onLoaded
        context.coordinator.load(html: html, isDark: isDark, baseURL: baseURL, in: webView)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        private var lastHTML: String?
        private var lastDark: Bool?
        var autoSize = false
        var onHeightChange: ((CGFloat) -> Void)?
        var onLoaded: (() -> Void)?

        func load(html: String, isDark: Bool, baseURL: URL?, in webView: WKWebView) {
            guard html != lastHTML || isDark != lastDark else { return }
            lastHTML = html
            lastDark = isDark
            let store = WKWebsiteDataStore.default().httpCookieStore
            Task { @MainActor in
                let cookies = (HTTPCookieStorage.shared.cookies ?? []).filter { $0.domain.hasSuffix("pku.edu.cn") }
                for cookie in cookies {
                    await store.setCookie(cookie)
                }
                webView.loadHTMLString(html, baseURL: baseURL)
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            onLoaded?()
            guard autoSize else { return }
            measureHeight(in: webView)
        }

        private func measureHeight(in webView: WKWebView) {
            let js = "(() => { const el = document.getElementById('sb-root'); const style = getComputedStyle(document.body); const pad = parseFloat(style.paddingTop) + parseFloat(style.paddingBottom); return el ? Math.ceil(el.getBoundingClientRect().height + pad) : document.body.scrollHeight; })()"
            webView.evaluateJavaScript(js) { [weak self] result, _ in
                guard let self else { return }
                if let value = result as? CGFloat {
                    self.onHeightChange?(value)
                } else if let value = result as? Double {
                    self.onHeightChange?(CGFloat(value))
                }
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
    }
}
#elseif os(macOS)
private struct PlatformWebView: NSViewRepresentable {
    let html: String
    let baseURL: URL?
    let isDark: Bool
    let autoSize: Bool
    let onHeightChange: (CGFloat) -> Void
    let onLoaded: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        let webView = AutoSizePassThroughWebView(frame: .zero, configuration: configuration)
        webView.autoSize = autoSize
        webView.navigationDelegate = context.coordinator
        webView.setValue(false, forKey: "drawsBackground")
        webView.underPageBackgroundColor = .clear
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        if let passThrough = webView as? AutoSizePassThroughWebView {
            passThrough.autoSize = autoSize
        }
        context.coordinator.autoSize = autoSize
        context.coordinator.onHeightChange = onHeightChange
        context.coordinator.onLoaded = onLoaded
        context.coordinator.load(html: html, isDark: isDark, baseURL: baseURL, in: webView)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate {
        private var lastHTML: String?
        private var lastDark: Bool?
        var autoSize = false
        var onHeightChange: ((CGFloat) -> Void)?
        var onLoaded: (() -> Void)?

        func load(html: String, isDark: Bool, baseURL: URL?, in webView: WKWebView) {
            guard html != lastHTML || isDark != lastDark else { return }
            lastHTML = html
            lastDark = isDark
            let store = WKWebsiteDataStore.default().httpCookieStore
            Task { @MainActor in
                let cookies = (HTTPCookieStorage.shared.cookies ?? []).filter { $0.domain.hasSuffix("pku.edu.cn") }
                for cookie in cookies {
                    await store.setCookie(cookie)
                }
                webView.loadHTMLString(html, baseURL: baseURL)
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            onLoaded?()
            guard autoSize else { return }
            measureHeight(in: webView)
        }

        private func measureHeight(in webView: WKWebView) {
            let js = "(() => { const el = document.getElementById('sb-root'); const style = getComputedStyle(document.body); const pad = parseFloat(style.paddingTop) + parseFloat(style.paddingBottom); return el ? Math.ceil(el.getBoundingClientRect().height + pad) : document.body.scrollHeight; })()"
            webView.evaluateJavaScript(js) { [weak self] result, _ in
                guard let self else { return }
                if let value = result as? CGFloat {
                    self.onHeightChange?(value)
                } else if let value = result as? Double {
                    self.onHeightChange?(CGFloat(value))
                }
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
    }
}

private final class AutoSizePassThroughWebView: WKWebView {
    var autoSize = false

    override func scrollWheel(with event: NSEvent) {
        if autoSize {
            nextResponder?.scrollWheel(with: event)
        } else {
            super.scrollWheel(with: event)
        }
    }
}
#endif
