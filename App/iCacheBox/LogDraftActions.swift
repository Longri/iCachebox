import CacheboxCore
import SwiftUI

// Writing, keeping and uploading logs, as Cachebox does it (`DraftsView.addNewDraft`, `afterEdit`,
// `ShowDrafts.getContextMenu`, `UploadDraftsOrLogs`).
//
// The way through: a log is written for the selected cache, saved in the draft database, and either stays
// there until the user uploads it or goes to geocaching.com right away. That is Cachebox's "OK" / "GCLog";
// its third button, "GCDraft", uploads the log as a draft (field note) through Groundspeak's own API, which
// this app has no key for - the drafts leave as a `geocache_visits.txt` file instead, which the website
// reads under "Drafts › Upload".

/// What the quick button asks (Cachebox `ShowQuickDraft`: a small menu with the find type and DNF).
struct QuickDraftRequest: Identifiable, Equatable {
    var types: [LogType]
    var cacheName: String
    var id: String { cacheName + types.map(\.rawValue).joined() }
}

extension AppState {
    /// Everything that has to be true before a log can go to geocaching.com.
    var canUploadDrafts: Bool {
        web.isEnabled && web.isSignedIn && !drafts.isUploading
    }

    // MARK: - Writing a log

    /// Opens the editor for a new log of the selected cache (Cachebox `addNewDraft(logType, andEdit: true)`).
    func newDraft(type: LogType) {
        guard let draft = buildDraft(type: type) else { return }
        logEditor = LogDraftEditRequest(draft: draft, isNew: true)
    }

    /// Writes a log without opening the editor (Cachebox's quick draft: tap, done, buzz).
    func quickDraft(type: LogType) {
        guard let draft = buildDraft(type: type) else { return }
        Task {
            await saveDraft(draft, mode: .keep, isNew: true)
            show(.drafts)
        }
    }

    /// The quick button of the slider: the types that fit this cache, as a small menu (Cachebox shows
    /// "Gefunden"/"Nicht gefunden", for an event "Teilgenommen").
    func showQuickDraft() {
        guard let cache = selectedCache else { return }
        var types: [LogType] = []
        if cache.type.isEvent {
            types = [.attended]
        } else if cache.type == .webcam {
            types = [.webcamPhoto]
        } else {
            types = [.found, .didNotFind]
        }
        quickDraftRequest = QuickDraftRequest(types: types, cacheName: cache.name)
    }

    func editDraft(_ draft: LogDraft) {
        logEditor = LogDraftEditRequest(draft: draft, isNew: false)
    }

    /// A fresh draft for the selected cache, with the find number counted up as Cachebox does.
    private func buildDraft(type: LogType) -> LogDraft? {
        guard let cache = selectedCache else { return nil }
        // The identity is handed out here, not when the draft is first written: pictures are kept in a
        // folder named after it, and the user may add one before pressing "Speichern".
        var draft = LogDraft(cacheCode: cache.code, cacheName: cache.name, cacheType: cache.type,
                             listName: lists.currentName ?? "", date: Date(), type: type,
                             uuid: UUID().uuidString)
        if type.countsAsFound {
            // Cachebox: a cache that is not found yet raises the find count by one
            draft.foundNumber = cache.isFound ? drafts.foundCount : drafts.foundCount + 1
        }
        // the text the user chose for this kind of log; empty if there is none
        draft.text = renderedLogTemplate(LogTemplateKind(for: type), for: draft)
        return draft
    }

    // MARK: - Templates

    /// The text of a template as the user wrote it, placeholders and all. Empty if there is none. The
    /// texts lie in the user's settings, so they travel to the other devices with the sync.
    func logTemplate(_ kind: LogTemplateKind) -> String {
        guard let userData = lists.userData, let text = try? userData.setting(kind.settingKey) else { return "" }
        return text
    }

    /// An empty text takes the template away again (`nil` is a value of its own that the sync carries).
    func setLogTemplate(_ text: String, kind: LogTemplateKind) {
        let stored = logTemplate(kind)
        guard text != stored else { return }
        try? lists.userData?.setSetting(text.isEmpty ? nil : text, key: kind.settingKey)
    }

    /// What a template says for this log: its placeholders filled with the cache, the day of the log, the
    /// find number and the name on geocaching.com.
    func renderedLogTemplate(_ kind: LogTemplateKind, for draft: LogDraft) -> String {
        let template = logTemplate(kind)
        guard !template.isEmpty else { return "" }
        let owner = lists.caches.first { $0.code == draft.cacheCode }?.owner ?? ""
        return LogTemplate.render(template, LogTemplateContext(
            date: draft.date, finds: draft.foundNumber, owner: owner, cacheName: draft.cacheName,
            cacheCode: draft.cacheCode, user: web.username ?? ""))
    }

    /// Made-up cache data for the preview on the settings page.
    var sampleTemplateContext: LogTemplateContext {
        LogTemplateContext(finds: drafts.foundCount + 1, owner: "Owner", cacheName: "Name des Caches",
                           cacheCode: "GC12345", user: web.username ?? "Dein Name")
    }

    /// Saves a log and, if asked for, posts it right away (Cachebox `afterEdit` with its `SaveMode`).
    func saveDraft(_ draft: LogDraft, mode: LogSaveMode, isNew: Bool) async {
        // a find and a DNF of the same cache cannot both be waiting (Cachebox deletes the other one)
        if isNew {
            if draft.type.countsAsFound {
                await drafts.deletePending(cacheCode: draft.cacheCode, types: [.didNotFind])
            } else if draft.type == .didNotFind {
                await drafts.deletePending(cacheCode: draft.cacheCode,
                                           types: [.found, .attended, .webcamPhoto])
            }
        }
        guard let saved = await drafts.save(draft) else { return }
        if isNew { applyFoundState(of: saved) }
        if mode == .post {
            await uploadDraft(saved)
        }
    }

    /// Marks the cache as found or not found, as the log says (Cachebox does this on every new draft and
    /// keeps its find counter in step).
    private func applyFoundState(of draft: LogDraft) {
        guard let cache = lists.caches.first(where: { $0.code == draft.cacheCode }) else { return }
        if draft.type.countsAsFound {
            guard !cache.isFound else { return }
            lists.setFound(true, code: cache.code)
            drafts.foundCount = max(drafts.foundCount, draft.foundNumber)
        } else if draft.type == .didNotFind {
            guard cache.isFound else { return }
            lists.setFound(false, code: cache.code)
            drafts.foundCount = max(0, drafts.foundCount - 1)
        }
        refreshSelection()
    }

    // MARK: - Uploading

    /// Posts one log (Cachebox `uploadDraftOrLog`).
    func uploadDraft(_ draft: LogDraft) async {
        guard canUploadDrafts else {
            drafts.errorMessage = web.isEnabled
                ? "Nicht bei geocaching.com angemeldet (Mehr › Geocaching-Konto)."
                : "Der Zugriff auf geocaching.com ist ausgeschaltet (Mehr › Einstellungen)."
            return
        }
        if await drafts.upload(draft, account: web) != nil {
            // the posted log is in the list now, so the cache view and the slider show it
            waypointRevision += 1
        }
    }

    /// Posts every waiting log, one after another (Cachebox `UploadDrafts`).
    func uploadAllDrafts() async {
        guard canUploadDrafts else {
            drafts.errorMessage = web.isEnabled
                ? "Nicht bei geocaching.com angemeldet (Mehr › Geocaching-Konto)."
                : "Der Zugriff auf geocaching.com ist ausgeschaltet (Mehr › Einstellungen)."
            return
        }
        let posted = await drafts.uploadAll(account: web)
        if !posted.isEmpty { waypointRevision += 1 }
    }

    // MARK: - The rest of the draft menu

    func deleteDraft(_ draft: LogDraft) async {
        // Cachebox takes the find back when a find draft is deleted
        if draft.type.countsAsFound, let cache = lists.caches.first(where: { $0.code == draft.cacheCode }),
           cache.isFound {
            lists.setFound(false, code: cache.code)
            drafts.foundCount = max(0, drafts.foundCount - 1)
            refreshSelection()
        }
        await drafts.delete(draft)
        // the pictures go with it; what is already on geocaching.com stays there, the log does too
        await drafts.purgeImageFolders()
    }

    /// Takes a posted log off geocaching.com again (c:geo `deleteLog`; Cachebox cannot do it at all).
    ///
    /// The draft itself stays, marked as waiting again, so that the user can correct it and send it anew.
    func deletePostedLog(_ draft: LogDraft, reason: String = "") async {
        guard web.isEnabled, web.isSignedIn else {
            drafts.errorMessage = "Nicht bei geocaching.com angemeldet (Mehr › Geocaching-Konto)."
            return
        }
        guard draft.logURL != nil else { return }
        do {
            try await web.provider.deleteLog(draft.logReference, reason: reason)
            var back = draft
            back.isUploaded = false
            back.uploadedAt = nil
            back.logReference = ""
            await drafts.save(back)
            await drafts.forgetUploadedImages(of: draft)
            await drafts.removeFromList(draft)      // the cache must not go on showing it
            drafts.message = "Das Log wurde auf geocaching.com gelöscht."
            waypointRevision += 1
        } catch {
            web.handle(error)
            drafts.errorMessage = error.localizedDescription
        }
    }

    /// Cachebox `selectCacheFromDraft`: shows the cache of a draft, if its list is still the open one.
    func selectCache(of draft: LogDraft) {
        if let cache = lists.caches.first(where: { $0.code == draft.cacheCode }) {
            select(cache)
            return
        }
        drafts.errorMessage = draft.listName.isEmpty || draft.listName == lists.currentName
            ? "\(draft.cacheCode) ist nicht in der geöffneten Liste."
            : "\(draft.cacheCode) liegt in der Liste „\(draft.listName)“."
    }

    /// Writes the waiting logs as `geocache_visits.txt` and offers it to another app (Cachebox writes the
    /// same file for Garmin devices; geocaching.com reads it under "Drafts › Upload").
    func exportFieldNotes() async {
        guard let file = await drafts.writeFieldNotes() else {
            drafts.errorMessage = "Keine wartenden Logs für geocaching.com."
            return
        }
        ShareSheet.present([file])
    }

    // MARK: - The menu of the drafts view (Cachebox `ShowDrafts.getContextMenu`)

    var draftEntries: [MenuEntry] {
        var entries: [MenuEntry] = []
        if let cache = selectedCache {
            let isOwner = !cache.owner.isEmpty && cache.owner.caseInsensitiveCompare(web.username ?? "\u{0}")
                == .orderedSame
            for type in LogType.userTypes(for: cache.type, isOwner: isOwner,
                                          isGeocachingCom: cache.code.uppercased().hasPrefix("GC")) {
                entries.append(MenuEntry(type.title, image: type.iconName, id: "draft-\(type.rawValue)") {
                    [weak self] in self?.newDraft(type: type)
                })
            }
            entries.append(.divider("upload"))
        }
        let pending = drafts.pendingCount
        entries += [
            MenuEntry(pending > 0 ? "Logs hochladen (\(pending))" : "Logs hochladen",
                      systemImage: "square.and.arrow.up",
                      isDisabled: pending == 0 || !canUploadDrafts) { [weak self] in
                Task { await self?.uploadAllDrafts() }
            },
            MenuEntry("Als Datei exportieren …", systemImage: "doc.badge.arrow.up",
                      isDisabled: pending == 0) { [weak self] in
                Task { await self?.exportFieldNotes() }
            },
            .divider("mark"),
            MenuEntry("Alle als hochgeladen markieren", systemImage: "checkmark.circle",
                      isDisabled: pending == 0, runsImmediately: true, level: .advanced) { [weak self] in
                Task { await self?.drafts.setAllUploaded(true) }
            },
            MenuEntry("Alle als nicht hochgeladen markieren", systemImage: "clock.arrow.circlepath",
                      isDisabled: drafts.drafts.allSatisfy(\.isPending), runsImmediately: true,
                      level: .advanced) { [weak self] in
                Task { await self?.drafts.setAllUploaded(false) }
            },
            MenuEntry("Alle Entwürfe löschen", systemImage: "trash",
                      isDisabled: drafts.drafts.isEmpty) { [weak self] in
                self?.deleteAllDrafts = true
            },
        ]
        return entries
    }
}
