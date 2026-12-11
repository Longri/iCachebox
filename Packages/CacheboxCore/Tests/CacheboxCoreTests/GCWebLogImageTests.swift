import Foundation
import Testing
@testable import CacheboxCore

// Everything below is made up and, where it goes over HTTP, runs against a test server on 127.0.0.1;
// nothing here talks to geocaching.com.

@Suite struct GCWebLogImageTests {
    private let web = URL(string: "https://www.geocaching.com")!

    /// A JPEG as far as anything here cares: the first three bytes are what says so.
    private func jpeg(_ bytes: Int = 64) -> Data {
        var data = Data([0xFF, 0xD8, 0xFF, 0xE0])
        data.append(Data(repeating: 0x41, count: max(0, bytes - 4)))
        return data
    }

    // MARK: - Addresses

    @Test func theAddressesAreTheOnesOfTheWebsite() {
        #expect(GCWebLogImage.uploadURL(logReference: "GL1TEST", web: web).absoluteString
                == "https://www.geocaching.com/api/live/v1/logs/GL1TEST/images")
        #expect(GCWebLogImage.replaceURL(logReference: "GL1TEST", guid: "abc-123", web: web).absoluteString
                == "https://www.geocaching.com/api/live/v1/images/GL1TEST/abc-123/replace")
        #expect(GCWebLogImage.deleteURL(web: web).absoluteString
                == "https://www.geocaching.com/api/live/v1/trpc/web.images.delete?batch=1")
        #expect(GCWebLog.updateLogURL(web: web).absoluteString
                == "https://www.geocaching.com/api/live/v1/trpc/web.logs.updateGeocacheLog?batch=1")
        #expect(GCWebLog.deleteLogURL(web: web).absoluteString
                == "https://www.geocaching.com/api/live/v1/trpc/web.logs.deleteGeocacheLog?batch=1")
    }

    // MARK: - The multipart body

    @Test func theBodyCarriesTheBytesInOnePartCalledImage() throws {
        let bytes = jpeg(32)
        let boundary = "BOUND"
        let body = GCWebLogImage.multipartBody(bytes, fileName: "foto.jpg", mimeType: "image/jpeg",
                                               boundary: boundary)
        let text = String(decoding: body, as: UTF8.self)
        #expect(text.hasPrefix("--BOUND\r\n"))
        #expect(text.contains("Content-Disposition: form-data; name=\"image\"; filename=\"foto.jpg\""))
        #expect(text.contains("Content-Type: image/jpeg\r\n\r\n"))
        #expect(text.hasSuffix("\r\n--BOUND--\r\n"))
        // the bytes themselves go in untouched
        #expect(body.range(of: bytes) != nil)
    }

    @Test func aFileNameCannotCarryAPathIntoTheRequest() {
        let body = GCWebLogImage.multipartBody(jpeg(), fileName: "../../etc/passwd\"x", boundary: "B")
        let text = String(decoding: body, as: UTF8.self)
        #expect(!text.contains("../"))
        #expect(!text.contains("filename=\"../"))
        #expect(text.contains("filename=\".._.._etc_passwd_x\""))
    }

    @Test func eachBodyGetsABoundaryOfItsOwn() {
        #expect(GCWebLogImage.boundary() != GCWebLogImage.boundary())
        #expect(GCWebLogImage.contentType(boundary: "B") == "multipart/form-data; boundary=B")
    }

    // MARK: - What the file is

    @Test func theTypeIsReadFromTheBytesNotFromTheName() {
        #expect(GCWebLogImage.mimeType(of: jpeg()) == "image/jpeg")
        #expect(GCWebLogImage.mimeType(of: Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]))
                == "image/png")
        #expect(GCWebLogImage.mimeType(of: Data("GIF89a".utf8)) == "image/gif")
        var webp = Data("RIFF".utf8); webp.append(Data([0, 0, 0, 0])); webp.append(Data("WEBP".utf8))
        #expect(GCWebLogImage.mimeType(of: webp) == "image/webp")
        #expect(GCWebLogImage.mimeType(of: Data("nonsense".utf8)) == "application/octet-stream")
        #expect(GCWebLogImage.ending(for: "image/png") == "png")
        #expect(GCWebLogImage.ending(for: "application/octet-stream") == "jpg")
    }

    // MARK: - Title and text

    @Test func theCaptionGoesOutFormEncodedAndLeavesOutWhatIsEmpty() throws {
        let both = try #require(GCWebLogImage.captionBody(name: "Der Blick", description: "von oben & unten"))
        let text = String(decoding: both, as: UTF8.self)
        #expect(text == "name=Der+Blick&description=von+oben+%26+unten")

        let onlyName = try #require(GCWebLogImage.captionBody(name: "Titel", description: "  "))
        #expect(String(decoding: onlyName, as: UTF8.self) == "name=Titel")

        // nothing to say: no second request at all
        #expect(GCWebLogImage.captionBody(name: "", description: "") == nil)
        #expect(GCWebLogImage.captionBody(name: " ", description: "\n") == nil)
    }

    @Test func umlautsSurviveTheFormEncoding() throws {
        let body = try #require(GCWebLogImage.captionBody(name: "Schöne Höhle", description: ""))
        #expect(String(decoding: body, as: UTF8.self) == "name=Sch%C3%B6ne+H%C3%B6hle")
    }

    // MARK: - The answer

    @Test func theGuidAndTheAddressComeOutOfTheAnswer() throws {
        let answer = """
            {"guid":"c7a-1b2-3c4","url":"https://img.geocaching.com/c7a-1b2-3c4.jpg",
             "thumbnailUrl":"https://img.geocaching.com/large/c7a-1b2-3c4.jpg","success":true}
            """
        let uploaded = try GCWebLogImage.uploaded(Data(answer.utf8))
        #expect(uploaded.guid == "c7a-1b2-3c4")
        #expect(uploaded.url == "https://img.geocaching.com/c7a-1b2-3c4.jpg")
        #expect(uploaded.thumbnailURL == "https://img.geocaching.com/large/c7a-1b2-3c4.jpg")
    }

    @Test func aRefusedPictureSaysWhatTheServerSaid() {
        let answer = #"{"success":false,"message":"Image too large"}"#
        #expect(throws: GCWebError.logRefused("Image too large")) {
            try GCWebLogImage.uploaded(Data(answer.utf8))
        }
    }

    @Test func anAnswerOfAnotherShapeStopsInsteadOfPretendingItWorked() {
        #expect(throws: GCWebError.self) { try GCWebLogImage.uploaded(Data(#"{"success":true}"#.utf8)) }
        #expect(throws: GCWebError.self) { try GCWebLogImage.uploaded(Data("<html>nope</html>".utf8)) }
    }

    // MARK: - Editing and deleting a log

    @Test func theEditBodyNamesTheLogAndKeepsThePictures() throws {
        let post = GCWebLog.Post(cacheCode: "GC1ABCD", type: .found, date: Date(), text: "Neuer Text",
                                 usedFavoritePoint: false, imageGUIDs: ["g1", "g2"])
        let data = try GCWebLog.updateLogBody(post, logReference: "GL1TEST")
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let entry = try #require(object["0"] as? [String: Any])
        // the log's own code goes in front here, not the cache's
        #expect(entry["referenceCode"] as? String == "GL1TEST")
        let body = try #require(entry["body"] as? [String: Any])
        #expect(body["images"] as? [String] == ["g1", "g2"])
        #expect(body["logText"] as? String == "Neuer Text")
        #expect(body["trackables"] as? [String] == [])
    }

    @Test func aFreshLogCarriesAnEmptyPictureList() throws {
        let post = GCWebLog.Post(cacheCode: "GC1", type: .note, date: Date(), text: "Hallo")
        let body = try #require(try JSONSerialization.jsonObject(with: GCWebLog.createLogBody(post))
                                as? [String: Any])
        let entry = try #require(body["0"] as? [String: Any])
        let inner = try #require(entry["body"] as? [String: Any])
        #expect(inner["images"] as? [String] == [])
    }

    @Test func theDeleteBodyAlwaysCarriesAReason() throws {
        let given = try GCWebLog.deleteLogBody(logReference: "GL1", reason: "Doppelt geloggt")
        var entry = try #require((try JSONSerialization.jsonObject(with: given) as? [String: Any])?["0"]
                                 as? [String: Any])
        #expect(entry["referenceCode"] as? String == "GL1")
        #expect(entry["reasonText"] as? String == "Doppelt geloggt")

        let empty = try GCWebLog.deleteLogBody(logReference: "GL1", reason: "  ")
        entry = try #require((try JSONSerialization.jsonObject(with: empty) as? [String: Any])?["0"]
                             as? [String: Any])
        #expect(entry["reasonText"] as? String == GCWebLog.defaultDeleteReason)
    }

    @Test func theDeleteOfAPictureUsesRefCodeNotReferenceCode() throws {
        let data = try GCWebLogImage.deleteBody(logReference: "GL1", guid: "abc")
        let entry = try #require((try JSONSerialization.jsonObject(with: data) as? [String: Any])?["0"]
                                 as? [String: Any])
        #expect(entry["refCode"] as? String == "GL1")
        #expect(entry["guid"] as? String == "abc")
        #expect(entry["referenceCode"] == nil)
    }

    @Test func aComplaintAboutTheDeleteIsPassedOn() {
        #expect(throws: GCWebError.logRefused("Not your log")) {
            try GCWebLog.deleted(Data(#"[{"error":{"json":{"message":"Not your log"}}}]"#.utf8))
        }
        // a plain answer is fine - the server says nothing when it worked
        #expect(throws: Never.self) { try GCWebLog.deleted(Data(#"[{"result":{"data":null}}]"#.utf8)) }
        #expect(throws: Never.self) { try GCWebLog.deleted(Data()) }
    }

    // MARK: - The whole way over real HTTP against a test server

    @Test func hangsAPictureOnALogAndSendsItsCaptionAfterwards() async throws {
        let seen = Seen()
        let server = try TinyHTTPServer { request in
            switch request.path {
            case "/account/oauth/token":
                return .init(json: #"{"token_type":"bearer","access_token":"T0K","expires_in":3600}"#)
            case "/api/auth/csrf":
                return .init(json: #"{"csrfToken":"CSRF-1"}"#)
            case "/api/live/v1/logs/GL1TEST/images":
                seen.note("upload", request)
                return .init(json: """
                    {"guid":"abc-123","url":"https://img.geocaching.com/abc-123.jpg",
                     "thumbnailUrl":"https://img.geocaching.com/large/abc-123.jpg","success":true}
                    """)
            case "/api/live/v1/images/GL1TEST/abc-123/replace":
                seen.note("caption", request)
                return .init(json: #"{"url":"https://img.geocaching.com/abc-123.jpg"}"#)
            default:
                return .init(status: 404, json: "nope")
            }
        }
        try await server.start()
        defer { server.stop() }

        let provider = Self.provider(server)
        let uploaded = try await provider.uploadImage(jpeg(128), fileName: "foto.jpg", name: "Der Blick",
                                                      description: "vom Gipfel", to: "GL1TEST")
        #expect(uploaded.guid == "abc-123")
        #expect(uploaded.url == "https://img.geocaching.com/abc-123.jpg")

        let upload = try #require(seen.request("upload"))
        #expect(upload.method == "POST")
        #expect(upload.headers["csrf-token"] == "CSRF-1")
        #expect(upload.headers["content-type"]?.hasPrefix("multipart/form-data; boundary=") == true)
        #expect(upload.headers["cookie"]?.contains("gspkauth=secret") == true)
        let sent = String(decoding: upload.body, as: UTF8.self)
        #expect(sent.contains("name=\"image\""))
        // the caption is a request of its own - c:geo found that sending it with the bytes times out
        #expect(!sent.contains("Der Blick"))

        let caption = try #require(seen.request("caption"))
        #expect(caption.method == "PUT")
        #expect(caption.headers["csrf-token"] == "CSRF-1")
        #expect(String(decoding: caption.body, as: UTF8.self)
                == "name=Der+Blick&description=vom+Gipfel")
    }

    @Test func aPictureWithoutACaptionCostsOnlyOneRequest() async throws {
        let seen = Seen()
        let server = try TinyHTTPServer { request in
            switch request.path {
            case "/account/oauth/token":
                return .init(json: #"{"token_type":"bearer","access_token":"T0K","expires_in":3600}"#)
            case "/api/auth/csrf":
                return .init(json: #"{"csrfToken":"C"}"#)
            case "/api/live/v1/logs/GL1TEST/images":
                return .init(json: #"{"guid":"g","url":"https://img.geocaching.com/g.jpg","success":true}"#)
            default:
                seen.note("extra", request)
                return .init(status: 404, json: "nope")
            }
        }
        try await server.start()
        defer { server.stop() }

        _ = try await Self.provider(server).uploadImage(jpeg(), to: "GL1TEST")
        #expect(seen.request("extra") == nil)
    }

    @Test func aPictureThatIsTooBigNeverLeavesTheApp() async throws {
        let server = try TinyHTTPServer { _ in .init(status: 500, json: "should not be asked") }
        try await server.start()
        defer { server.stop() }
        let provider = Self.provider(server)
        await #expect(throws: GCWebError.logIncomplete("Das Bild ist größer als 5 MB.")) {
            try await provider.uploadImage(jpeg(GCWebLogImage.maxBytes + 1), to: "GL1TEST")
        }
        await #expect(throws: GCWebError.logIncomplete("Das Bild ist leer.")) {
            try await provider.uploadImage(Data(), to: "GL1TEST")
        }
    }

    @Test func aPictureNeedsALogToHangOn() async throws {
        let provider = GCWebProvider(session: GCWebSession(
            store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "secret"))))
        await #expect(throws: GCWebError.logIncomplete("Das Log hat keine Kennung von geocaching.com.")) {
            try await provider.uploadImage(jpeg(), to: "")
        }
        await #expect(throws: GCWebError.logIncomplete("Das Log hat keine Kennung von geocaching.com.")) {
            try await provider.deleteLog("GC1ABCD")
        }
    }

    @Test func editsAndDeletesALogOverTheWire() async throws {
        let seen = Seen()
        let server = try TinyHTTPServer { request in
            switch request.path {
            case "/account/oauth/token":
                return .init(json: #"{"token_type":"bearer","access_token":"T0K","expires_in":3600}"#)
            case "/api/auth/csrf":
                return .init(json: #"{"csrfToken":"C"}"#)
            case "/api/live/v1/trpc/web.logs.updateGeocacheLog":
                seen.note("edit", request)
                return .init(json: #"[{"result":{"data":{"logReferenceCode":"GL1TEST"}}}]"#)
            case "/api/live/v1/trpc/web.logs.deleteGeocacheLog":
                seen.note("delete", request)
                return .init(json: #"[{"result":{"data":null}}]"#)
            default:
                return .init(status: 404, json: "nope")
            }
        }
        try await server.start()
        defer { server.stop() }

        let provider = Self.provider(server)
        let post = GCWebLog.Post(cacheCode: "GC1ABCD", type: .found, date: Date(), text: "Nachgebessert",
                                 imageGUIDs: ["abc-123"])
        let edited = try await provider.editLog(post, logReference: "GL1TEST")
        #expect(edited.referenceCode == "GL1TEST")
        let edit = try #require(seen.request("edit"))
        #expect(edit.query["batch"] == "1")
        #expect(String(decoding: edit.body, as: UTF8.self).contains("abc-123"))

        try await provider.deleteLog("GL1TEST", reason: "Versehen")
        #expect(String(decoding: try #require(seen.request("delete")).body, as: UTF8.self)
                .contains("Versehen"))
    }

    private static func provider(_ server: TinyHTTPServer) -> GCWebProvider {
        GCWebProvider(session: GCWebSession(
            store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "secret")),
            addresses: .init(web: server.baseURL, imageCDN: server.baseURL)))
    }

    /// Keeps the requests the test server saw, so the test can look at them afterwards.
    private final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var requests: [String: TinyHTTPServer.Request] = [:]

        func note(_ name: String, _ request: TinyHTTPServer.Request) {
            lock.withLock { requests[name] = request }
        }

        func request(_ name: String) -> TinyHTTPServer.Request? { lock.withLock { requests[name] } }
    }
}
