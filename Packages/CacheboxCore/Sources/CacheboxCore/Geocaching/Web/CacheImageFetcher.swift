import Foundation

/// Fetches an image of a cache description from wherever the owner put it - and nothing else.
///
/// The images of a description lie on any server on the web, not only on geocaching.com. They are therefore
/// fetched by a client of their own: **no cookie of any kind** (the sign-in of geocaching.com must never go
/// to a stranger's server), `https` only, no address that points into the phone's own or a private
/// network, a size limit, and the answer has to look like an image. Redirects go through the same check.
public struct CacheImageFetcher: Sendable {
    public enum Failure: Error, LocalizedError, Equatable {
        case notAllowed
        case status(Int)
        case tooLarge
        case notAnImage

        public var errorDescription: String? {
            switch self {
            case .notAllowed: "Adresse nicht erlaubt"
            case .status(let code): "Server antwortet mit \(code)"
            case .tooLarge: "Bild zu groß"
            case .notAnImage: "Antwort ist kein Bild"
            }
        }
    }

    public static let maxBytes = 12_000_000

    private let session: URLSession
    private let allows: @Sendable (URL) -> Bool

    /// `allows` is only replaced by tests, which talk to a server on 127.0.0.1.
    public init(session: URLSession? = nil, allows: @escaping @Sendable (URL) -> Bool = CacheImageFetcher.isAllowed) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.httpCookieStorage = nil
            configuration.httpShouldSetCookies = false
            configuration.urlCredentialStorage = nil
            configuration.urlCache = nil
            configuration.timeoutIntervalForRequest = 20
            configuration.timeoutIntervalForResource = 60
            self.session = URLSession(configuration: configuration)
        }
        self.allows = allows
    }

    public func fetch(_ url: URL) async throws -> Data {
        guard allows(url) else { throw Failure.notAllowed }
        var request = URLRequest(url: url)
        request.httpShouldHandleCookies = false
        let guardRedirects = RedirectGuard(allows: allows)
        let (data, response) = try await session.data(for: request, delegate: guardRedirects)
        guard let http = response as? HTTPURLResponse else { throw Failure.notAllowed }
        if guardRedirects.refused { throw Failure.notAllowed }
        guard (200...299).contains(http.statusCode) else { throw Failure.status(http.statusCode) }
        guard data.count <= Self.maxBytes else { throw Failure.tooLarge }
        guard Self.looksLikeImage(data) else { throw Failure.notAnImage }
        return data
    }

    /// `https`, a real host name or a public address - not `localhost`, `.local`, an address literal of
    /// IPv6, or one of the private IPv4 ranges.
    public static func isAllowed(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased(), !host.isEmpty else { return false }
        if host == "localhost" || host.hasSuffix(".localhost") || host.hasSuffix(".local")
            || host.hasSuffix(".internal") || host.hasSuffix(".lan") { return false }
        if host.contains(":") { return false }
        let octets = host.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        if octets.count == 4, octets.allSatisfy({ $0 != nil && (0...255).contains($0!) }) {
            let a = octets[0]!, b = octets[1]!
            if a == 0 || a == 10 || a == 127 || (a == 169 && b == 254) || (a == 172 && (16...31).contains(b))
                || (a == 192 && b == 168) || (a == 100 && (64...127).contains(b)) { return false }
        }
        return true
    }

    /// The first bytes of JPEG, PNG, GIF, WebP, BMP or HEIC. A web server may call anything `image/png`;
    /// what lands in the image folder has to be what the name says.
    public static func looksLikeImage(_ data: Data) -> Bool {
        guard data.count > 64 else { return false }
        let head = [UInt8](data.prefix(12))
        if head.starts(with: [0xFF, 0xD8, 0xFF]) { return true }                          // JPEG
        if head.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return true }                    // PNG
        if head.starts(with: Array("GIF8".utf8)) { return true }                          // GIF
        if head.starts(with: Array("BM".utf8)) { return true }                            // BMP
        if head.starts(with: Array("RIFF".utf8)), head.count >= 12,
           Array(head[8..<12]) == Array("WEBP".utf8) { return true }                      // WebP
        if head.count >= 12, Array(head[4..<8]) == Array("ftyp".utf8) { return true }     // HEIC
        return false
    }

    private final class RedirectGuard: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let allows: @Sendable (URL) -> Bool
        private let lock = NSLock()
        private var _refused = false
        var refused: Bool { lock.withLock { _refused } }

        init(allows: @escaping @Sendable (URL) -> Bool) { self.allows = allows }

        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            if let url = request.url, allows(url) {
                completionHandler(request)
            } else {
                lock.withLock { _refused = true }
                completionHandler(nil)
            }
        }
    }
}
