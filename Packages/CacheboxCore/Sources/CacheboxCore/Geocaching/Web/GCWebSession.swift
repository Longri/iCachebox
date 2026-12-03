import Foundation

// The addresses and the shape of the answers below were taken from the public c:geo sources
// (Apache-2.0, github.com/cgeo/cgeo, commit 5c2242e7016c2c4280c8eea476c560dc06451e41 of 29.11.2026),
// files GCLogin.java, GCParser.java and GCConstants.java. No code was copied; this is a Swift
// implementation written against the same endpoints. iCacheBox never identifies itself as c:geo and
// claims none of its arrangements with Groundspeak.
//
// These are internal pages of geocaching.com, not a documented API. Using them is a decision of the
// user of this app: the whole web provider sits behind a switch that is off by default.

/// What can go wrong on the way to geocaching.com's web pages.
public enum GCWebError: Error, LocalizedError, Equatable {
    /// The user has not turned the web provider on.
    case notEnabled
    /// No session cookie stored - the user has to sign in first.
    case notSignedIn
    /// The cookie is there but the server does not accept it any more.
    case sessionExpired
    /// 429 or 403 with a rate limit hint; `retryAfter` as the server gave it.
    case rateLimited(retryAfter: TimeInterval?)
    /// The server refused the request; no second try with another identity is made.
    case forbidden
    /// Only premium members may see this.
    case premiumOnly
    case notFound
    case http(status: Int)
    /// The page or the JSON is not shaped as expected any more - stop instead of storing rubbish
    /// (connector document, "Bei Strukturänderungen Parser kontrolliert fehlschlagen lassen").
    case parserChanged(String)
    case network(String)

    public var errorDescription: String? {
        switch self {
        case .notEnabled:
            "Der Zugriff auf geocaching.com ist in den Einstellungen ausgeschaltet."
        case .notSignedIn:
            "Nicht bei geocaching.com angemeldet."
        case .sessionExpired:
            "Die Anmeldung bei geocaching.com ist abgelaufen – bitte neu anmelden."
        case .rateLimited(let retryAfter):
            if let retryAfter {
                "Zu viele Anfragen an geocaching.com – in \(Int(retryAfter.rounded())) s wieder versuchen."
            } else {
                "Zu viele Anfragen an geocaching.com – später wieder versuchen."
            }
        case .forbidden:
            "geocaching.com hat die Anfrage abgelehnt."
        case .premiumOnly:
            "Dieser Cache ist nur für Premium-Mitglieder sichtbar."
        case .notFound:
            "Der Cache ist auf geocaching.com nicht zu finden."
        case .http(let status):
            "geocaching.com antwortet mit Fehler \(status)."
        case .parserChanged(let what):
            "geocaching.com hat die Seite geändert (\(what)) – die Funktion ist bis zu einem Update aus."
        case .network(let detail):
            "Keine Verbindung zu geocaching.com (\(detail))."
        }
    }
}

/// The session cookie of geocaching.com, as the user's own sign-in in the web view produced it.
///
/// The app never sees or asks for the password: the user signs in on geocaching.com's own page, and only
/// the cookie the browser got is taken over (c:geo does the same in its manual login).
public struct GCWebCookie: Codable, Equatable, Sendable {
    /// `gspkauth` - the cookie that carries the session.
    public static let authName = "gspkauth"

    public var name: String
    public var value: String
    /// When the app took the cookie over; the server decides the real lifetime.
    public var savedAt: Date

    public init(name: String = GCWebCookie.authName, value: String, savedAt: Date = Date()) {
        self.name = name
        self.value = value
        self.savedAt = savedAt
    }

    /// The `Cookie` header for a request.
    public var header: String { "\(name)=\(value)" }
}

/// Where the session cookie is kept between launches.
public protocol GCWebCookieStoring: Sendable {
    func load() throws -> GCWebCookie?
    func save(_ cookie: GCWebCookie) throws
    func clear() throws
}

/// Keeps the session cookie in the keychain - it is as good as a password.
public struct GCWebKeychainStore: GCWebCookieStoring {
    private let store: GeocachingKeychainStore

    public init(service: String = "de.team-cachebox.icachebox.geocaching", account: String = "web-cookie") {
        store = GeocachingKeychainStore(service: service, account: account)
    }

    public func load() throws -> GCWebCookie? {
        guard let data = try store.loadData() else { return nil }
        return try? JSONDecoder().decode(GCWebCookie.self, from: data)
    }

    public func save(_ cookie: GCWebCookie) throws {
        try store.saveData(try JSONEncoder().encode(cookie))
    }

    public func clear() throws { try store.clear() }
}

/// Store for tests and previews - keeps the cookie in memory only.
public final class GCWebMemoryCookieStore: GCWebCookieStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var cookie: GCWebCookie?

    public init(cookie: GCWebCookie? = nil) { self.cookie = cookie }

    public func load() throws -> GCWebCookie? { lock.withLock { cookie } }
    public func save(_ cookie: GCWebCookie) throws { lock.withLock { self.cookie = cookie } }
    public func clear() throws { lock.withLock { cookie = nil } }
}

/// The signed-in user, out of `/play/serverparameters/params` (c:geo `GCLogin.ServerParameters`).
public struct GCWebUser: Equatable, Sendable {
    public var username: String
    public var referenceCode: String
    /// `Basic`, `Premium`, `Charter`.
    public var userType: String
    public var isLoggedIn: Bool
    /// The date format the account is set to, e.g. `MM/dd/yyyy` - the logbook writes its dates in it.
    public var dateFormat: String
    public var avatarURL: String

    public init(username: String = "", referenceCode: String = "", userType: String = "",
                isLoggedIn: Bool = false, dateFormat: String = "", avatarURL: String = "") {
        self.username = username
        self.referenceCode = referenceCode
        self.userType = userType
        self.isLoggedIn = isLoggedIn
        self.dateFormat = dateFormat
        self.avatarURL = avatarURL
    }

    public var isPremium: Bool {
        let type = userType.lowercased()
        return type == "premium" || type == "charter"
    }
}

/// Talks to the web pages of geocaching.com with the session cookie of the signed-in user.
///
/// No sign-in happens in here: the user signs in on geocaching.com itself in a web view, the app takes the
/// cookie over and hands it to `signIn`. That keeps this type free of UIKit and testable, like
/// `GeocachingAuthenticator` for the official API.
public actor GCWebSession {
    /// Where the pages live; a test server takes its place in tests.
    public struct Addresses: Sendable {
        public var web: URL
        /// Where the images lie; the logbook only names the file.
        public var imageCDN: URL

        public init(web: URL = URL(string: "https://www.geocaching.com")!,
                    imageCDN: URL = URL(string: "https://imgcdn.geocaching.com")!) {
            self.web = web
            self.imageCDN = imageCDN
        }
    }

    public nonisolated let addresses: Addresses
    /// Sent as `User-Agent`. Never the name of another client - iCacheBox says who it is.
    public nonisolated let userAgent: String

    private let store: any GCWebCookieStoring
    private let http: any GeocachingHTTPClient
    private var cookie: GCWebCookie?
    private var loadedCookie = false
    private var cachedUser: GCWebUser?

    public init(store: any GCWebCookieStoring = GCWebKeychainStore(),
                http: any GeocachingHTTPClient = GeocachingURLSessionClient(),
                addresses: Addresses = Addresses(),
                userAgent: String = "iCacheBox") {
        self.store = store
        self.http = http
        self.addresses = addresses
        self.userAgent = userAgent
    }

    /// The page the user signs in on. `returnUrl` leads to a small page, so that the web view is done quickly.
    public nonisolated var signInURL: URL {
        addresses.web.appending(path: "/account/signin")
            .appending(queryItems: [URLQueryItem(name: "returnUrl", value: "/play/search")])
    }

    // MARK: - Sign in and out

    /// Takes over the cookie the user's sign-in in the web view produced and checks it right away.
    @discardableResult
    public func signIn(cookie: GCWebCookie) async throws -> GCWebUser {
        self.cookie = cookie
        loadedCookie = true
        cachedUser = nil
        do {
            let user = try await user(forceReload: true)
            guard user.isLoggedIn else { throw GCWebError.sessionExpired }
            try store.save(cookie)
            return user
        } catch {
            self.cookie = nil
            throw error
        }
    }

    public func signOut() {
        cookie = nil
        cachedUser = nil
        loadedCookie = true
        try? store.clear()
    }

    /// Whether a cookie is stored at all - says nothing about whether the server still likes it.
    public func hasCookie() -> Bool {
        (try? currentCookie()) != nil
    }

    /// The signed-in user. Also the cheapest way to see whether the session still works.
    public func user(forceReload: Bool = false) async throws -> GCWebUser {
        if !forceReload, let cachedUser { return cachedUser }
        let text = try await text(for: addresses.web.appending(path: "/play/serverparameters/params"))
        guard let user = GCWebParser.serverParameters(text) else {
            throw GCWebError.parserChanged("serverparameters")
        }
        guard user.isLoggedIn else { throw GCWebError.sessionExpired }
        cachedUser = user
        return user
    }

    /// The date format of the account, needed to read the dates of the logbook. `MM/dd/yyyy` if unknown.
    public func dateFormat() async -> String {
        let format = (try? await user().dateFormat) ?? ""
        return format.isEmpty ? GCWebParser.defaultDateFormat : format
    }

    // MARK: - Requests

    /// A page as text.
    public func text(for url: URL) async throws -> String {
        let data = try await data(for: url)
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw GCWebError.parserChanged("Antwort ist kein Text")
        }
        return text
    }

    /// A page or a file. Keeps its hands off 401/403: no second try with another identity, no automatic
    /// repeat (connector document, section 6).
    public func data(for url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(try currentCookie().header, forHTTPHeaderField: "Cookie")
        let (data, response): (Data, HTTPURLResponse)
        do {
            (data, response) = try await http.send(request)
        } catch {
            throw GCWebError.network(error.localizedDescription)
        }
        switch response.statusCode {
        case 200...299:
            // the sign-in page with status 200 means the cookie is spent
            if GCWebParser.isSignInPage(data) { throw GCWebError.sessionExpired }
            return data
        case 302, 401:
            throw GCWebError.sessionExpired
        case 403:
            throw GCWebError.forbidden
        case 404:
            throw GCWebError.notFound
        case 429:
            throw GCWebError.rateLimited(retryAfter: Self.retryAfter(from: response))
        default:
            throw GCWebError.http(status: response.statusCode)
        }
    }

    private func currentCookie() throws -> GCWebCookie {
        if !loadedCookie {
            cookie = try? store.load()
            loadedCookie = true
        }
        guard let cookie, !cookie.value.isEmpty else { throw GCWebError.notSignedIn }
        return cookie
    }

    static func retryAfter(from response: HTTPURLResponse) -> TimeInterval? {
        guard let value = response.value(forHTTPHeaderField: "Retry-After") else { return nil }
        return TimeInterval(value)
    }
}
