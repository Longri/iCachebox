import Foundation
import Testing
@testable import CacheboxCore

// Made-up descriptions; the one test that fetches talks to a test server on 127.0.0.1.

@Suite struct HTMLImagesTests {
    private let base = URL(string: "https://www.geocaching.com/")!

    @Test func readsTheAddressesAsWritten() {
        let html = """
        <p>Start <img src="https://img.geocaching.com/a.jpg" alt="a"> und
        <IMG class='x' SRC='http://example.org/b.png?x=1&amp;y=2'/>
        <img src="//cdn.example.org/c.gif"><img alt="ohne"><img src="https://img.geocaching.com/a.jpg"></p>
        """
        #expect(HTMLImages.sources(in: html) == [
            "https://img.geocaching.com/a.jpg", "http://example.org/b.png?x=1&amp;y=2", "//cdn.example.org/c.gif"])
    }

    @Test func resolvesToHTTPSAndRefusesTheRest() {
        #expect(HTMLImages.resolve("http://example.org/b.png?x=1&amp;y=2", base: base)?.absoluteString
                == "https://example.org/b.png?x=1&y=2")
        #expect(HTMLImages.resolve("//cdn.example.org/c.gif", base: base)?.absoluteString
                == "https://cdn.example.org/c.gif")
        #expect(HTMLImages.resolve("/images/x.png", base: base)?.absoluteString
                == "https://www.geocaching.com/images/x.png")
        #expect(HTMLImages.resolve("data:image/png;base64,AAAA", base: base) == nil)
        #expect(HTMLImages.resolve("javascript:alert(1)", base: base) == nil)
        #expect(HTMLImages.resolve("  ", base: base) == nil)
    }

    @Test func doublesAreMergedAndTheListIsCapped() {
        let html = (0..<100).map { "<img src=\"https://example.org/\($0 % 80).jpg\">" }.joined()
        let images = HTMLImages.images(in: html, base: base)
        #expect(images.count == HTMLImages.limit)
        #expect(Set(images).count == images.count)
    }

    @Test func pointsDownloadedImagesAtTheLocalScheme() {
        let html = #"<p><img src="http://example.org/b.png"><img src="https://example.org/missing.png"></p>"#
        let images = [
            CacheImage(id: "https://example.org/b.png", cacheCode: "GC1ABCD", kind: .description,
                       url: "https://example.org/b.png", fileName: "abc.png"),
            CacheImage(id: "https://example.org/missing.png", cacheCode: "GC1ABCD", kind: .description,
                       url: "https://example.org/missing.png"),
            // a spoiler with the same address is no description image
            CacheImage(id: "s", cacheCode: "GC1ABCD", kind: .spoiler, url: "https://example.org/missing.png",
                       fileName: "zzz.png")]
        let result = HTMLImages.offline(html, images: images, base: base, scheme: "icb-image")
        #expect(result == #"<p><img src="icb-image://GC1ABCD/abc.png"><img src="https://example.org/missing.png"></p>"#)
        #expect(HTMLImages.offline(html, images: [], base: base, scheme: "icb-image") == html)
    }

    @Test func theDatabaseKeepsFilesOfImagesThatStay() throws {
        let database = try Fixture.database()
        var cache = Geocache(code: "GC1ABCD", name: "Test", coordinate: Coordinate(latitude: 53, longitude: 8))
        cache.longDescription = #"<img src="https://example.org/a.jpg"><img src="https://example.org/b.jpg">"#
        cache.longDescriptionIsHTML = true
        try database.upsert(cache)
        #expect(try database.noteDescriptionImages(cacheCode: "GC1ABCD").isEmpty)
        let first = try database.images(cacheCode: "GC1ABCD", kind: .description)
        #expect(first.map(\.url) == ["https://example.org/a.jpg", "https://example.org/b.jpg"])
        try database.setImageFile("a1.jpg", id: first[0].id, cacheCode: "GC1ABCD")
        try database.setImageFile("b1.jpg", id: first[1].id, cacheCode: "GC1ABCD")

        // the text changes: b is gone, c is new, a stays with its file
        cache.longDescription = #"<img src="https://example.org/a.jpg"><img src="https://example.org/c.jpg">"#
        try database.upsert(cache)
        #expect(try database.noteDescriptionImages(cacheCode: "GC1ABCD") == ["b1.jpg"])
        let second = try database.images(cacheCode: "GC1ABCD", kind: .description)
        #expect(second.map(\.url) == ["https://example.org/a.jpg", "https://example.org/c.jpg"])
        #expect(second.map(\.fileName) == ["a1.jpg", nil])

        // plain text has no images, and the spoilers stay out of it
        cache.longDescriptionIsHTML = false
        try database.upsert(cache)
        _ = try database.noteDescriptionImages(cacheCode: "GC1ABCD")
        #expect(try database.images(cacheCode: "GC1ABCD", kind: .description).isEmpty)
    }

    @Test func theStoreAnswersOnlyForFilesThatAreThere() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CacheImageStore(root: root)
        let image = CacheImage(id: "u", cacheCode: "GC1ABCD", kind: .description, url: "https://example.org/a.jpg")
        let name = try store.save(Data(repeating: 1, count: 100), for: image)
        #expect(store.fileURL(cacheCode: "GC1ABCD", fileName: name) != nil)
        #expect(store.fileURL(cacheCode: "GC1ABCD", fileName: "nope.jpg") == nil)
        // a request from outside cannot leave the image folder
        #expect(store.fileURL(cacheCode: "../GC1ABCD", fileName: name) == nil)
        #expect(store.fileURL(cacheCode: "GC1ABCD", fileName: "../../x.jpg") == nil)
    }
}

@Suite struct CacheImageFetcherTests {
    private func gif(_ bytes: Int = 100) -> String { "GIF89a" + String(repeating: "A", count: bytes - 6) }

    @Test func onlyPublicHTTPSAddressesAreAllowed() {
        func allowed(_ text: String) -> Bool { CacheImageFetcher.isAllowed(URL(string: text)!) }
        #expect(allowed("https://img.geocaching.com/a.jpg"))
        #expect(allowed("https://93.184.216.34/a.jpg"))
        #expect(!allowed("http://example.org/a.jpg"))
        #expect(!allowed("https://localhost/a.jpg"))
        #expect(!allowed("https://printer.local/a.jpg"))
        #expect(!allowed("https://127.0.0.1/a.jpg"))
        #expect(!allowed("https://10.0.0.5/a.jpg"))
        #expect(!allowed("https://192.168.1.1/a.jpg"))
        #expect(!allowed("https://172.20.0.1/a.jpg"))
        #expect(!allowed("https://169.254.1.1/a.jpg"))
        #expect(!allowed("https://[::1]/a.jpg"))
        #expect(CacheImageFetcher.isAllowed(URL(string: "https://172.32.0.1/a.jpg")!))
    }

    @Test func refusesWhatTheOutsideAddressRuleForbids() async {
        let fetcher = CacheImageFetcher()
        await #expect(throws: CacheImageFetcher.Failure.notAllowed) {
            try await fetcher.fetch(URL(string: "https://127.0.0.1/a.jpg")!)
        }
    }

    @Test func recognisesImagesByTheirFirstBytes() {
        #expect(CacheImageFetcher.looksLikeImage(Data([0xFF, 0xD8, 0xFF, 0xE0] + [UInt8](repeating: 0, count: 80))))
        #expect(CacheImageFetcher.looksLikeImage(Data([0x89, 0x50, 0x4E, 0x47] + [UInt8](repeating: 0, count: 80))))
        #expect(CacheImageFetcher.looksLikeImage(Data(gif().utf8)))
        #expect(!CacheImageFetcher.looksLikeImage(Data("<html>".utf8 + [UInt8](repeating: 65, count: 80))))
        #expect(!CacheImageFetcher.looksLikeImage(Data(gif(40).utf8)))       // too short to be one
    }

    // MARK: - Over real HTTP against a test server

    private final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var headers: [[String: String]] = []
        func note(_ request: TinyHTTPServer.Request) { lock.withLock { headers.append(request.headers) } }
        var all: [[String: String]] { lock.withLock { headers } }
    }

    @Test func fetchesAnImageWithoutAnyCookieAndRefusesTheRest() async throws {
        let seen = Seen()
        let big = gif(CacheImageFetcher.maxBytes + 10)
        let server = try TinyHTTPServer { request in
            seen.note(request)
            switch request.path {
            case "/ok.gif": return .init(json: gif(), contentType: "image/gif")
            case "/page.gif": return .init(json: "<html>" + String(repeating: "x", count: 100), contentType: "image/gif")
            case "/big.gif": return .init(json: big, contentType: "image/gif")
            case "/moved.gif": return .init(status: 302, json: "", headers: ["Location": "https://127.0.0.1/x.gif"])
            default: return .init(status: 404, json: "nope")
            }
        }
        try await server.start()
        defer { server.stop() }
        // the test server speaks http on 127.0.0.1, which the real rule forbids
        let fetcher = CacheImageFetcher(allows: { $0.host == "127.0.0.1" && $0.scheme == "http" })
        let base = server.baseURL

        let data = try await fetcher.fetch(base.appending(path: "ok.gif"))
        #expect(data == Data(gif().utf8))
        #expect(seen.all.allSatisfy { $0["Cookie"] == nil && $0["cookie"] == nil })

        await #expect(throws: CacheImageFetcher.Failure.notAnImage) { try await fetcher.fetch(base.appending(path: "page.gif")) }
        await #expect(throws: CacheImageFetcher.Failure.tooLarge) { try await fetcher.fetch(base.appending(path: "big.gif")) }
        await #expect(throws: CacheImageFetcher.Failure.status(404)) { try await fetcher.fetch(base.appending(path: "gone.gif")) }
        // a redirect to an address the rule forbids is not followed
        await #expect(throws: CacheImageFetcher.Failure.notAllowed) { try await fetcher.fetch(base.appending(path: "moved.gif")) }
    }
}
