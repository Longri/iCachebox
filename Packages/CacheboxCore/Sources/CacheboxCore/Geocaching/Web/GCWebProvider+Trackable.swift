import Foundation

// Trackables: reading the inventory, a cache's contents and a trackable's own page, and writing logs.
// The addresses and what the answers look like are in GCWebTrackable.swift.

extension GCWebProvider {
    /// The signed-in user's own inventory - everything they carry around right now.
    ///
    /// Paged, because the interface hands out 50 at a time. A user with nothing has an empty list, not
    /// an error.
    public func inventory() async throws -> [Trackable] {
        var found: [Trackable] = []
        var skip = 0
        while true {
            let url = GCWebTrackable.inventoryURL(web: session.addresses.web,
                                                  take: GCWebTrackable.pageSize, skip: skip)
            let data = try await session.authorizedData(for: url)
            let page = try GCWebTrackable.inventory(data, isInInventory: true, web: session.addresses.web)
            found.append(contentsOf: page.trackables)
            if page.trackables.count < GCWebTrackable.pageSize { break }
            skip += GCWebTrackable.pageSize
            if skip > 2000 { break }        // a guard against a server that never says it is done
        }
        return found
    }

    /// What lies in one cache right now, with code and name. The tracking number is not in there - only
    /// whoever holds the tag has that.
    public func trackables(cacheCode: String) async throws -> [Trackable] {
        var found: [Trackable] = []
        var skip = 0
        while true {
            let url = GCWebTrackable.cacheInventoryURL(cacheCode: cacheCode, web: session.addresses.web,
                                                       take: GCWebTrackable.pageSize, skip: skip)
            let data = try await session.authorizedData(for: url)
            let page = try GCWebTrackable.inventory(data, cacheCode: cacheCode, web: session.addresses.web)
            found.append(contentsOf: page.trackables)
            if page.trackables.count < GCWebTrackable.pageSize { break }
            if let total = page.total, found.count >= total { break }
            skip += GCWebTrackable.pageSize
            if skip > 2000 { break }
        }
        return found
    }

    /// Everything one trackable's page says, with its logs.
    ///
    /// One request. `tracker` may be the public `TB…` or the secret number under the tag - the page
    /// takes both, and that is how a user who has only the number finds the trackable.
    public func trackable(tracker: String) async throws -> (trackable: Trackable, logs: [TrackableLog]) {
        let asked = tracker.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !asked.isEmpty else { throw GCWebError.logIncomplete("Kein Trackable-Code angegeben.") }
        let url = GCWebTrackable.detailsURL(tracker: asked, web: session.addresses.web)
        let page = try await session.text(for: url)
        let format = await session.dateFormat()
        guard let trackable = GCWebTrackable.details(in: page, tracker: asked, dateFormat: format, web: session.addresses.web) else {
            // the page answers with status 200 and a sentence when the code is unknown
            if page.contains("does not exist in the system") || page.contains("ElementNotFound") {
                throw GCWebError.notFound
            }
            throw GCWebError.parserChanged("Trackable-Seite ohne TB-Code")
        }
        let logs = GCWebTrackable.logs(in: page, trackableCode: trackable.code, dateFormat: format)
        return (trackable, logs)
    }

    /// The cache geocaching.com believes the trackable lies in. A "retrieved" log has to name it.
    public func currentGeocache(ofTrackable code: String) async throws -> String? {
        let page = try await session.text(for: GCWebTrackable.logPageURL(code: code,
                                                                        web: session.addresses.web))
        return GCWebTrackable.currentGeocache(in: page)
    }

    // MARK: - Writing

    /// Posts one trackable log and answers with its `TL…` code.
    ///
    /// Two requests, three for a "retrieved" log whose cache the caller did not name - then the log page
    /// is read first for the cache the trackable lies in, because the server refuses the log without it.
    /// Nothing is repeated on its own; a log that may have arrived must not be sent twice.
    public func createTrackableLog(_ post: GCWebTrackable.Post) async throws -> GCWebLog.Posted {
        var post = post
        try check(post)
        if post.type == .retrieved, post.cacheCode.isEmpty {
            post.cacheCode = (try? await currentGeocache(ofTrackable: post.trackableCode)) ?? ""
            guard !post.cacheCode.isEmpty else {
                throw GCWebError.logIncomplete(
                    "geocaching.com weiß nicht, in welchem Cache \(post.trackableCode) liegt – " +
                    "„Aufgenommen“ geht nur mit dem Cache.")
            }
        }
        let web = session.addresses.web
        let csrf = try await csrfToken()
        let body = try GCWebTrackable.createLogBody(post)
        let answer = try await session.authorizedData(for: GCWebTrackable.createLogURL(web: web),
                                                      method: "POST", body: body,
                                                      contentType: "application/json",
                                                      headers: ["CSRF-Token": csrf])
        return try GCWebLog.posted(answer)
    }

    /// Changes a trackable log that is already on geocaching.com.
    @discardableResult
    public func editTrackableLog(_ post: GCWebTrackable.Post,
                                 logReference: String) async throws -> GCWebLog.Posted {
        guard logReference.hasPrefix("TL") else {
            throw GCWebError.logIncomplete("Das Log hat keine Kennung von geocaching.com.")
        }
        try check(post)
        let web = session.addresses.web
        let csrf = try await csrfToken()
        let body = try GCWebTrackable.updateLogBody(post, logReference: logReference)
        let answer = try await session.authorizedData(for: GCWebTrackable.updateLogURL(web: web),
                                                      method: "POST", body: body,
                                                      contentType: "application/json",
                                                      headers: ["CSRF-Token": csrf])
        return try GCWebLog.posted(answer)
    }

    /// Takes a trackable log off geocaching.com again.
    public func deleteTrackableLog(_ logReference: String, reason: String = "") async throws {
        guard logReference.hasPrefix("TL") else {
            throw GCWebError.logIncomplete("Das Log hat keine Kennung von geocaching.com.")
        }
        let web = session.addresses.web
        let csrf = try await csrfToken()
        let body = try GCWebTrackable.deleteLogBody(logReference: logReference, reason: reason)
        let answer = try await session.authorizedData(for: GCWebTrackable.deleteLogURL(web: web),
                                                      method: "POST", body: body,
                                                      contentType: "application/json",
                                                      headers: ["CSRF-Token": csrf])
        try GCWebLog.deleted(answer)
    }

    /// Posts a waiting draft and answers with it, marked as uploaded.
    public func upload(_ draft: TrackableLogDraft) async throws -> TrackableLogDraft {
        let post = GCWebTrackable.Post(trackableCode: draft.trackableCode, type: draft.type,
                                       date: draft.date, text: draft.text,
                                       trackingCode: draft.trackingCode, cacheCode: draft.cacheCode)
        let posted = draft.logReference.hasPrefix("TL")
            ? try await editTrackableLog(post, logReference: draft.logReference)
            : try await createTrackableLog(post)
        var uploaded = draft
        uploaded.isUploaded = true
        uploaded.uploadedAt = Date()
        uploaded.logReference = posted.referenceCode
        return uploaded
    }

    /// What has to be there before anything goes out, so that a refusal does not cost a request.
    private func check(_ post: GCWebTrackable.Post) throws {
        guard !post.trackableCode.isEmpty else {
            throw GCWebError.logIncomplete("Kein Trackable angegeben.")
        }
        guard !post.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw GCWebError.logIncomplete("Das Log hat noch keinen Text.")
        }
        if post.type.needsTrackingCode, post.trackingCode.isEmpty {
            throw GCWebError.logIncomplete(
                "„\(post.type.label)“ geht nur mit der Nummer unter dem Anhänger.")
        }
        // "retrieved" finds its cache on the log page, and "discovered" happens as often at an event
        // or in somebody's hand as at a cache - these two are the ones Cachebox lets through as well.
        if post.type == .visited || post.type == .dropped, post.cacheCode.isEmpty {
            throw GCWebError.logIncomplete("„\(post.type.label)“ braucht einen Cache.")
        }
    }
}
