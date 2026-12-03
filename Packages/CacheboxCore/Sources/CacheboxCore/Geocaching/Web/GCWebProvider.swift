import Foundation

/// Fetches logs and images of one cache from the web pages of geocaching.com.
///
/// Reading only. Writing functions (posting a log, trackables) are not part of this and are not planned
/// here (connector document, section 4.5).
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

        public init(logs: [CacheLog] = [], logImages: [CacheImage] = [], spoilers: [CacheImage] = [],
                    galleryCount: Int? = nil, listing: GCWebParser.Listing = .init()) {
            self.logs = logs
            self.logImages = logImages
            self.spoilers = spoilers
            self.galleryCount = galleryCount
            self.listing = listing
        }
    }

    /// Reads the cache page for the token, the listing (description, hint, waypoints) and the listing
    /// images, then the logbook.
    ///
    /// Two requests per cache, no more. Nothing is repeated on 401, 403 or 429 - the caller is told and
    /// decides (connector document, section 6).
    public func fetch(cacheCode: String, take: Int = GCWebParser.logsPerRequest,
                      includeSpoilers: Bool = true) async throws -> Fetched {
        let addresses = session.addresses
        let page = try await session.text(for: GCWebParser.cachePageURL(code: cacheCode, web: addresses.web))
        if page.contains("class=\"illustration lock-icon\"") { throw GCWebError.premiumOnly }
        guard let token = GCWebParser.userToken(in: page) else {
            throw GCWebError.parserChanged("kein userToken auf der Cache-Seite")
        }
        let format = await session.dateFormat()
        let url = GCWebParser.logbookURL(token: token, take: take, web: addresses.web)
        let data = try await session.data(for: url)
        let logbook = try GCWebParser.logbook(data, cacheCode: cacheCode, dateFormat: format,
                                              imageCDN: addresses.imageCDN)
        return Fetched(logs: logbook.logs, logImages: logbook.images,
                       spoilers: includeSpoilers
                           ? GCWebParser.spoilerImages(in: page, cacheCode: cacheCode,
                                                       imageHost: GCWebParser.imageHostPattern(for: addresses.imageCDN))
                           : [],
                       galleryCount: GCWebParser.gallery(in: page)?.count,
                       listing: GCWebParser.listing(in: page, cacheCode: cacheCode))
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
