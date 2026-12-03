import CacheboxCore
import Foundation
import Observation

/// The connection to the web pages of geocaching.com (logs, log images, spoiler).
///
/// Geocaching HQ has handed out no key for the official API, so the logs come from the pages the website
/// itself uses. That is not a documented interface and not covered by the terms of use, so it is off until
/// the user switches it on in Mehr › Einstellungen and signs in. Nothing in here ever runs by itself.
///
/// The password never reaches the app: the user signs in on geocaching.com's own page in a web view and
/// only the session cookie is taken over (`GeocachingWebSignInView`).
@MainActor
@Observable
final class GeocachingWebAccount {
    enum Status: Equatable {
        case signedOut
        case signedIn(username: String, premium: Bool)
    }

    private enum Key {
        static let enabled = "geocaching.web.enabled"
        static let username = "geocaching.web.username"
        static let premium = "geocaching.web.premium"
        static let downloadImages = "geocaching.web.downloadImages"
    }

    /// The switch in the settings. Switching it off signs out and forgets the cookie.
    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            UserDefaults.standard.set(isEnabled, forKey: Key.enabled)
            if !isEnabled { signOut() }
        }
    }

    /// Whether a refresh also fetches the images right away.
    var downloadsImages: Bool {
        didSet { UserDefaults.standard.set(downloadsImages, forKey: Key.downloadImages) }
    }

    private(set) var status: Status = .signedOut
    private(set) var isWorking = false
    /// What went wrong last, for the settings page.
    private(set) var lastError: String?
    /// The sign-in sheet is up.
    var showsSignIn = false
    /// The names of the cookies of the current session - for the account page, so that it is visible
    /// whether the whole jar came across or only `gspkauth`.
    private(set) var cookieNames: [String] = []

    let session: GCWebSession
    let provider: GCWebProvider
    let images: CacheImageStore

    var isSignedIn: Bool {
        if case .signedIn = status { true } else { false }
    }

    var username: String? {
        if case .signedIn(let name, _) = status { name } else { nil }
    }

    /// Premium or Charter. Some filters of the cache search work only for those accounts.
    var isPremiumMember: Bool {
        if case .signedIn(_, let premium) = status { premium } else { false }
    }

    init(session: GCWebSession = GCWebSession(addresses: GeocachingKeys.webAddresses()),
         images: CacheImageStore = .documents()) {
        self.session = session
        provider = GCWebProvider(session: session)
        self.images = images
        let defaults = UserDefaults.standard
        isEnabled = defaults.bool(forKey: Key.enabled)
        downloadsImages = defaults.object(forKey: Key.downloadImages) as? Bool ?? true
    }

    /// Shows the sign-in of the last launch again. The name comes from `UserDefaults` at once; whether the
    /// cookie still works only shows at the first refresh - the session is not poked on every launch.
    func restore() async {
        guard isEnabled, await session.hasCookie() else { return }
        let defaults = UserDefaults.standard
        let name = defaults.string(forKey: Key.username) ?? ""
        guard !name.isEmpty else { return }
        status = .signedIn(username: name, premium: defaults.bool(forKey: Key.premium))
        cookieNames = await session.cookieNames()
    }

    /// Takes over the cookie the user's own sign-in produced and asks geocaching.com who that is.
    func finishSignIn(cookie: GCWebCookie) async {
        isWorking = true
        lastError = nil
        defer { isWorking = false }
        do {
            let user = try await session.signIn(cookie: cookie)
            status = .signedIn(username: user.username, premium: user.isPremium)
            cookieNames = await session.cookieNames()
            UserDefaults.standard.set(user.username, forKey: Key.username)
            UserDefaults.standard.set(user.isPremium, forKey: Key.premium)
        } catch {
            status = .signedOut
            lastError = error.localizedDescription
        }
    }

    func signOut() {
        status = .signedOut
        lastError = nil
        cookieNames = []
        UserDefaults.standard.removeObject(forKey: Key.username)
        UserDefaults.standard.removeObject(forKey: Key.premium)
        let session = session
        Task { await session.signOut() }
    }

    /// Everything that has to be true before a cache can be refreshed.
    func check() throws {
        guard isEnabled else { throw GCWebError.notEnabled }
        guard isSignedIn else { throw GCWebError.notSignedIn }
    }

    /// An expired session puts the user back on the sign-in button instead of leaving a dead state behind.
    ///
    /// A page that sends us to the sign-in form need not mean the cookie is spent, so the server is asked
    /// who we are before a working sign-in is thrown away - otherwise the user signs in again for nothing.
    func handle(_ error: any Error) {
        lastError = error.localizedDescription
        guard let error = error as? GCWebError, error.isSessionExpired else { return }
        let session = session
        Task { @MainActor in
            if let user = try? await session.user(forceReload: true), user.isLoggedIn { return }
            signOut()
        }
    }
}
