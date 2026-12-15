import CacheboxCore
import SwiftUI

/// The written logs (Cachebox `DraftsView`, main button 4): one box per log with type icon, cache, date and
/// text; a tap opens its menu (Cachebox opens the same menu on tap and on long press).
///
/// Deviations from Cachebox: a log that is still waiting carries a small clock, an uploaded one the date it
/// went - Cachebox greys the whole row out instead; and the list has no "load more" (Cachebox loads its
/// drafts in pages of 50).
struct LogDraftsView: View {
    @Environment(AppState.self) private var state
    @State private var chosen: LogDraft?
    @State private var draftToDelete: LogDraft?
    @State private var postedToDelete: LogDraft?
    @State private var chosenTrackable: TrackableLogDraft?
    @State private var trackableDrafts: [TrackableLogDraft] = []

    private var model: LogDraftModel { state.drafts }

    var body: some View {
        NavigationStack {
            List {
                if let upload = model.upload {
                    uploadRow(upload)
                }
                if let message = model.message {
                    banner(message, isError: false)
                }
                if let error = model.errorMessage {
                    banner(error, isError: true)
                }
                if model.drafts.isEmpty, !model.isLoading {
                    empty
                }
                ForEach(Array(model.drafts.enumerated()), id: \.element.id) { index, draft in
                    Button {
                        chosen = draft
                    } label: {
                        LogDraftRow(draft: draft, imageCount: model.imageCounts[draft.uuid] ?? 0)
                    }
                    .buttonStyle(.plain)
                    .cacheboxListRow(index: index)
                }
                // the logs written on trackables; Cachebox keeps them in the same list
                if !trackableDrafts.isEmpty {
                    CacheboxListText("Trackables")
                    ForEach(Array(trackableDrafts.enumerated()), id: \.element.id) { index, draft in
                        Button { chosenTrackable = draft } label: {
                            TrackableDraftRow(draft: draft)
                        }
                        .buttonStyle(.plain)
                        .cacheboxListRow(index: index)
                    }
                }
            }
            .cacheboxPage()
            .navigationTitle("Entwürfe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    CacheboxMenuButton {
                        ViewContextMenu(title: "Entwürfe", entries: state.draftEntries)
                    } label: {
                        Label("Aktionen", systemImage: "ellipsis.circle")
                    }
                }
            }
            .toolbarBackground(Color.cacheboxFrame, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .environment(\.colorScheme, .light)
        }
        .task { await model.load() }
        .task(id: state.trackables.revision) {
            trackableDrafts = await LogDraftModel.read { try $0.trackableDrafts() } ?? []
        }
        // what can be done with one trackable log (the same choices as for a cache log)
        .confirmationDialog(chosenTrackable.map { "\($0.typeTitle) · \($0.trackableName)" } ?? "",
                            isPresented: Binding(get: { chosenTrackable != nil },
                                                 set: { if !$0 { chosenTrackable = nil } }),
                            titleVisibility: .visible, presenting: chosenTrackable) { draft in
            if !draft.isUploaded {
                Button("Hochladen") {
                    Task {
                        await state.trackables.upload(draft, account: state.web)
                        trackableDrafts = await LogDraftModel.read { try $0.trackableDrafts() } ?? []
                    }
                }
            }
            if draft.isUploaded, !draft.logReference.isEmpty {
                Button("Log im Browser öffnen") {
                    if let url = draft.logURL { UIApplication.shared.open(url) }
                }
                Button("Log auf geocaching.com löschen", role: .destructive) {
                    Task {
                        await state.trackables.deletePosted(draft, account: state.web)
                        trackableDrafts = await LogDraftModel.read { try $0.trackableDrafts() } ?? []
                    }
                }
            }
            Button(draft.isUploaded ? "Als wartend markieren" : "Als hochgeladen markieren") {
                Task {
                    await state.trackables.setUploaded(!draft.isUploaded, draft: draft)
                    trackableDrafts = await LogDraftModel.read { try $0.trackableDrafts() } ?? []
                }
            }
            Button("Entwurf löschen", role: .destructive) {
                Task {
                    await state.trackables.delete(draft)
                    trackableDrafts = await LogDraftModel.read { try $0.trackableDrafts() } ?? []
                }
            }
            Button("Abbrechen", role: .cancel) {}
        }
        // the menu of one draft (Cachebox `onItemClicked`)
        .sheet(item: $chosen) { draft in
            LogDraftMenu(draft: draft) { action in
                chosen = nil
                perform(action, on: draft)
            }
            .presentationDetents([.height(detentHeight(for: draft))])
            .presentationBackground(Color.cacheboxActivity)
        }
        .alert("Entwurf löschen", isPresented: Binding(get: { draftToDelete != nil },
                                                       set: { if !$0 { draftToDelete = nil } }),
               presenting: draftToDelete) { draft in
            Button("Löschen", role: .destructive) {
                Task { await state.deleteDraft(draft) }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: { draft in
            Text(draft.type.countsAsFound
                 ? "\(draft.typeTitle) für \(draft.cacheName) löschen? Der Cache gilt dann nicht mehr als gefunden."
                 : "\(draft.typeTitle) für \(draft.cacheName) löschen?")
        }
        // taking the log off geocaching.com is the one step here that reaches outside the device
        .alert("Log auf geocaching.com löschen", isPresented: Binding(get: { postedToDelete != nil },
                                                                      set: { if !$0 { postedToDelete = nil } }),
               presenting: postedToDelete) { draft in
            Button("Löschen", role: .destructive) {
                Task { await state.deletePostedLog(draft) }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: { draft in
            Text("\(draft.logReference) wird auf geocaching.com gelöscht, mit seinen Bildern. "
                 + "Der Entwurf bleibt hier und wartet dann wieder.")
        }
    }

    private func detentHeight(for draft: LogDraft) -> CGFloat {
        LogDraftMenu.height(for: draft)
    }

    private func perform(_ action: LogDraftMenu.Action, on draft: LogDraft) {
        switch action {
        case .edit:
            state.editDraft(draft)
        case .upload:
            Task { await state.uploadDraft(draft) }
        case .toggleUploaded:
            Task { await model.setUploaded(!draft.isUploaded, draft: draft) }
        case .selectCache:
            state.selectCache(of: draft)
        case .openLog:
            if let url = draft.logURL { UIApplication.shared.open(url) }
        case .deletePosted:
            postedToDelete = draft
        case .delete:
            draftToDelete = draft
        }
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "square.and.pencil")
                .font(.largeTitle)
                .foregroundStyle(Color.black.opacity(0.35))
            Text("Keine Entwürfe")
                .font(.headline)
                .foregroundStyle(Color.black.opacity(0.7))
            Text("Wähle einen Cache und schreibe über das Menü dieses Knopfes ein Log. "
                 + "Es bleibt hier, bis du es hochlädst.")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.black.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 24)
        .cacheboxPlainRow()
    }

    private func uploadRow(_ upload: LogDraftModel.UploadProgress) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                ProgressView()
                Text(upload.total > 1 ? upload.text : "Wird hochgeladen …")
                    .font(.subheadline)
                    .foregroundStyle(Color.black)
                Spacer()
                if upload.total > 1 {
                    Button("Abbruch") { model.cancel() }
                        .font(.footnote)
                }
            }
            if upload.total > 1 {
                ProgressView(value: Double(upload.done), total: Double(upload.total))
                    .tint(.cachebox)
            }
        }
        .padding(.vertical, 4)
        .cacheboxListRow(index: 1)
    }

    private func banner(_ text: String, isError: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? Color(red: 0.6, green: 0, blue: 0) : .cachebox)
            Text(text)
                .font(.footnote)
                .foregroundStyle(Color.black)
            Spacer(minLength: 0)
            Button {
                if isError { model.errorMessage = nil } else { model.message = nil }
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote)
                    .foregroundStyle(Color.black.opacity(0.5))
            }
        }
        .padding(.vertical, 4)
        .cacheboxListRow(index: 0)
    }
}

/// One line of the list (Cachebox `DraftViewItem`: icon and type on top, cache below, then the text).
private struct LogDraftRow: View {
    let draft: LogDraft
    /// How many pictures hang on it; counted once for the whole list, not row by row.
    var imageCount: Int = 0

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(draft.type.iconName)
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(draft.typeTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.black)
                    Spacer(minLength: 0)
                    if imageCount > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "photo")
                            Text("\(imageCount)")
                        }
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Color.black.opacity(0.6))
                    }
                    if draft.usedFavoritePoint {
                        Image("FavPoi").resizable().interpolation(.high)
                            .frame(width: 14, height: 14)
                            .accessibilityLabel("Favoritenpunkt")
                    }
                    Image(systemName: draft.isUploaded ? "checkmark.icloud" : "clock")
                        .font(.caption)
                        .foregroundStyle(Color.black.opacity(draft.isUploaded ? 0.45 : 0.75))
                }
                HStack(spacing: 6) {
                    CacheboxIcon(name: draft.cacheType.iconName(solved: false), size: 16)
                    Text(draft.cacheName.isEmpty ? draft.cacheCode : draft.cacheName)
                        .font(.footnote)
                        .foregroundStyle(Color.black.opacity(0.8))
                        .lineLimit(1)
                    Text(draft.date.formatted(date: .numeric, time: .omitted))
                        .font(.caption)
                        .foregroundStyle(Color.black.opacity(0.55))
                }
                if !draft.text.isEmpty {
                    Text(draft.text)
                        .font(.footnote)
                        .foregroundStyle(Color.black.opacity(0.9))
                        .lineLimit(4)
                        .padding(.top, 2)
                }
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

/// The menu of one draft (Cachebox `DraftsView.onItemClicked`), as a small Cachebox dialog.
private struct LogDraftMenu: View {
    enum Action {
        case edit, upload, toggleUploaded, selectCache, openLog, deletePosted, delete
    }

    let draft: LogDraft
    let run: (Action) -> Void

    @Environment(AppState.self) private var state

    static func height(for draft: LogDraft) -> CGFloat {
        // title plus one row of 48 pt per entry
        56 + CGFloat(entryCount(for: draft)) * 52 + 16
    }

    private static func entryCount(for draft: LogDraft) -> Int {
        var count = 4      // edit, mark, select cache, delete
        if draft.isPending { count += 1 }
        if draft.logURL != nil { count += 2 }   // open in the browser, delete it there
        return count
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(draft.cacheName.isEmpty ? draft.cacheCode : draft.cacheName)
                .font(.headline)
                .foregroundStyle(Color.black)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Color.cacheboxFrame)
            ScrollView {
                VStack(spacing: 4) {
                    entry("Bearbeiten", "square.and.pencil") { run(.edit) }
                    if draft.isPending {
                        entry("Hochladen", "square.and.arrow.up", isEnabled: state.canUploadDrafts
                              && draft.isGeocachingCom) { run(.upload) }
                    }
                    entry(draft.isUploaded ? "Als nicht hochgeladen markieren" : "Als hochgeladen markieren",
                          draft.isUploaded ? "clock.arrow.circlepath" : "checkmark.circle") {
                        run(.toggleUploaded)
                    }
                    if draft.logURL != nil {
                        entry("Log im Browser öffnen", "safari") { run(.openLog) }
                        entry("Log auf geocaching.com löschen", "trash.slash", isEnabled: state.canUploadDrafts,
                              isDestructive: true) { run(.deletePosted) }
                    }
                    entry("Cache wählen", "scope") { run(.selectCache) }
                    entry("Löschen", "trash", isDestructive: true) { run(.delete) }
                }
                .padding(8)
            }
        }
        .background(Color.cacheboxActivity)
        .environment(\.colorScheme, .light)
    }

    private func entry(_ title: String, _ symbol: String, isEnabled: Bool = true,
                       isDestructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .frame(width: 24)
                Text(title)
                Spacer(minLength: 0)
            }
            .font(.body)
            .foregroundStyle(isEnabled
                             ? (isDestructive ? Color(red: 0.6, green: 0, blue: 0) : Color.black)
                             : Color.black.opacity(0.35))
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(CacheboxButtonStyle(cornerRadius: CacheboxRowBox.cornerRadius))
        .disabled(!isEnabled)
    }
}


/// One trackable log in the drafts list.
private struct TrackableDraftRow: View {
    let draft: TrackableLogDraft

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(draft.type.iconName)
                .resizable()
                .interpolation(.high)
                .frame(width: 28, height: 28)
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
                Text(draft.trackableName.isEmpty ? draft.trackableCode
                     : "\(draft.trackableName) (\(draft.trackableCode))")
                    .font(.caption)
                    .foregroundStyle(Color.black.opacity(0.6))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(draft.date.formatted(date: .abbreviated, time: .omitted))
                    if !draft.cacheName.isEmpty { Text("· \(draft.cacheName)").lineLimit(1) }
                }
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
