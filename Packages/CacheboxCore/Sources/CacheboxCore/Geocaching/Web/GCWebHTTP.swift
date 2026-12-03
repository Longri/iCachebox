import Foundation
import os

/// Fetches the web pages of geocaching.com and walks the redirects itself.
///
/// `URLSession` follows redirects on its own, and that breaks this session in two ways:
///
/// * It takes cookies out of its own storage (`HTTPCookieStorage.shared` for `URLSession.shared`) and
///   puts them in place of the `Cookie` header the request carries. The session cookie is handed over
///   by hand here - it comes from the user's sign-in in the web view and is kept in the keychain, not
///   in any cookie jar - so on the redirect it is gone. geocaching.com then sees a visitor who is not
///   signed in and sends them to the sign-in page, which sends them back, and so on until the system
///   gives up with "too many HTTP redirects". Every cache page goes through a redirect
///   (`/geocache/GC123` answers 301 and points at `/geocache/GC123_the-name`), so this hit every
///   single refresh.
/// * A redirect to the sign-in page means the session is spent. Followed silently, that ends in the
///   same error about redirects instead of a sentence the user can act on.
///
/// So: no cookie storage at all, the headers of the request are carried over by hand, and the walk
/// stops at the sign-in page and after `maxRedirects` steps.
///
/// Having no cookie storage costs one thing a browser does without thinking: a page that sets a cookie
/// and then points at its own address never saw what it had set, so it pointed again, and again. That is
/// what the device ran into. `merging` therefore folds the `Set-Cookie` of an answer into the next step
/// of the walk - inside this one walk only, and only as long as it stays on the same site.
public final class GCWebURLSessionClient: GeocachingHTTPClient, @unchecked Sendable {
    /// How many redirects one request may take. A cache page needs one, a download may need two; more
    /// than a handful means the server is sending us in circles.
    public static let maxRedirects = 5

    /// Writes every step to the console, so that an Xcode log of a run on a device shows what
    /// geocaching.com answered. Paths and status codes only - never a cookie, and never a query
    /// string (the logbook carries the user's token in one).
    static let log = Logger(subsystem: "de.cachebox.icachebox", category: "geocaching-web")

    private let session: URLSession
    private let delegate = StopAtRedirect()

    public init(configuration: URLSessionConfiguration = .ephemeral) {
        // the cookie we send is the one from `GCWebSession`, never one URLSession picked up somewhere
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        session = URLSession(configuration: configuration)
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var current = request
        current.httpShouldHandleCookies = false
        var seen: [URL] = [request.url].compactMap { $0 }
        var trail: [String] = []
        for _ in 0...Self.maxRedirects {
            let (data, response) = try await once(current)
            let cookies = (current.value(forHTTPHeaderField: "Cookie") ?? "")
                .split(separator: ";").count
            let step = "\(current.httpMethod ?? "GET") \(Self.pathAndQuery(of: current.url))"
                + " [\(cookies) Cookies] → \(response.statusCode), \(data.count) Bytes"
            Self.log.info("\(step, privacy: .public)")
            // the names of what the answer sets, never a single value - a cookie is as good as a password
            let names = Self.setCookies(of: response, at: current.url ?? request.url!).map(\.name)
            if !names.isEmpty {
                Self.log.info("   setzt \(names.joined(separator: ", "), privacy: .public)")
            }
            guard let next = Self.redirect(of: current, response: response) else { return (data, response) }
            let target = next.url ?? current.url!
            Self.log.info("   weiter nach \(Self.pathAndQuery(of: target), privacy: .public)")
            trail.append("\(Self.path(of: current.url)) →\(response.statusCode) \(Self.path(of: target))")
            // a redirect to the sign-in page is the answer: the session is spent. Saying so here, with
            // the way it took, beats walking into the loop and reporting it as a transport error.
            if GCWebParser.isSignInURL(target) {
                Self.log.error("Anmeldeseite - die Sitzung zählt nicht mehr")
                throw GCWebError.sessionExpired(trail.suffix(2).joined(separator: ", "))
            }
            seen.append(target)
            current = next
        }
        Self.log.error("Umleitungsschleife: \(trail.joined(separator: ", "), privacy: .public)")
        throw GCWebError.redirectLoop(seen.map { $0.absoluteString })
    }

    private func once(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request, delegate: delegate)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }

    /// The next request of a redirect, or nil if this answer is not one.
    ///
    /// The headers of the request are carried over, the session cookie only as long as the answer stays
    /// on the same site - it is as good as a password and has no business at a third party's host.
    static func redirect(of request: URLRequest, response: HTTPURLResponse) -> URLRequest? {
        guard (300...399).contains(response.statusCode), response.statusCode != 304,
              let location = response.value(forHTTPHeaderField: "Location"),
              let target = URL(string: location, relativeTo: request.url)?.absoluteURL,
              target.scheme == "https" || target.scheme == "http" else { return nil }
        var next = request
        next.url = target
        let method = request.httpMethod ?? "GET"
        if response.statusCode == 303 || ([301, 302].contains(response.statusCode) && method != "GET"
            && method != "HEAD") {
            next.httpMethod = "GET"
            next.httpBody = nil
        }
        if sameSite(request.url, target) {
            let set = setCookies(of: response, at: request.url ?? target)
            next.setValue(merging(request.value(forHTTPHeaderField: "Cookie"), with: set),
                          forHTTPHeaderField: "Cookie")
        } else {
            next.setValue(nil, forHTTPHeaderField: "Cookie")
            // the token of /api/proxy is as good as the session; it has no business at another host
            next.setValue(nil, forHTTPHeaderField: "Authorization")
        }
        return next
    }

    /// The cookies an answer sets.
    static func setCookies(of response: HTTPURLResponse, at url: URL) -> [HTTPCookie] {
        var fields: [String: String] = [:]
        for (key, value) in response.allHeaderFields {
            if let key = key as? String, let value = value as? String { fields[key] = value }
        }
        return HTTPCookie.cookies(withResponseHeaderFields: fields, for: url)
    }

    /// Folds the cookies an answer sets into the `Cookie` header of the next step of the walk.
    ///
    /// A browser does this without thinking about it. This client has no cookie storage at all - the
    /// session comes out of the keychain and is put in by hand - so without this a page that sets
    /// something and then points at itself never gets what it asked for, and the walk goes in circles.
    /// Only inside one walk and only on the same site: nothing is kept past the answer, and no value is
    /// ever written to the console.
    static func merging(_ cookie: String?, with set: [HTTPCookie]) -> String? {
        guard !set.isEmpty else { return cookie }
        var order: [String] = []
        var values: [String: String] = [:]
        for part in (cookie ?? "").split(separator: ";") {
            let piece = part.trimmingCharacters(in: .whitespaces)
            guard let equals = piece.firstIndex(of: "=") else { continue }
            let name = String(piece[piece.startIndex..<equals])
            if values[name] == nil { order.append(name) }
            values[name] = String(piece[piece.index(after: equals)...])
        }
        let now = Date()
        for item in set {
            // an answer that lets a cookie expire takes it away instead of handing a dead value on
            if let expires = item.expiresDate, expires <= now {
                values[item.name] = nil
                continue
            }
            if values[item.name] == nil { order.append(item.name) }
            values[item.name] = item.value
        }
        let joined = order.compactMap { name in values[name].map { "\(name)=\($0)" } }
        return joined.isEmpty ? nil : joined.joined(separator: "; ")
    }

    /// An address as its path alone, for the trail in an error message.
    static func path(of url: URL?) -> String {
        guard let url else { return "?" }
        let path = url.path(percentEncoded: false)
        return path.isEmpty ? url.absoluteString : path
    }

    /// Path and query for the console, with anything that could be a secret taken out: the logbook
    /// carries the user's `tkn` in its query, and that is as good as a password.
    static func pathAndQuery(of url: URL?) -> String {
        guard let url, let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return path(of: url)
        }
        let secret = ["tkn", "token", "key", "auth", "access_token", "code"]
        let items = (parts.queryItems ?? []).map { item -> String in
            secret.contains(item.name.lowercased())
                ? "\(item.name)=…"
                : "\(item.name)=\(item.value ?? "")"
        }
        return path(of: url) + (items.isEmpty ? "" : "?" + items.joined(separator: "&"))
    }

    /// Same host, or both inside geocaching.com (the images sit on `imgcdn.geocaching.com`).
    static func sameSite(_ from: URL?, _ to: URL) -> Bool {
        guard let from = from?.host()?.lowercased(), let to = to.host()?.lowercased() else { return false }
        if from == to { return true }
        let site = "geocaching.com"
        return (from == site || from.hasSuffix("." + site)) && (to == site || to.hasSuffix("." + site))
    }

    /// Hands every redirect back to `send` instead of letting URLSession walk it.
    private final class StopAtRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
}
