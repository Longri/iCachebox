import CacheboxCore
import SwiftUI
import WebKit

/// The sign-in at geocaching.com: its own page in a web view.
///
/// The app neither asks for nor types the password - the user signs in themselves, solves a captcha if
/// geocaching.com shows one, and the app only takes over the session cookie afterwards (as c:geo's manual
/// login does). The web view keeps nothing on disk; the cookie goes into the keychain.
struct GeocachingWebSignInView: View {
    let url: URL
    let onCookie: (GCWebCookie) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            SignInWebView(url: url, isLoading: $isLoading) { cookie in
                onCookie(cookie)
                dismiss()
            }
            .overlay(alignment: .top) {
                if isLoading { ProgressView().padding() }
            }
            .navigationTitle("Bei geocaching.com anmelden")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            }
        }
    }
}

private struct SignInWebView: UIViewRepresentable {
    let url: URL
    @Binding var isLoading: Bool
    let onCookie: (GCWebCookie) -> Void

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // nothing of this sign-in stays on the device; only the cookie is kept, and that in the keychain
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.load(URLRequest(url: url))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.isLoading = $isLoading
        context.coordinator.onCookie = onCookie
        context.coordinator.host = url.host() ?? ""
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var isLoading: Binding<Bool>?
        var onCookie: ((GCWebCookie) -> Void)?
        /// Whose cookies are taken over - the host of the sign-in page.
        var host = ""
        private var reported = false

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            isLoading?.wrappedValue = true
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoading?.wrappedValue = false
            // The sign-in page itself already sets cookies; only once it has led somewhere else is the
            // session really there.
            let path = webView.url?.path.lowercased() ?? ""
            guard !path.contains("/account/signin"), !reported else { return }
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
                guard let self, !self.reported else { return }
                // the whole jar of this site, not only `gspkauth`: geocaching.com sets more than one
                // cookie while signing in, and with the session cookie alone some pages send the
                // visitor round in circles (see GCWebCookie.others)
                let ours = cookies.filter {
                    GCWebCookie.belongs(domain: $0.domain, to: self.host) && !$0.value.isEmpty
                }
                guard let auth = ours.first(where: { $0.name == GCWebCookie.authName }) else { return }
                var others: [String: String] = [:]
                for cookie in ours where cookie.name != GCWebCookie.authName {
                    others[cookie.name] = cookie.value
                }
                self.reported = true
                self.onCookie?(GCWebCookie(value: auth.value, others: others))
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
            isLoading?.wrappedValue = false
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                     withError error: any Error) {
            isLoading?.wrappedValue = false
        }
    }
}
