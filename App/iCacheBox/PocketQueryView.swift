import CacheboxCore
import Observation
import SwiftUI

/// Mehr › Pocket Queries: the generated pocket queries of the signed-in account, each one a tap away from
/// being in a cache list (Cachebox: Import › "Pocket Query" over the API).
///
/// The list and the files come from the same pages the website itself uses, with the session cookie of the
/// user's own sign-in - the official API has no key for iOS (see `GeocachingAccount`). So this is behind the
/// same switch as the logs and does nothing by itself: a query is fetched only when its row is tapped.
struct PocketQueryView: View {
    /// Shown as a sheet from the import page (closes itself after starting a download).
    var isSheet = false

    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var model = PocketQueryModel()
    @State private var target = Target.queryName

    enum Target: Hashable {
        /// A list named after the query - a second download of the same query updates it.
        case queryName
        case current
        case existing(String)
    }

    private var lists: CacheListModel { state.lists }
    private var web: GeocachingWebAccount { state.web }

    var body: some View {
        List {
            if !web.isEnabled {
                CacheboxListText("Der Zugriff auf geocaching.com ist ausgeschaltet. In Mehr › Einstellungen "
                                 + "lässt er sich einschalten.")
            } else if !web.isSignedIn {
                CacheboxListText("Dafür musst du bei geocaching.com angemeldet sein.")
                Button {
                    web.showsSignIn = true
                } label: {
                    Label("Bei geocaching.com anmelden", systemImage: "person.crop.circle.badge.plus")
                }
                .cacheboxListRow(index: 0)
            } else {
                targetPicker
                CacheboxDivider().cacheboxListDivider()
                queries
            }
        }
        .cacheboxPage()
        .navigationTitle("Pocket Queries")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isSheet {
                ToolbarItem(placement: .cancellationAction) { Button("Fertig") { dismiss() } }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await model.load(web) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(model.isLoading || !web.isSignedIn)
            }
        }
        .sheet(isPresented: Bindable(web).showsSignIn) {
            GeocachingWebSignInView(url: web.session.signInURL) { cookie in
                Task {
                    await web.finishSignIn(cookie: cookie)
                    await model.load(web)
                }
            }
        }
        .task { if web.isSignedIn, model.queries.isEmpty { await model.load(web) } }
    }

    @ViewBuilder
    private var targetPicker: some View {
        CacheboxListText("Ziel", isHeader: true)
        Picker("Importieren in", selection: $target) {
            Text("Liste je Pocket Query").tag(Target.queryName)
            if let current = lists.currentName {
                Text("\(current) (geöffnet)").tag(Target.current)
            }
            ForEach(lists.lists.filter { $0.name != lists.currentName }) { list in
                Text(list.name).tag(Target.existing(list.name))
            }
        }
        .cacheboxListRow(index: 0)
        CacheboxListText(target == .queryName
                         ? "Jede Pocket Query landet in einer Liste mit ihrem Namen. Lädst du sie später "
                         + "wieder, wird dieselbe Liste aktualisiert."
                         : "Vorhandene Caches werden aktualisiert. Deine Notizen, Favoriten, "
                         + "Fund-Markierungen und korrigierten Koordinaten bleiben erhalten.")
    }

    @ViewBuilder
    private var queries: some View {
        if model.isLoading && model.queries.isEmpty {
            HStack {
                ProgressView().controlSize(.small)
                Text("Pocket Queries werden geholt …")
            }
            .cacheboxListRow(index: 0)
        } else if let error = model.error {
            Label(error, systemImage: "exclamationmark.triangle")
                .cacheboxListRow(index: 0)
        } else if model.queries.isEmpty {
            CacheboxListText("Keine fertigen Pocket Queries", isHeader: true)
            CacheboxListText("Hier stehen nur Pocket Queries, die geocaching.com schon erzeugt hat – das "
                             + "sind dieselben, die auf der Webseite zum Herunterladen bereitliegen. "
                             + "Pocket Queries anlegen und erzeugen lassen kannst du nur dort, und nur als "
                             + "Premium-Mitglied.")
        } else {
            CacheboxListText("Bereit zum Laden", isHeader: true)
            ForEach(Array(model.queries.enumerated()), id: \.element.id) { index, query in
                row(query, index: index)
            }
            CacheboxListText("geocaching.com hält eine erzeugte Pocket Query sieben Tage bereit.")
        }
    }

    private func row(_ query: GCPocketQuery, index: Int) -> some View {
        Button {
            download(query)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(query.name)
                    Text(subtitle(query))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if model.isDownloading(query) {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "square.and.arrow.down")
                }
            }
        }
        .disabled(model.isDownloading(query) || lists.importStatus?.isRunning == true)
        .cacheboxListRow(index: index)
    }

    private func subtitle(_ query: GCPocketQuery) -> String {
        var parts: [String] = []
        if let count = query.cacheCount { parts.append(Format.count(count, "Cache", "Caches")) }
        if let date = query.generatedAt {
            parts.append(date.formatted(date: .abbreviated, time: .omitted))
        }
        if let days = query.daysRemaining {
            parts.append(days == 1 ? "noch 1 Tag" : "noch \(days) Tage")
        }
        return parts.joined(separator: " · ")
    }

    private func download(_ query: GCPocketQuery) {
        Task {
            guard let file = await model.download(query, web: web) else { return }
            let name: String?
            switch target {
            case .queryName: name = query.name
            case .current: name = lists.currentName
            case .existing(let existing): name = existing
            }
            lists.importFiles([file], into: name, removeAfterImport: true)
        }
    }
}

/// Holds the pocket queries of the account and which one is being fetched right now.
@MainActor
@Observable
final class PocketQueryModel {
    private(set) var queries: [GCPocketQuery] = []
    private(set) var isLoading = false
    private(set) var error: String?
    private(set) var downloading: Set<String> = []

    func isDownloading(_ query: GCPocketQuery) -> Bool { downloading.contains(query.guid) }

    func load(_ web: GeocachingWebAccount) async {
        guard !isLoading else { return }
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            try web.check()
            queries = try await web.provider.pocketQueries()
        } catch {
            queries = []
            self.error = error.localizedDescription
            web.handle(error)
        }
    }

    /// Fetches the ZIP into a folder of its own; the import deletes it afterwards.
    func download(_ query: GCPocketQuery, web: GeocachingWebAccount) async -> URL? {
        guard !downloading.contains(query.guid) else { return nil }
        downloading.insert(query.guid)
        error = nil
        defer { downloading.remove(query.guid) }
        do {
            try web.check()
            let directory = URL.temporaryDirectory.appending(path: "PocketQueries")
            return try await web.provider.downloadPocketQuery(query, into: directory)
        } catch {
            self.error = error.localizedDescription
            web.handle(error)
            return nil
        }
    }
}

#Preview {
    NavigationStack { PocketQueryView() }
        .environment(AppState())
}
