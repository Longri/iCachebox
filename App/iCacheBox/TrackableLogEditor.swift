import CacheboxCore
import SwiftUI

/// Writing a log on one trackable (Cachebox `TB_Log`).
///
/// Cachebox has two radio buttons, "Direkt loggen" and "Nur Entwurf", and one action button; here the two
/// are the two buttons at the bottom, as in the cache log editor: **Speichern** keeps it here,
/// **Hochladen** saves it and sends it right away.
struct TrackableLogEditor: View {
    let trackable: Trackable
    var type: TrackableLogType
    /// A draft that is being changed instead of a new log.
    var existing: TrackableLogDraft?

    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var date = Date()
    @State private var trackingCode = ""
    @State private var cacheCode = ""
    @State private var cacheName = ""
    @State private var isWorking = false
    @State private var error: String?

    private var model: TrackableModel { state.trackables }

    var body: some View {
        NavigationStack {
            List {
                head
                if type.needsCache { cacheRow }
                if type.needsTrackingCode { trackingRow }
                dateRow
                textRow
                if let error { errorRow(error) }
                buttons
            }
            .cacheboxPage()
            .navigationTitle(type.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Abbrechen") { dismiss() }
                }
            }
            .toolbarBackground(Color.cacheboxFrame, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .environment(\.colorScheme, .light)
        }
        .onAppear(perform: fill)
    }

    private func fill() {
        if let existing {
            text = existing.text
            date = existing.date
            trackingCode = existing.trackingCode
            cacheCode = existing.cacheCode
            cacheName = existing.cacheName
            return
        }
        trackingCode = trackable.trackingCode
        // the cache the user is standing at, the way Cachebox takes the selected cache
        if let cache = state.selectedCache {
            cacheCode = cache.code
            cacheName = cache.name
        } else if type == .retrieved, !trackable.cacheCode.isEmpty {
            cacheCode = trackable.cacheCode
            cacheName = trackable.spottedName
        }
    }

    // MARK: - Rows

    private var head: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(type.iconName)
                .resizable()
                .interpolation(.high)
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(trackable.name.isEmpty ? trackable.code : trackable.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.black)
                Text(type.explanation)
                    .font(.caption)
                    .foregroundStyle(Color.black.opacity(0.6))
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .cacheboxListRow(index: 0)
    }

    private var cacheRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "mappin.and.ellipse")
                .foregroundStyle(cacheCode.isEmpty ? Color.black.opacity(0.4) : .cachebox)
            VStack(alignment: .leading, spacing: 2) {
                Text("Cache")
                    .font(.caption)
                    .foregroundStyle(Color.black.opacity(0.55))
                Text(cacheCode.isEmpty
                     ? (type == .retrieved ? "geocaching.com nimmt den Cache von der Seite"
                        : "Kein Cache gewählt")
                     : "\(cacheName) (\(cacheCode))")
                    .font(.subheadline)
                    .foregroundStyle(Color.black)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .cacheboxListRow(index: 1)
    }

    private var trackingRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Nummer unter dem Anhänger")
                .font(.caption)
                .foregroundStyle(Color.black.opacity(0.55))
            TextField("z. B. AB12CD", text: $trackingCode)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .font(.body.monospaced())
                .foregroundStyle(Color.black)
        }
        .padding(.vertical, 4)
        .cacheboxListRow(index: 2)
    }

    private var dateRow: some View {
        DatePicker("Datum", selection: $date, in: ...Date(), displayedComponents: .date)
            .font(.subheadline)
            .foregroundStyle(Color.black)
            .tint(.cachebox)
            .padding(.vertical, 2)
            .cacheboxListRow(index: 3)
    }

    private var textRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Logtext")
                .font(.caption)
                .foregroundStyle(Color.black.opacity(0.55))
            TextEditor(text: $text)
                .frame(minHeight: 140)
                .scrollContentBackground(.hidden)
                .font(.subheadline)
                .foregroundStyle(Color.black)
        }
        .padding(.vertical, 4)
        .cacheboxListRow(index: 4)
    }

    private func errorRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Color(red: 0.6, green: 0, blue: 0))
            Text(text)
                .font(.footnote)
                .foregroundStyle(Color.black)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .cacheboxListRow(index: 5)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            button("Speichern") { save(andUpload: false) }
                .disabled(isWorking)
            button(isWorking ? "Läuft …" : "Hochladen") { save(andUpload: true) }
                .disabled(isWorking || !state.canUploadDrafts)
        }
        .padding(.vertical, 6)
        .cacheboxPlainRow()
    }

    /// A dialog button like the cache log editor's (Cachebox `ButtonDialog`).
    private func button(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color(white: 0.08))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(CacheboxButtonStyle())
    }

    // MARK: - Saving

    private func draft() -> TrackableLogDraft {
        var draft = existing ?? TrackableLogDraft(trackableCode: trackable.code,
                                                  trackableName: trackable.name,
                                                  iconURL: trackable.iconURL, type: type)
        draft.type = type
        draft.text = text
        draft.date = date
        draft.trackingCode = trackingCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        draft.cacheCode = cacheCode
        draft.cacheName = cacheName
        draft.trackableName = trackable.name
        draft.iconURL = trackable.iconURL
        return draft
    }

    private func save(andUpload upload: Bool) {
        let draft = draft()
        if let missing = draft.missing {
            error = missing
            return
        }
        error = nil
        isWorking = true
        Task {
            // a number the user typed in here is worth keeping for the next log as well
            if !draft.trackingCode.isEmpty, draft.trackingCode != trackable.trackingCode {
                await model.setTrackingCode(draft.trackingCode, of: trackable.code)
            }
            if upload {
                let done = await model.upload(draft, account: state.web)
                isWorking = false
                if done { dismiss() } else { error = model.errorMessage }
            } else {
                await model.save(draft)
                isWorking = false
                dismiss()
            }
        }
    }
}

/// Looking a trackable up by its code (Cachebox `searchTB`, menu "TB suchen").
struct TrackableSearchView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var isWorking = false
    @State private var found: Trackable?

    var body: some View {
        NavigationStack {
            List {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Trackable suchen")
                        .font(.headline)
                        .foregroundStyle(Color.black)
                    Text("Gib den Code vom Anhänger ein: den öffentlichen `TB…` oder die geheime "
                         + "Nummer darunter. Mit der geheimen Nummer darfst du es auch aufnehmen, "
                         + "übernehmen und entdecken.")
                        .font(.footnote)
                        .foregroundStyle(Color.black.opacity(0.7))
                    TextField("TB1ABCD", text: $code)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                        .foregroundStyle(Color.black)
                        .onSubmit(search)
                }
                .padding(.vertical, 6)
                .cacheboxListRow(index: 0)

                Button(action: search) {
                    Text(isWorking ? "Wird gesucht …" : "Suchen")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color(white: 0.08))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(CacheboxButtonStyle())
                .disabled(isWorking || code.trimmingCharacters(in: .whitespaces).isEmpty)
                .padding(.vertical, 6)
                .cacheboxPlainRow()

                if let error = state.trackables.errorMessage {
                    CacheboxListText(error)
                }
            }
            .cacheboxPage()
            .navigationTitle("TB suchen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Schließen") { dismiss() }
                }
            }
            .toolbarBackground(Color.cacheboxFrame, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .environment(\.colorScheme, .light)
        }
        .sheet(item: $found) { trackable in
            TrackableDetailView(code: trackable.code)
        }
    }

    private func search() {
        guard !isWorking else { return }
        isWorking = true
        Task {
            found = await state.trackables.lookUp(code, account: state.web)
            isWorking = false
        }
    }
}

/// The same log on every trackable of the inventory at once (Cachebox `logTBs`: "Alle: Notiz",
/// "Alle: Besucht", "Alle: Abgelegt").
struct TrackableBulkLogView: View {
    let type: TrackableLogType
    let trackables: [Trackable]

    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var chosen: Set<String> = []

    private var selected: [Trackable] { trackables.filter { chosen.contains($0.code) } }

    var body: some View {
        NavigationStack {
            List {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Image(type.iconName)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 28, height: 28)
                        Text("Alle: \(type.label)")
                            .font(.headline)
                            .foregroundStyle(Color.black)
                    }
                    if type.needsCache {
                        Text(state.selectedCache.map { "Am Cache \($0.name)" }
                             ?? "Kein Cache gewählt – wähle erst einen Cache.")
                            .font(.footnote)
                            .foregroundStyle(Color.black.opacity(0.7))
                    }
                }
                .padding(.vertical, 4)
                .cacheboxListRow(index: 0)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Logtext")
                        .font(.caption)
                        .foregroundStyle(Color.black.opacity(0.55))
                    TextEditor(text: $text)
                        .frame(minHeight: 100)
                        .scrollContentBackground(.hidden)
                        .font(.subheadline)
                        .foregroundStyle(Color.black)
                }
                .padding(.vertical, 4)
                .cacheboxListRow(index: 1)

                CacheboxListText("Welche Trackables?")
                ForEach(Array(trackables.enumerated()), id: \.element.id) { index, trackable in
                    Button {
                        if chosen.contains(trackable.code) { chosen.remove(trackable.code) }
                        else { chosen.insert(trackable.code) }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: chosen.contains(trackable.code)
                                  ? "checkmark.square.fill" : "square")
                                .foregroundStyle(chosen.contains(trackable.code) ? Color.cachebox
                                                 : Color.black.opacity(0.4))
                            TrackableIcon(trackable: trackable, size: 24)
                            Text(trackable.name.isEmpty ? trackable.code : trackable.name)
                                .font(.subheadline)
                                .foregroundStyle(Color.black)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .cacheboxListRow(index: index)
                }

                Button {
                    let cache = state.selectedCache
                    Task {
                        await state.trackables.logAll(selected, type: type, text: text,
                                                      cacheCode: cache?.code ?? "",
                                                      cacheName: cache?.name ?? "",
                                                      account: state.web)
                        dismiss()
                    }
                } label: {
                    Text("\(selected.count) loggen")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color(white: 0.08))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(CacheboxButtonStyle())
                .disabled(selected.isEmpty || text.trimmingCharacters(in: .whitespaces).isEmpty
                          || (type.needsCache && state.selectedCache == nil))
                .padding(.vertical, 6)
                .cacheboxPlainRow()
            }
            .cacheboxPage()
            .navigationTitle("Alle: \(type.label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Abbrechen") { dismiss() }
                }
            }
            .toolbarBackground(Color.cacheboxFrame, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .environment(\.colorScheme, .light)
        }
        .onAppear { chosen = Set(trackables.map(\.code)) }
    }
}
