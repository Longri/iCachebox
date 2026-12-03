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

        public init(logs: [CacheLog] = [], logImages: [CacheImage] = [], spoilers: [CacheImage] = [],
                    galleryCount: Int? = nil) {
            self.logs = logs
            self.logImages = logImages
            self.spoilers = spoilers
            self.galleryCount = galleryCount
        }
    }

    /// Reads the cache page for the token and the listing images, then the logbook.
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
                       galleryCount: GCWebParser.gallery(in: page)?.count)
    }

    /// Downloads one image into the store and answers with its file name.
    public func download(_ image: CacheImage, into store: CacheImageStore) async throws -> String {
        guard let url = URL(string: image.url) else { throw GCWebError.parserChanged("Bildadresse") }
        let data = try await session.data(for: url)
        guard data.count > 64 else { throw GCWebError.parserChanged("Bild ist leer") }
        return try store.save(data, for: image)
    }
}
