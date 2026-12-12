import Foundation

/// Fetches logs and images of one cache from the web pages of geocaching.com, and posts the user's own
/// logs there.
///
/// Reading was the first part (connector document, section 4.5 called writing a separate step); posting a
/// log came later and sits at the bottom of this file. Nothing writes anything to the user's account
/// unless the user asked for it by name.
public actor GCWebProvider {
    public let session: GCWebSession

    public init(session: GCWebSession) {
        self.session = session
    }

    /// Everything one refresh of a cache brought in.
    public struct Fetched: Sendable, Equatable {
        public var logs: [CacheLog]
        /// Images hanging on the logs above.
        public var logImages: [CacheImage]
        /// Images of the listing itself (Cachebox: spoiler).
        public var spoilers: [CacheImage]
        /// How many images the cache's gallery holds in all, if the page said so. Only for showing.
        public var galleryCount: Int?
        /// Description, hint and waypoints off the same page - what a cache from the search is missing.
        public var listing: GCWebParser.Listing
        /// The head of the same page: favourite points, state, D/T, size, owner, coordinates and more.
        public var overview: GCWebParser.Overview
        /// The token of the page, which the logbook of this cache wants. Of no use to the caller.
        public var token = ""

        public init(logs: [CacheLog] = [], logImages: [CacheImage] = [], spoilers: [CacheImage] = [],
                    galleryCount: Int? = nil, listing: GCWebParser.Listing = .init(),
                    overview: GCWebParser.Overview = .init()) {
            self.logs = logs
            self.logImages = logImages
            self.spoilers = spoilers
            self.galleryCount = galleryCount
            self.listing = listing
            self.overview = overview
        }
    }

    /// Reads the cache page for the token, the head (favourite points, state, …), the listing
    /// (description, hint, waypoints) and the listing images, then the logbook.
    ///
    /// Two requests per cache, no more. Nothing is repeated on 401, 403 or 429 - the caller is told and
    /// decides (connector document, section 6).
    public func fetch(cacheCode: String, take: Int = GCWebParser.logsPerRequest,
                      includeSpoilers: Bool = true) async throws -> Fetched {
        var fetched = try await fetchPage(cacheCode: cacheCode, includeSpoilers: includeSpoilers)
        let format = await session.dateFormat()
        let url = GCWebParser.logbookURL(token: fetched.token, take: take, web: session.addresses.web)
        let data = try await session.data(for: url)
        let logbook = try GCWebParser.logbook(data, cacheCode: cacheCode, dateFormat: format,
                                              imageCDN: session.addresses.imageCDN)
        fetched.logs = logbook.logs
        fetched.logImages = logbook.images
        return fetched
    }

    /// The cache page alone: head, listing and listing images, without the logbook.
    ///
    /// One request per cache. This is what refreshing a whole list uses - a list of 300 caches would
    /// otherwise cost 600 requests for logs nobody asked for.
    public func fetchPage(cacheCode: String, includeSpoilers: Bool = true) async throws -> Fetched {
        let addresses = session.addresses
        let page = try await session.text(for: GCWebParser.cachePageURL(code: cacheCode, web: addresses.web))
        if page.contains("class=\"illustration lock-icon\"") { throw GCWebError.premiumOnly }
        guard let token = GCWebParser.userToken(in: page) else {
            throw GCWebError.parserChanged("kein userToken auf der Cache-Seite")
        }
        let format = await session.dateFormat()
        var fetched = Fetched(listing: GCWebParser.listing(in: page, cacheCode: cacheCode),
                              overview: GCWebParser.overview(in: page, dateFormat: format))
        fetched.token = token
        fetched.galleryCount = GCWebParser.gallery(in: page)?.count
        if includeSpoilers {
            fetched.spoilers = GCWebParser.spoilerImages(
                in: page, cacheCode: cacheCode,
                imageHost: GCWebParser.imageHostPattern(for: addresses.imageCDN))
        }
        return fetched
    }

    /// Downloads one image into the store and answers with its file name.
    public func download(_ image: CacheImage, into store: CacheImageStore) async throws -> String {
        guard let url = URL(string: image.url) else { throw GCWebError.parserChanged("Bildadresse") }
        let data = try await session.data(for: url)
        guard data.count > 64 else { throw GCWebError.parserChanged("Bild ist leer") }
        return try store.save(data, for: image)
    }
}

// MARK: - Pocket queries

extension GCWebProvider {
    /// The generated pocket queries of the signed-in user, newest first.
    ///
    /// One request. A basic member has none - that is an empty list, not an error.
    public func pocketQueries() async throws -> [GCPocketQuery] {
        let addresses = session.addresses
        let page = try await session.text(for: GCWebParser.pocketQueryListURL(web: addresses.web))
        let format = await session.dateFormat()
        let queries = try GCWebParser.pocketQueries(in: page, dateFormat: format)
        return queries.sorted { left, right in
            switch (left.generatedAt, right.generatedAt) {
            case (let a?, let b?) where a != b: a > b
            case (nil, _?): false
            case (_?, nil): true
            default: left.name.localizedCaseInsensitiveCompare(right.name) == .orderedAscending
            }
        }
    }

    /// Downloads one pocket query into `directory` and answers with the file it wrote.
    ///
    /// The answer has to be a ZIP; geocaching.com sends its sign-in page or an HTML error with status 200
    /// when something is wrong, and that must not end up in the import as a cache file.
    public func downloadPocketQuery(_ query: GCPocketQuery, into directory: URL) async throws -> URL {
        let data = try await session.data(for: GCWebParser.pocketQueryDownloadURL(guid: query.guid,
                                                                                  web: session.addresses.web))
        guard data.starts(with: [0x50, 0x4B]) else {        // "PK"
            throw GCWebError.parserChanged("die Antwort ist keine ZIP-Datei")
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: query.fileName)
        try? FileManager.default.removeItem(at: file)
        try data.write(to: file, options: .atomic)
        return file
    }
}

// MARK: - Writing a log

extension GCWebProvider {
    /// Which log types geocaching.com takes for this cache right now (c:geo `GCLoggingManager`
    /// reads them off the log page). One request; an empty answer means the page did not say, and the
    /// caller falls back to what the cache type suggests.
    public func availableLogTypes(cacheCode: String) async throws -> [LogType] {
        let page = try await session.text(for: GCWebLog.logPageURL(cacheCode: cacheCode,
                                                                   web: session.addresses.web))
        return GCWebLog.availableLogTypes(in: page)
    }

    /// Posts one log and answers with its `GL…` code.
    ///
    /// Two requests: the CSRF token, then the log itself. Nothing is repeated on its own - a log that
    /// may or may not have arrived must not be sent twice (connector document, section 6).
    public func createLog(_ post: GCWebLog.Post) async throws -> GCWebLog.Posted {
        guard !post.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw GCWebError.logIncomplete("Das Log hat noch keinen Text.")
        }
        let web = session.addresses.web
        let csrf = try await csrfToken()
        let body = try GCWebLog.createLogBody(post)
        let answer = try await session.authorizedData(for: GCWebLog.createLogURL(web: web), method: "POST",
                                                      body: body, contentType: "application/json",
                                                      headers: ["CSRF-Token": csrf])
        return try GCWebLog.posted(answer)
    }

    /// Posts a draft as a log and answers with the draft, marked as uploaded.
    ///
    /// `isPremiumMember` decides whether the favourite point is sent at all: the website leaves the field
    /// out for basic accounts, and so does c:geo. The pictures are not sent here - they are hung on the
    /// log afterwards (`uploadImage`), because they need its `GL…` code.
    public func upload(_ draft: LogDraft, isPremiumMember: Bool,
                       imageGUIDs: [String] = [],
                       trackableActions: [GCWebLog.TrackableAction] = []) async throws -> LogDraft {
        guard draft.isGeocachingCom else {
            throw GCWebError.logIncomplete("\(draft.cacheCode) ist kein Cache von geocaching.com.")
        }
        let post = GCWebLog.Post(cacheCode: draft.cacheCode, type: draft.type, date: draft.date,
                                 text: draft.text,
                                 usedFavoritePoint: isPremiumMember ? draft.usedFavoritePoint : nil,
                                 imageGUIDs: imageGUIDs, trackableActions: trackableActions)
        // A draft that already carries a `GL…` has been posted before: it is changed, not written again.
        // Posting it twice would leave two logs on the cache and no way to tell them apart.
        let posted = draft.logReference.hasPrefix("GL")
            ? try await editLog(post, logReference: draft.logReference)
            : try await createLog(post)
        var uploaded = draft
        uploaded.isUploaded = true
        uploaded.uploadedAt = Date()
        uploaded.logReference = posted.referenceCode
        uploaded.usedFavoritePoint = posted.usedFavoritePoint
        return uploaded
    }

    /// Changes a log that is already on geocaching.com.
    ///
    /// `imageGUIDs` has to carry every picture that is to stay on the log: the server writes the array as
    /// it comes, so an empty one takes them all off.
    @discardableResult
    public func editLog(_ post: GCWebLog.Post, logReference: String) async throws -> GCWebLog.Posted {
        guard logReference.hasPrefix("GL") else {
            throw GCWebError.logIncomplete("Das Log hat keine Kennung von geocaching.com.")
        }
        guard !post.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw GCWebError.logIncomplete("Das Log hat keinen Text.")
        }
        let web = session.addresses.web
        let csrf = try await csrfToken()
        let body = try GCWebLog.updateLogBody(post, logReference: logReference)
        let answer = try await session.authorizedData(for: GCWebLog.updateLogURL(web: web), method: "POST",
                                                      body: body, contentType: "application/json",
                                                      headers: ["CSRF-Token": csrf])
        return try GCWebLog.posted(answer)
    }

    /// Takes a log off geocaching.com again.
    public func deleteLog(_ logReference: String, reason: String = "") async throws {
        guard logReference.hasPrefix("GL") else {
            throw GCWebError.logIncomplete("Das Log hat keine Kennung von geocaching.com.")
        }
        let web = session.addresses.web
        let csrf = try await csrfToken()
        let body = try GCWebLog.deleteLogBody(logReference: logReference, reason: reason)
        let answer = try await session.authorizedData(for: GCWebLog.deleteLogURL(web: web), method: "POST",
                                                      body: body, contentType: "application/json",
                                                      headers: ["CSRF-Token": csrf])
        try GCWebLog.deleted(answer)
    }

    /// The token every writing request carries.
    func csrfToken() async throws -> String {
        let data = try await session.authorizedData(for: GCWebLog.csrfURL(web: session.addresses.web))
        guard let csrf = GCWebLog.csrfToken(data) else {
            throw GCWebError.parserChanged("kein CSRF-Token")
        }
        return csrf
    }
}

// MARK: - Pictures on a log

extension GCWebProvider {
    /// Hangs one picture on a log that is already there, and answers with what geocaching.com called it.
    ///
    /// Two requests at most: the bytes, then - only if there is a title or a text - the caption. Nothing is
    /// repeated on its own: a picture that may or may not have arrived must not be sent twice.
    public func uploadImage(_ data: Data, fileName: String = "bild.jpg", name: String = "",
                            description: String = "",
                            to logReference: String) async throws -> GCWebLogImage.Uploaded {
        guard logReference.hasPrefix("GL") else {
            throw GCWebError.logIncomplete("Das Log hat keine Kennung von geocaching.com.")
        }
        guard !data.isEmpty else { throw GCWebError.logIncomplete("Das Bild ist leer.") }
        guard data.count <= GCWebLogImage.maxBytes else {
            throw GCWebError.logIncomplete("Das Bild ist größer als 5 MB.")
        }
        let web = session.addresses.web
        let csrf = try await csrfToken()
        let boundary = GCWebLogImage.boundary()
        let body = GCWebLogImage.multipartBody(data, fileName: fileName,
                                               mimeType: GCWebLogImage.mimeType(of: data),
                                               boundary: boundary)
        let answer = try await session.authorizedData(
            for: GCWebLogImage.uploadURL(logReference: logReference, web: web), method: "POST", body: body,
            contentType: GCWebLogImage.contentType(boundary: boundary), headers: ["CSRF-Token": csrf])
        let uploaded = try GCWebLogImage.uploaded(answer)
        // The caption goes separately. If it fails the picture is still on the log, so the error is not
        // passed on - it would read as "the picture did not go", which is not what happened.
        if let caption = GCWebLogImage.captionBody(name: name, description: description) {
            _ = try? await session.authorizedData(
                for: GCWebLogImage.replaceURL(logReference: logReference, guid: uploaded.guid, web: web),
                method: "PUT", body: caption, contentType: GCWebLogImage.captionContentType,
                headers: ["CSRF-Token": csrf])
        }
        return uploaded
    }

    /// Takes a picture off a log again.
    public func deleteImage(guid: String, from logReference: String) async throws {
        guard !guid.isEmpty, logReference.hasPrefix("GL") else {
            throw GCWebError.logIncomplete("Das Bild hat keine Kennung von geocaching.com.")
        }
        let web = session.addresses.web
        let csrf = try await csrfToken()
        let body = try GCWebLogImage.deleteBody(logReference: logReference, guid: guid)
        let answer = try await session.authorizedData(for: GCWebLogImage.deleteURL(web: web), method: "POST",
                                                      body: body, contentType: "application/json",
                                                      headers: ["CSRF-Token": csrf])
        try GCWebLog.deleted(answer)
    }
}
