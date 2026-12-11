import SwiftUI

/// Main button 5: account, import, maps, settings (Cachebox: main button 5). Drawn like the cache list in the
/// Cachebox day skin, also in dark mode: green background, the entries as boxes in white and light grey in turn,
/// green lines between the groups.
struct MoreView: View {
    @Environment(AppState.self) private var state
    @AppStorage(StorageKey.onboardingCompleted) private var onboardingCompleted = true
    /// Asked in the background when the page appears, so that the version below is already coloured.
    private let github = GitHubVersionCheck.shared

    var body: some View {
        NavigationStack {
            List {
                NavigationLink {
                    AccountView().cacheboxArrival()
                } label: {
                    LabeledContent {
                        Text(accountStatus)
                    } label: {
                        Label("Geocaching-Konto", systemImage: "person.crop.circle")
                    }
                }
                .cacheboxListRow(index: 0)
                CacheboxDivider().cacheboxListDivider()
                NavigationLink {
                    ImportView().cacheboxArrival()
                } label: {
                    Label("GPX importieren", systemImage: "square.and.arrow.down")
                }
                .cacheboxListRow(index: 1)
                NavigationLink {
                    PocketQueryView().cacheboxArrival()
                } label: {
                    Label("Pocket Queries", systemImage: "tray.and.arrow.down")
                }
                .cacheboxListRow(index: 2)
                NavigationLink {
                    MapDownloadView().cacheboxArrival()
                } label: {
                    Label("Karten und Themes", systemImage: "map")
                }
                .cacheboxListRow(index: 3)
                NavigationLink {
                    QuickButtonsView().cacheboxArrival()
                } label: {
                    Label("Schnellzugriffe", systemImage: "rectangle.grid.1x2")
                }
                .cacheboxListRow(index: 4)
                NavigationLink {
                    SettingsView().cacheboxArrival()
                } label: {
                    Label("Einstellungen", systemImage: "gearshape")
                }
                .cacheboxListRow(index: 5)
                CacheboxDivider().cacheboxListDivider()
                row("Hilfe", "questionmark.circle", index: 6)
                Button {
                    withAnimation { onboardingCompleted = false }
                } label: {
                    Label("Willkommensseite zeigen", systemImage: "hand.wave")
                }
                .cacheboxListRow(index: 7)
                NavigationLink {
                    AboutView().cacheboxArrival()
                } label: {
                    LabeledContent {
                        Text(AppVersion.version)
                            .monospacedDigit()
                            .foregroundStyle(github.state.color)
                    } label: {
                        Label("Über", systemImage: "info.circle")
                    }
                }
                .cacheboxListRow(index: 8)
            }
            .cacheboxPage()
            .navigationTitle("Mehr")
            .task { github.check() }
        }
        .environment(\.colorScheme, .light)   // also the navigation bar and the pages behind the entries
    }

    /// The name of whichever sign-in is there - the official API if it ever gets a key, otherwise the
    /// sign-in on the website.
    private var accountStatus: String {
        switch state.account.status {
        case .signedIn(let username, _): username
        case .signedOut: state.web.username ?? "Nicht angemeldet"
        }
    }

    private func row(_ title: String, _ symbol: String, index: Int) -> some View {
        NavigationLink {
            ContentUnavailableView(title, systemImage: symbol, description: Text("Noch nicht umgesetzt."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.cacheboxBackground)
                .navigationTitle(title)
                .cacheboxArrival()
        } label: {
            Label(title, systemImage: symbol)
        }
        .cacheboxListRow(index: index)
    }
}
