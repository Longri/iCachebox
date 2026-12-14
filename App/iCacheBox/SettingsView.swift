import CacheboxCore
import SwiftUI
import UIKit

/// Mehr › Einstellungen, in the Cachebox day skin: the range of functions (Cachebox `SettingsShowExpert`,
/// `SettingsShowAll`, which are hidden switches there), how large the map is drawn (mapsforge
/// `DisplayModel.userScaleFactor`, not a Cachebox setting) and the approach notification (Cachebox settings
/// `SoundApproachDistance` and `switchViewApproach` under Misc).
struct SettingsView: View {
    @Environment(AppState.self) private var state
    @Environment(\.scenePhase) private var scenePhase
    /// Lets the status row flash green when a sync run finishes.
    @State private var statusFlashes = false
    /// Through AppStorage, not a binding onto UserDefaults: a plain binding writes the value but
    /// tells SwiftUI nothing, so the row is never rebuilt and keeps showing the old choice.
    @AppStorage(CacheboxHaptics.key) private var hapticStrength: HapticStrength = .medium

    var body: some View {
        @Bindable var app = state
        @Bindable var map = state.map
        @Bindable var options = state.approach.options
        @Bindable var tracks = state.tracks
        @Bindable var web = state.web
        @Bindable var cloud = state.cloud
        List {
            CacheboxListText("Rückmeldung", isHeader: true)
            Picker(selection: $hapticStrength) {
                ForEach(HapticStrength.allCases) { strength in
                    Text(strength.title).tag(strength)
                }
            } label: {
                Label("Haptik der Knöpfe", systemImage: "hand.tap")
            }
            .pickerStyle(.menu)
            .cacheboxListRow(index: 0)
            .onChange(of: hapticStrength) { _, _ in CacheboxHaptics.tap() }
            CacheboxListText("Wie stark ein Knopf unter dem Finger antwortet. Die Wahl ist gleich zu "
                             + "spüren. Auf dem iPad bleibt es still – dort fehlt die Technik dafür.")
            CacheboxDivider().cacheboxListDivider()

            CacheboxListText("Loggen", isHeader: true)
            NavigationLink {
                LogTemplatesView().cacheboxArrival()
            } label: {
                Label("Log-Vorlagen", systemImage: "text.badge.plus")
            }
            .cacheboxListRow(index: 1)
            CacheboxListText("Texte mit Platzhaltern, mit denen ein neues Log beginnt – für Fund, "
                             + "Nicht gefunden und alles andere.")
            CacheboxDivider().cacheboxListDivider()

            CacheboxListText("Funktionsumfang", isHeader: true)
            Picker(selection: $app.featureLevel) {
                ForEach(FeatureLevel.allCases) { level in
                    Text(level.title).tag(level)
                }
            } label: {
                Label("Menüs zeigen", systemImage: "square.3.layers.3d")
            }
            .pickerStyle(.menu)
            .cacheboxListRow(index: 0)
            CacheboxListText("Je höher der Funktionsumfang, desto mehr steht in den Menüs. "
                             + state.featureLevel.summary)
            CacheboxDivider().cacheboxListDivider()
            CacheboxListText("Karte", isHeader: true)
            Picker(selection: $map.scale) {
                ForEach(MapScale.allCases) { scale in
                    Text(scale.title).tag(scale)
                }
            } label: {
                Label("Kartendarstellung", systemImage: "textformat.size")
            }
            .pickerStyle(.menu)
            .cacheboxListRow(index: 1)
            CacheboxListText("Vergrößert alles, was die Karte zeichnet – Wege, Flächen, Symbole und Schrift. "
                             + "Die Karte behält dabei ihre Zoomstufe und damit ihren Detailgrad, zeigt aber einen "
                             + "kleineren Ausschnitt. Mehr Speicher braucht sie dafür nicht, das Zeichnen einer "
                             + "Kachel dauert aber länger.")
            CacheboxDivider().cacheboxListDivider()
            CacheboxListText("Abgleich über iCloud", isHeader: true)
            cloudSection(cloud)
            CacheboxDivider().cacheboxListDivider()
            CacheboxListText("geocaching.com", isHeader: true)
            Toggle(isOn: $web.isEnabled) {
                Label("Pocket Queries, Logs und Bilder", systemImage: "arrow.down.circle")
            }
            .cacheboxListRow(index: 2)
            CacheboxListText("Pocket Queries, Logs und Bilder kommen von denselben Seiten, "
                             + "die die Webseite selbst benutzt. Das ist keine dokumentierte Schnittstelle und "
                             + "von den Nutzungsbedingungen nicht gedeckt – im schlimmsten Fall sperrt "
                             + "Groundspeak das Konto. Nichts davon läuft von allein: geladen wird nur, wenn "
                             + "du im Menü eines Caches „Cache aktualisieren“ wählst oder unter "
                             + "Mehr › Pocket Queries eine Query antippst.")
            if web.isEnabled {
                webAccountRow(web)
                if let error = web.lastError {
                    CacheboxListText(error)
                }
                Toggle(isOn: $web.downloadsImages) {
                    Label("Bilder gleich mitladen", systemImage: "photo.on.rectangle")
                }
                .cacheboxListRow(index: 4)
                CacheboxListText("An: „Cache aktualisieren“ lädt auch die Bilder gleich auf das Gerät – die "
                                 + "Spoiler und die Bilder aus der Beschreibung. Aus: ein Bild kommt erst, wenn "
                                 + "du es öffnest. Für eine ganze Liste auf einmal: „Liste aktualisieren“.")
            }
            CacheboxDivider().cacheboxListDivider()
            CacheboxListText("Tracks", isHeader: true)
            Picker(selection: $tracks.distance) {
                ForEach(TrackRecorderLogic.distances, id: \.self) { metres in
                    Text("\(metres) m").tag(metres)
                }
            } label: {
                Label("Punktabstand", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
            }
            .pickerStyle(.menu)
            .cacheboxListRow(index: 2)
            CacheboxListText("Ein Punkt kommt in den Track, wenn du dich mindestens so weit vom letzten bewegt hast "
                             + "(Cachebox: 1, 3, 5, 10 oder 20 m). Positionen, die ungenauer als 50 m sind, "
                             + "werden übergangen. Gilt ab der nächsten Aufzeichnung.")
            Toggle(isOn: $tracks.startsWithApp) {
                Label("Mit der App starten", systemImage: "record.circle")
            }
            .cacheboxListRow(index: 3)
            CacheboxListText("Beginnt beim Start von iCacheBox gleich eine Aufzeichnung. Sie läuft im Hintergrund "
                             + "weiter, solange die App nicht beendet wird; iOS zeigt dabei die blaue "
                             + "Standortanzeige. Das kostet Akku.")
            CacheboxDivider().cacheboxListDivider()
            CacheboxListText("Annäherung", isHeader: true)
            Picker(selection: $options.distance) {
                ForEach(ApproachOptions.distances, id: \.self) { metres in
                    Text(metres == 0 ? "Aus" : "\(metres) m").tag(metres)
                }
            } label: {
                Label("Benachrichtigung bei", systemImage: "bell.badge")
            }
            .pickerStyle(.menu)
            .cacheboxListRow(index: 2)
            CacheboxListText("Nähert man sich dem Ziel – dem gewählten Cache oder seinem gewählten Wegpunkt – auf "
                             + "diese Entfernung, meldet sich iCacheBox einmal mit Ton und Vibration. Entfernt man "
                             + "sich wieder, kommt beim nächsten Mal eine neue Benachrichtigung.")
            if options.isOn {
                Toggle(isOn: $options.worksInBackground) {
                    Label("Auch bei gesperrtem Bildschirm", systemImage: "lock.iphone")
                }
                .cacheboxListRow(index: 3)
                CacheboxListText("Dafür verfolgt iCacheBox die Position weiter, solange die App läuft; iOS zeigt "
                                 + "dann oben die blaue Standortanzeige. Das kostet Akku.")
                Toggle(isOn: $options.switchesToCompass) {
                    Label("Auf Kompass umschalten", systemImage: "location.north.circle")
                }
                .cacheboxListRow(index: 4)
                if state.approach.isDenied {
                    CacheboxDivider().cacheboxListDivider()
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Label("Benachrichtigungen sind nicht erlaubt", systemImage: "exclamationmark.triangle")
                    }
                    .cacheboxListRow(index: 5)
                    CacheboxListText("Ohne Erlaubnis vibriert nur das Gerät, solange die App im Vordergrund ist. "
                                     + "In den Systemeinstellungen lässt sie sich erteilen.")
                }
            }
        }
        .cacheboxPage()
        .navigationTitle("Einstellungen")
        .sheet(isPresented: $web.showsSignIn) {
            GeocachingWebSignInView(url: state.web.session.signInURL) { cookie in
                Task { await state.web.finishSignIn(cookie: cookie) }
            }
        }
        .onChange(of: options.distance) { settingsChanged() }
        .onChange(of: options.worksInBackground) { settingsChanged() }
        .task(id: scenePhase) {
            // the permission may have been given in the system settings meanwhile
            if scenePhase == .active { await state.approach.refreshAuthorization() }
        }
    }

    /// Sign in or out at geocaching.com. The sign-in itself happens on its own page in a web view.
    @ViewBuilder
    private func webAccountRow(_ web: GeocachingWebAccount) -> some View {
        if web.isWorking {
            HStack {
                ProgressView().controlSize(.small)
                Text("Anmeldung wird geprüft …")
            }
            .cacheboxListRow(index: 3)
        } else if let name = web.username {
            Button(role: .destructive) {
                web.signOut()
            } label: {
                Label("Abmelden (\(name))", systemImage: "person.crop.circle.badge.minus")
            }
            .cacheboxListRow(index: 3)
        } else {
            Button {
                web.showsSignIn = true
            } label: {
                Label("Bei geocaching.com anmelden", systemImage: "person.crop.circle.badge.plus")
            }
            .cacheboxListRow(index: 3)
        }
    }

    /// Switch, state and a button to sync right now. Deliberately plain: there is nothing to decide
    /// here beyond whether this device takes part - what gets synced is fixed, and the merge needs no
    /// help from the user.
    @ViewBuilder
    private func cloudSection(_ cloud: CloudSync) -> some View {
        Toggle(isOn: Binding(get: { cloud.isEnabled }, set: { cloud.isEnabled = $0 })) {
            Label("Eigene Daten abgleichen", systemImage: "icloud")
        }
        .cacheboxListRow(index: 0)
        CacheboxListText("Notizen, Funde, Favoriten, korrigierte Koordinaten und eigene Wegpunkte liegen "
                         + "dann in deiner privaten iCloud und sind auf jedem deiner Geräte gleich. "
                         + "Caches, Logs und Bilder gehen nicht mit – die holt jedes Gerät selbst von "
                         + "geocaching.com. Ändern zwei Geräte denselben Cache, bleibt von beiden stehen, "
                         + "was sie geändert haben.")
        if cloud.isEnabled {
            HStack {
                Label("Stand", systemImage: statusIcon(cloud.status))
                Spacer()
                Text(cloud.status.text).foregroundStyle(.secondary)
            }
            .cacheboxListRow(index: 1, flashes: statusFlashes)
            .onChange(of: cloud.pulse) { _, _ in
                statusFlashes = true
                Task {
                    try? await Task.sleep(for: .milliseconds(160))
                    statusFlashes = false
                }
            }
            if cloud.pendingCount > 0 {
                CacheboxListText("\(cloud.pendingCount) Änderung\(cloud.pendingCount == 1 ? "" : "en") "
                                 + "noch nicht übertragen.")
            } else if let last = cloud.lastSync {
                CacheboxListText("Zuletzt abgeglichen: \(last.formatted(date: .omitted, time: .shortened)).")
            }
            Button {
                cloud.syncNow()
            } label: {
                Label("Jetzt abgleichen", systemImage: "arrow.triangle.2.circlepath")
            }
            .cacheboxListRow(index: 2)
            Button {
                cloud.reset()
            } label: {
                Label("Von vorn abgleichen", systemImage: "arrow.counterclockwise.icloud")
            }
            .cacheboxListRow(index: 3)
            CacheboxListText("„Von vorn abgleichen\u{201C} vergisst nur, was dieses Gerät über den Server "
                             + "weiß, und holt alles neu. Deine Notizen, Funde und Wegpunkte bleiben, "
                             + "hier wie in iCloud.")
        }
    }

    private func statusIcon(_ status: CloudSync.Status) -> String {
        switch status {
        case .off: "icloud.slash"
        case .noAccount: "person.crop.circle.badge.exclamationmark"
        case .starting, .syncing: "arrow.triangle.2.circlepath"
        case .idle: "checkmark.icloud"
        case .failed: "exclamationmark.icloud"
        }
    }

    private func settingsChanged() {
        state.approach.reset()
        state.updateApproachWatching()
        if state.approach.options.isOn {
            Task { await state.approach.requestAuthorization() }
        }
    }
}

#Preview {
    NavigationStack { SettingsView() }
        .environment(AppState())
}
