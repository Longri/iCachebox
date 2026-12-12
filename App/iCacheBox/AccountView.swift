import CacheboxCore
import SwiftUI

/// Mehr › Geocaching-Konto: the sign-in at geocaching.com, in the Cachebox day skin.
///
/// Two ways in, and only one of them works today:
/// * the website itself - the user signs in on geocaching.com's own page, iCacheBox keeps the session
///   cookie and uses it for pocket queries, logs and images;
/// * the official API, which needs a key from Geocaching HQ. There is none for iOS, so that section is not
///   shown at all - `isConfigured` is false and the view has nothing to say about it.
struct AccountView: View {
    @Environment(AppState.self) private var state

    private var web: GeocachingWebAccount { state.web }

    var body: some View {
        @Bindable var web = state.web
        List {
            CacheboxListText("Anmeldung über die Webseite", isHeader: true)
            Toggle(isOn: $web.isEnabled) {
                Label("Zugriff auf geocaching.com", systemImage: "globe")
            }
            .cacheboxListRow(index: 0)
            CacheboxListText("Damit holt iCacheBox deine Pocket Queries, Logs und Bilder von denselben "
                             + "Seiten, die die Webseite selbst benutzt. Das ist keine dokumentierte "
                             + "Schnittstelle und von den Nutzungsbedingungen nicht gedeckt – im "
                             + "schlimmsten Fall sperrt Groundspeak das Konto. Nichts läuft von allein: "
                             + "geladen wird nur, wenn du es im Menü oder in der Liste der Pocket Queries "
                             + "anstößt.")
            if web.isEnabled {
                webAccount
            }
            // Without a key from Geocaching HQ the official interface is nothing the user can act on, so
            // the section stays out of the view entirely instead of explaining a door that stays shut.
            // The code behind it is untouched and shows up again the moment a key is there.
            if state.account.isConfigured {
                CacheboxDivider().cacheboxListDivider()
                apiSection
            }
        }
        .cacheboxPage()
        .navigationTitle("Geocaching-Konto")
        .sheet(isPresented: $web.showsSignIn) {
            GeocachingWebSignInView(url: web.session.signInURL) { cookie in
                Task { await state.web.finishSignIn(cookie: cookie) }
            }
        }
        .refreshable {
            // Without a key the official account has nothing to refresh, and the pull would do nothing at
            // all; then it re-reads the website session instead.
            if state.account.isConfigured {
                await state.account.refreshUser()
            } else {
                await state.web.restore()
            }
        }
    }

    // MARK: - The website

    @ViewBuilder
    private var webAccount: some View {
        if web.isWorking {
            HStack {
                ProgressView().controlSize(.small)
                Text("Anmeldung wird geprüft …")
            }
            .cacheboxListRow(index: 1)
        } else if let name = web.username {
            LabeledContent("Angemeldet als", value: name)
                .cacheboxListRow(index: 1)
            if case .signedIn(_, let premium) = web.status {
                LabeledContent("Mitgliedschaft", value: premium ? "Premium" : "Basic")
                    .cacheboxListRow(index: 2)
                if !premium {
                    CacheboxListText("Pocket Queries gibt es nur für Premium-Mitglieder.")
                }
            }
            if !web.cookieNames.isEmpty {
                LabeledContent("Sitzung", value: web.cookieNames.joined(separator: ", "))
                    .cacheboxListRow(index: 3)
                CacheboxListText("Die Namen der übernommenen Cookies – nur die Namen, nie ihr Inhalt. "
                                 + "Steht hier nur „gspkauth“, hat die Anmeldeseite nicht mehr hergegeben.")
            }
            Button(role: .destructive) {
                web.signOut()
            } label: {
                Label("Abmelden", systemImage: "person.crop.circle.badge.minus")
            }
            .cacheboxListRow(index: 3)
            CacheboxListText("Abmelden löscht die Sitzung nur auf diesem Gerät.")
        } else {
            Button {
                web.showsSignIn = true
            } label: {
                Label("Bei geocaching.com anmelden", systemImage: "person.crop.circle.badge.plus")
            }
            .cacheboxListRow(index: 1)
            CacheboxListText("Du meldest dich auf der Seite von geocaching.com selbst an. iCacheBox fragt "
                             + "kein Passwort und sieht keines – es übernimmt nur die Sitzung und legt sie "
                             + "in den Schlüsselbund.")
        }
        if let error = web.lastError {
            Label(error, systemImage: "exclamationmark.triangle")
                .cacheboxListRow(index: 4)
        }
    }

    // MARK: - The official API

    @ViewBuilder
    private var apiSection: some View {
        CacheboxListText("Offizielle Schnittstelle", isHeader: true)
        switch state.account.status {
        case .signedOut:
            if state.account.isConfigured {
                SignInButton()
                    .cacheboxListRow(index: 0)
            } else {
                Label("Kein API-Schlüssel", systemImage: "key.slash")
                    .cacheboxListRow(index: 0)
                CacheboxListText("Geocaching HQ hat für iOS keinen Schlüssel vergeben, die offizielle "
                                 + "Schnittstelle bleibt deshalb zu. Der ganze Anmeldeweg ist eingebaut "
                                 + "und wartet nur auf den Schlüssel. Bis dahin läuft alles über die "
                                 + "Webseite.")
            }
        case .signedIn(let username, let premium):
            signedIn(username: username, premium: premium)
        }
    }

    @ViewBuilder
    private func signedIn(username: String, premium: Bool) -> some View {
        let user = state.account.user
        LabeledContent("Benutzer", value: username)
            .cacheboxListRow(index: 0)
        LabeledContent("Mitgliedschaft", value: user?.membership.name ?? (premium ? "Premium" : "Basic"))
            .cacheboxListRow(index: 1)
        if let user {
            LabeledContent("Funde", value: user.findCount.formatted())
                .cacheboxListRow(index: 2)
            LabeledContent("Eigene Caches", value: user.hideCount.formatted())
                .cacheboxListRow(index: 3)
            LabeledContent("Favoritenpunkte", value: user.favoritePoints.formatted())
                .cacheboxListRow(index: 4)
            if let joined = user.joinedDate {
                LabeledContent("Dabei seit", value: joined.formatted(date: .abbreviated, time: .omitted))
                    .cacheboxListRow(index: 5)
            }
        }
        if state.account.isStaging {
            CacheboxListText("Testzugang (Staging): die App sieht nur Testdaten von Geocaching HQ, "
                + "nicht die echten Caches.")
        }
        Button("Abmelden", role: .destructive) { Task { await state.account.signOut() } }
            .cacheboxListRow(index: 6)
        CacheboxListText("Abmelden löscht den Zugang nur auf diesem Gerät. Den Zugriff ganz entziehen kannst "
            + "du in deinem Profil auf geocaching.com.")
    }
}

/// Starts the Geocaching.com sign-in, shows progress and reports failures as an alert.
/// Used on the welcome page and in the account settings.
struct SignInButton: View {
    /// Stretch the label to the full width (for bordered button styles).
    var expands = false
    var onSuccess: () -> Void = {}

    @Environment(AppState.self) private var state
    @State private var error: AccountError?

    private var signingIn: Bool { state.account.isWorking }

    var body: some View {
        Button {
            Task { await signIn() }
        } label: {
            HStack(spacing: 8) {
                if signingIn { ProgressView() }
                Text("Mit Geocaching.com anmelden")
            }
            .frame(maxWidth: expands ? .infinity : nil)
        }
        .disabled(signingIn)
        .alert(isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } }), error: error) { _ in
            Button("OK", role: .cancel) {}
        } message: { error in
            Text(error.recoverySuggestion ?? "")
        }
    }

    private func signIn() async {
        do {
            try await state.account.signIn()
            onSuccess()
        } catch AccountError.cancelled {
            // the user closed the sign-in window; nothing to report
        } catch let accountError as AccountError {
            error = accountError
        } catch {
            self.error = .failed(error.localizedDescription, recovery: nil)
        }
    }
}

#Preview {
    NavigationStack { AccountView() }
        .environment(AppState())
}
