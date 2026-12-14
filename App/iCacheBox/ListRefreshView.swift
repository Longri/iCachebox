import CacheboxCore
import SwiftUI

/// "Liste aktualisieren": pick what is fetched, then watch the progress bar.
///
/// Not in Cachebox (there the official API refreshes a list in batches). Because every cache costs its own
/// request here, the dialog says beforehand how many that is and roughly how long it will take, and while
/// it runs it shows the bar, the cache in flight and the time left, with a button that stops it.
struct ListRefreshView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    /// Which caches are fetched.
    enum Scope: String, CaseIterable, Identifiable {
        case shown, all
        var id: Self { self }
        var title: String {
            switch self {
            case .shown: "Angezeigte"
            case .all: "Ganze Liste"
            }
        }
    }

    @State private var scope: Scope = .shown

    private var refresh: ListRefresh { state.listRefresh }
    private var progress: ListRefresh.Progress? { refresh.progress }

    private var codes: [String] {
        switch scope {
        case .all: state.lists.caches.map(\.code)
        case .shown: state.listUI.shown(in: state.lists).map(\.cache.code)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if refresh.isRunning || progress != nil {
                        running
                    } else {
                        setup
                    }
                }
                .padding(12)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
        .background(Color.cacheboxActivity.ignoresSafeArea())
        .environment(\.colorScheme, .light)      // Cachebox day skin
        .interactiveDismissDisabled(refresh.isRunning)
    }

    private var header: some View {
        Text("Liste aktualisieren")
            .font(.headline)
            .foregroundStyle(Color.black)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Color.cacheboxFrame)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Before the run

    private var setup: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Holt von geocaching.com, was auf der Seite jedes Caches steht: Favoritenpunkte, "
                 + "Status, Größe, D/T, Owner, Koordinaten, Beschreibung, Hinweis und Wegpunkte. "
                 + "Die Logs kommen weiter einzeln über „Cache aktualisieren“.")
                .font(.subheadline)
                .foregroundStyle(Color(white: 0.15))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                ForEach(Scope.allCases) { choice in
                    Button {
                        scope = choice
                    } label: {
                        CacheboxToggleLabel(title: choice.title, isOn: scope == choice)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(CacheboxButtonStyle())
                    .accessibilityAddTraits(scope == choice ? .isSelected : [])
                }
            }
            .frame(height: 50)
            Button {
                refresh.includesImages.toggle()
            } label: {
                CacheboxToggleLabel(title: "Bilder mitladen", isOn: refresh.includesImages)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(CacheboxButtonStyle())
            .frame(height: 50)
            .accessibilityAddTraits(refresh.includesImages ? .isSelected : [])
            Text(refresh.includesImages
                 ? "Lädt auch die Spoilerbilder und die Bilder aus der Beschreibung auf das Gerät, damit sich "
                   + "die Caches ohne Netz lesen lassen. Jedes Bild ist eine eigene Anfrage und braucht Platz – "
                   + "bei vielen Caches dauert der Lauf deutlich länger."
                 : "Ohne Haken bleiben die Bilder online; ohne Netz fehlen sie dann in der Beschreibung.")
                .font(.footnote)
                .foregroundStyle(Color(white: 0.3))
                .fixedSize(horizontal: false, vertical: true)
            Text(estimate)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color(white: 0.08))
            Text("Jeder Cache ist eine eigene Anfrage – geocaching.com hat dafür keine Sammelabfrage. "
                 + "Der Lauf hält sich an eine Pause zwischen den Anfragen und lässt sich "
                 + "jederzeit abbrechen; was bis dahin geholt wurde, bleibt gespeichert.")
                .font(.footnote)
                .foregroundStyle(Color(white: 0.3))
                .fixedSize(horizontal: false, vertical: true)
            if let reason = blockedReason {
                Text(reason)
                    .font(.footnote)
                    .foregroundStyle(Color(red: 0.55, green: 0.1, blue: 0))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var estimate: String {
        let count = codes.count
        guard count > 0 else { return "Kein Cache ausgewählt." }
        let seconds = Double(count) * Self.secondsPerCache
        return "\(count) Cache\(count == 1 ? "" : "s") – etwa \(Self.duration(seconds))"
            + (refresh.includesImages ? " plus Bilder" : "")
    }

    /// A page plus the pause: measured against the test server it is well under a second, over mobile data
    /// more. One and a half seconds is the number the estimate uses.
    private static let secondsPerCache: Double = 1.5

    static func duration(_ seconds: Double) -> String {
        if seconds < 60 { return "\(max(1, Int(seconds.rounded()))) Sekunden" }
        let minutes = Int((seconds / 60).rounded())
        if minutes < 60 { return "\(minutes) Minute\(minutes == 1 ? "" : "n")" }
        let hours = Double(minutes) / 60
        return String(format: "%.1f Stunden", hours).replacingOccurrences(of: ".", with: ",")
    }

    private var blockedReason: String? {
        if !state.web.isEnabled { return "Der Zugriff auf geocaching.com ist ausgeschaltet (Mehr › Einstellungen)." }
        if !state.web.isSignedIn { return "Nicht bei geocaching.com angemeldet (Mehr › Geocaching-Konto)." }
        if state.lists.currentName == nil { return "Keine Liste geöffnet." }
        return nil
    }

    // MARK: - While it runs

    @ViewBuilder
    private var running: some View {
        if let progress {
            VStack(alignment: .leading, spacing: 10) {
                ProgressView(value: progress.fraction)
                    .tint(Color(red: 0.15, green: 0.45, blue: 0.1))
                    .accessibilityLabel("Fortschritt")
                    .accessibilityValue("\(progress.done) von \(progress.total)")
                Text("\(min(progress.done + (refresh.isRunning ? 1 : 0), progress.total)) von \(progress.total)")
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Color(white: 0.08))
                if refresh.isRunning {
                    Text(progress.code.isEmpty ? " " : progress.code)
                        .font(.subheadline)
                        .foregroundStyle(Color(white: 0.2))
                    if let remaining = progress.remaining {
                        Text("noch etwa \(Self.duration(remaining))")
                            .font(.subheadline)
                            .foregroundStyle(Color(white: 0.3))
                    }
                }
                if let summary = refresh.summary {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(Color(white: 0.08))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let error = refresh.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(Color(red: 0.55, green: 0.1, blue: 0))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Buttons

    private var buttons: some View {
        HStack(spacing: 6) {
            if !refresh.isRunning && refresh.summary == nil {
                Button {
                    start()
                } label: {
                    Text("Aktualisieren").frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .disabled(blockedReason != nil || codes.isEmpty)
            }
            Button {
                if refresh.isRunning {
                    refresh.cancel()
                } else {
                    refresh.clear()      // the next "Liste aktualisieren …" starts fresh
                    dismiss()
                }
            } label: {
                Text(refresh.isRunning ? "Abbruch" : (refresh.summary == nil ? "Abbruch" : "Fertig"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .font(.title3.weight(.semibold))
        .foregroundStyle(Color(white: 0.08))
        .buttonStyle(CacheboxButtonStyle())
        .frame(height: 56)
        .padding(8)
        .background(Color.cacheboxActivity)
    }

    private func start() {
        state.refreshList(codes: codes)
    }
}
