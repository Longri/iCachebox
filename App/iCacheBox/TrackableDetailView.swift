import CacheboxCore
import SwiftUI

/// Everything about one trackable (Cachebox `TB_Details`): icon, name, code, where it is, its goal and
/// description, the number under the tag, its logs - and the menu that writes a log on it.
///
/// Deviations from Cachebox: the logs of the trackable are shown here as well (Cachebox has no list for
/// them), the number under the tag can be typed in here, and the drafts written on this trackable stand
/// above its logs so the user sees what is still waiting.
struct TrackableDetailView: View {
    let code: String
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    @State private var trackable: Trackable?
    @State private var logs: [TrackableLog] = []
    @State private var drafts: [TrackableLogDraft] = []
    @State private var typingCode = false
    @State private var typedCode = ""
    @State private var logType: TrackableLogType?

    private var model: TrackableModel { state.trackables }

    var body: some View {
        NavigationStack {
            List {
                if let trackable {
                    head(trackable)
                    if !trackable.goal.isEmpty { block("Ziel", trackable.goal, index: 1) }
                    if !trackable.details.isEmpty { block("Beschreibung", trackable.details, index: 2) }
                    trackingRow(trackable)
                    if !drafts.isEmpty { draftSection }
                    logSection
                } else {
                    CacheboxListText("\(code) ist noch nicht geladen.")
                }
            }
            .cacheboxPage()
            .navigationTitle(trackable?.name ?? code)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Schließen") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    CacheboxMenuButton {
                        ViewContextMenu(title: trackable?.name ?? code, entries: menuEntries)
                    } label: {
                        Label("Aktionen", systemImage: "ellipsis.circle")
                    }
                }
            }
            .toolbarBackground(Color.cacheboxFrame, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .environment(\.colorScheme, .light)
        }
        .task(id: model.revision) { await reload() }
        .alert("Nummer unter dem Anhänger", isPresented: $typingCode) {
            TextField("z. B. AB12CD", text: $typedCode)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            Button("Übernehmen") {
                Task {
                    await model.setTrackingCode(typedCode, of: code)
                    await reload()
                }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Die geheime Nummer steht auf dem Anhänger. geocaching.com verlangt sie für "
                 + "„Aufgenommen“, „Übernommen“ und „Entdeckt“. Sie bleibt auf dem Gerät.")
        }
        .sheet(item: $logType) { type in
            if let trackable {
                TrackableLogEditor(trackable: trackable, type: type)
            }
        }
    }

    private func reload() async {
        let loaded = await model.details(of: code)
        trackable = loaded.trackable
        logs = loaded.logs
        drafts = loaded.drafts
        typedCode = loaded.trackable?.trackingCode ?? ""
    }

    // MARK: - The head

    private func head(_ trackable: Trackable) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                TrackableIcon(trackable: trackable, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(trackable.name.isEmpty ? trackable.code : trackable.name)
                        .font(.headline)
                        .foregroundStyle(Color.black)
                    Text(trackable.code)
                        .font(.caption.monospaced())
                        .foregroundStyle(Color.black.opacity(0.6))
                    if !trackable.type.isEmpty {
                        Text(trackable.type)
                            .font(.caption)
                            .foregroundStyle(Color.black.opacity(0.6))
                    }
                }
                Spacer(minLength: 0)
            }
            detail("Wo", trackable.whereabouts)
            if !trackable.owner.isEmpty { detail("Besitzer", trackable.owner) }
            if !trackable.origin.isEmpty { detail("Start", trackable.origin) }
            if let released = trackable.released {
                detail("Unterwegs seit", released.formatted(date: .abbreviated, time: .omitted))
            }
            if let distance = trackable.distanceText { detail("Gereist", distance) }
            if trackable.isMissing { detail("Status", "Als fehlend gemeldet") }
            if trackable.isLocked { detail("Status", "Gesperrt – es nimmt keine Logs an") }
        }
        .padding(.vertical, 4)
        .cacheboxListRow(index: 0)
    }

    private func detail(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Color.black.opacity(0.55))
                .frame(width: 96, alignment: .leading)
            Text(value)
                .font(.caption)
                .foregroundStyle(Color.black)
            Spacer(minLength: 0)
        }
    }

    private func block(_ title: String, _ text: String, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.black.opacity(0.55))
            RichTextView(text: text)
        }
        .padding(.vertical, 4)
        .cacheboxListRow(index: index)
    }

    private func trackingRow(_ trackable: Trackable) -> some View {
        Button {
            typedCode = trackable.trackingCode
            typingCode = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: trackable.hasTrackingCode ? "key.fill" : "key")
                    .foregroundStyle(trackable.hasTrackingCode ? Color.cachebox
                                     : Color.black.opacity(0.45))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nummer unter dem Anhänger")
                        .font(.subheadline)
                        .foregroundStyle(Color.black)
                    Text(trackable.hasTrackingCode ? trackable.maskedTrackingCode
                         : "Noch nicht eingetragen")
                        .font(.caption.monospaced())
                        .foregroundStyle(Color.black.opacity(0.6))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Color.black.opacity(0.35))
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .cacheboxListRow(index: 3)
    }

    // MARK: - Drafts and logs

    private var draftSection: some View {
        Group {
            CacheboxListText("Deine Entwürfe")
            ForEach(Array(drafts.enumerated()), id: \.element.id) { index, draft in
                HStack(alignment: .top, spacing: 10) {
                    Image(draft.type.iconName)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(draft.typeTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.black)
                            Spacer(minLength: 0)
                            Image(systemName: draft.isUploaded ? "cloud" : "clock")
                                .font(.caption2)
                                .foregroundStyle(Color.black.opacity(0.5))
                        }
                        Text(draft.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption)
                            .foregroundStyle(Color.black.opacity(0.6))
                        if !draft.text.isEmpty {
                            Text(draft.text)
                                .font(.caption)
                                .foregroundStyle(Color.black.opacity(0.8))
                                .lineLimit(3)
                        }
                    }
                }
                .padding(.vertical, 4)
                .cacheboxListRow(index: index)
            }
        }
    }

    private var logSection: some View {
        Group {
            CacheboxListText(logs.isEmpty ? "Noch keine Logs geladen" : "Logs")
            ForEach(Array(logs.enumerated()), id: \.element.id) { index, log in
                HStack(alignment: .top, spacing: 10) {
                    Image(log.type.iconName)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(log.author.isEmpty ? log.type.label : log.author)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.black)
                            Spacer(minLength: 0)
                            Text(log.date.formatted(date: .abbreviated, time: .omitted))
                                .font(.caption)
                                .foregroundStyle(Color.black.opacity(0.6))
                        }
                        if !log.cacheName.isEmpty {
                            Text("\(log.type.label) · \(log.cacheName)")
                                .font(.caption)
                                .foregroundStyle(Color.black.opacity(0.6))
                        } else {
                            Text(log.type.label)
                                .font(.caption)
                                .foregroundStyle(Color.black.opacity(0.6))
                        }
                        if !log.text.isEmpty { RichTextView(text: log.text) }
                    }
                }
                .padding(.vertical, 4)
                .cacheboxListRow(index: index)
            }
        }
    }

    // MARK: - The menu

    private var menuEntries: [MenuEntry] {
        guard let trackable else { return [] }
        let user = state.web.username ?? ""
        var entries: [MenuEntry] = trackableLogTypes(for: trackable, user: user).map { type in
            MenuEntry(type.label, image: type.iconName, id: "tb-log-\(type.rawValue)") {
                logType = type
            }
        }
        if entries.isEmpty {
            entries.append(MenuEntry("Gesperrt – kein Log möglich", systemImage: "lock",
                                     id: "tb-locked", isDisabled: true) {})
        }
        entries.append(.divider("tb"))
        entries.append(MenuEntry("Aktualisieren", systemImage: "arrow.clockwise", id: "tb-refresh") {
            Task {
                await model.lookUp(trackable.code, account: state.web)
                await reload()
            }
        })
        entries.append(MenuEntry("Im Browser öffnen", systemImage: "safari", id: "tb-browser",
                                 level: .advanced) {
            if let url = URL(string: "https://coord.info/\(trackable.code)") {
                UIApplication.shared.open(url)
            }
        })
        return entries
    }
}
