import CacheboxCore
import SwiftUI
import UniformTypeIdentifiers
import WebKit

/// Shows a cache description (HTML from the GPX file). JavaScript is off; links open in Safari.
/// The view grows with its content so that it can sit inside a ScrollView.
struct HTMLView: UIViewRepresentable {
    let html: String
    @Binding var height: CGFloat

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // pictures of the description that lie on the device are asked for as `icb-image://<cache>/<file>`
        configuration.setURLSchemeHandler(CachedImageHandler(store: .documents()), forURLScheme: Self.imageScheme)
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.dataDetectorTypes = [.link, .phoneNumber]
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        context.coordinator.observe(view)
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        guard context.coordinator.loaded != html else { return }
        context.coordinator.loaded = html
        context.coordinator.height = $height
        view.loadHTMLString(Self.page(html), baseURL: URL(string: "https://www.geocaching.com/"))
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    /// The scheme the description's own pictures are read under once they are downloaded
    /// (`HTMLImages.offline`).
    static let imageScheme = "icb-image"

    /// Answers `icb-image://<cache code>/<file name>` out of the image folder, and nothing else: both parts
    /// are made harmless by `CacheImageStore.fileURL(cacheCode:fileName:)`, so a description cannot reach a
    /// file outside the pictures of a cache.
    final class CachedImageHandler: NSObject, WKURLSchemeHandler {
        let store: CacheImageStore

        init(store: CacheImageStore) { self.store = store }

        func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
            guard let url = task.request.url, let code = url.host(percentEncoded: false),
                  let data = Self.data(store: store, code: code, path: url.path(percentEncoded: false)) else {
                task.didFailWithError(URLError(.fileDoesNotExist))
                return
            }
            let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "image/jpeg"
            task.didReceive(URLResponse(url: url, mimeType: type, expectedContentLength: data.count,
                                        textEncodingName: nil))
            task.didReceive(data)
            task.didFinish()
        }

        func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}

        static func data(store: CacheImageStore, code: String, path: String) -> Data? {
            let name = path.hasPrefix("/") ? String(path.dropFirst()) : path
            guard let file = store.fileURL(cacheCode: code, fileName: name) else { return nil }
            return try? Data(contentsOf: file)
        }
    }

    /// Wraps the description into a page that follows the system font, size and dark mode.
    static func page(_ body: String) -> String {
        """
        <!DOCTYPE html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="color-scheme" content="light dark">
        <style>
        body { font: -apple-system-body; margin: 0; padding: 0; word-wrap: break-word; color: CanvasText; }
        img, table { max-width: 100% !important; height: auto; }
        hr { border: none; border-top: 1px solid rgba(128, 128, 128, 0.35); margin: 1em 0; }
        a { color: #3d7a21; }
        @media (prefers-color-scheme: dark) { a { color: #5fa83a; } }
        </style></head><body>\(body)</body></html>
        """
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var loaded: String?
        var height: Binding<CGFloat>?
        private var observations: [NSKeyValueObservation] = []
        private var measuring = false
        private var again = false

        /// The page's height is not known once at `didFinish`: the web view starts with a zero frame, so the
        /// page is first laid out at the wrong width, and pictures that are loaded later change the height
        /// again. Everything that changes the content size - a new width, a picture arriving - measures anew.
        func observe(_ view: WKWebView) {
            observations = [
                view.scrollView.observe(\.contentSize, options: [.new]) { [weak self, weak view] _, _ in
                    if let view { self?.measure(view) }
                },
                view.observe(\.bounds, options: [.new]) { [weak self, weak view] _, _ in
                    if let view { self?.measure(view) }
                },
            ]
        }

        /// The height of the content itself (`body`), not `documentElement.scrollHeight`, which is never smaller
        /// than the web view and so could not shrink again.
        func measure(_ view: WKWebView) {
            guard !measuring else { again = true; return }
            measuring = true
            let script = """
                (function () {
                  var b = document.body; if (!b) return 0;
                  return Math.ceil(Math.max(b.scrollHeight, b.getBoundingClientRect().height));
                })()
                """
            view.evaluateJavaScript(script) { [weak self, weak view] value, _ in
                guard let self else { return }
                self.measuring = false
                if self.again, let view { self.again = false; self.measure(view) }
                guard let number = value as? NSNumber else { return }
                let measured = CGFloat(truncating: number)
                if let binding = self.height, abs(binding.wrappedValue - measured) > 0.5, measured > 0 {
                    binding.wrappedValue = measured
                }
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            measure(webView)
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            if action.navigationType == .linkActivated, let url = action.request.url {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
    }
}

extension String {
    /// Plain text as HTML (escaped, line breaks kept) – Cachebox replaces line breaks by `<br />` the same way.
    var htmlEscapedParagraphs: String {
        replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\n", with: "<br>")
    }
}
