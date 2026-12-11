import Foundation

// Hanging a picture on a posted log, over the pages the website itself uses.
//
// Cachebox sends the picture with the official API (`GroundspeakAPI.uploadImage`: the bytes base64-encoded
// inside the JSON of `POST /v1/geocachelogs/<GL…>/images`). Without a key that way is shut, so these are
// the addresses the website's own log page talks to, as they stand in c:geo (Apache-2.0,
// github.com/cgeo/cgeo, GCLogAPI.java, read on 11.12.2026 at commit 6743fb9). No code was copied.
//
// The way through, as c:geo walks it:
//
//   1. the log itself first - the picture is hung on its `GL…` code, so there has to be one
//   2. `POST /api/live/v1/logs/<GL…>/images`, header `CSRF-Token`, multipart with one part `image`
//      → {"guid":"…","url":"https://img.geocaching.com/….jpg","thumbnailUrl":"…","success":true}
//   3. only if there is a title or a text:
//      `PUT /api/live/v1/images/<GL…>/<guid>/replace`, form fields `name` and `description`
//
// Step 3 is a second request on purpose, not a part of step 2: c:geo notes that sending name and
// description together with the bytes makes the server time out. The guid of step 2 is also what goes into
// the `images` array of a log when it is edited later (`GCWebLog.createLogBody`).
//
// Deliberately different from c:geo: the part is labelled with the type the file really has, not
// `image/jpeg` for everything. c:geo hard-codes jpeg whatever it sends; a PNG announced as a JPEG is a
// small lie that a server is free to act on.

public enum GCWebLogImage {
    /// What geocaching.com made of the picture.
    public struct Uploaded: Equatable, Sendable {
        /// The picture's own name on geocaching.com; it goes into the `images` array of a log.
        public var guid: String
        /// Where the picture lies.
        public var url: String
        public var thumbnailURL: String

        public init(guid: String, url: String, thumbnailURL: String = "") {
            self.guid = guid
            self.url = url
            self.thumbnailURL = thumbnailURL
        }
    }

    /// The largest picture that goes out. geocaching.com itself takes a good deal more, but a 12-megapixel
    /// photo over a phone connection in the woods is a minute of waiting for nothing - the website shows
    /// log pictures at 1024 px wide.
    public static let maxPixels = 1600
    /// What the JPEG is written with when the app has to recompress.
    public static let jpegQuality = 0.8
    /// A picture bigger than this is refused rather than sent (geocaching.com's own limit is 5 MB).
    public static let maxBytes = 5 * 1024 * 1024

    // MARK: - Addresses

    /// Where the bytes go: the log's own address.
    public static func uploadURL(logReference: String, web: URL) -> URL {
        web.appending(path: "/api/live/v1/logs/\(logReference)/images")
    }

    /// Where title and text go afterwards.
    public static func replaceURL(logReference: String, guid: String, web: URL) -> URL {
        web.appending(path: "/api/live/v1/images/\(logReference)/\(guid)/replace")
    }

    /// Taking a picture off a log again. Note the key: this one says `refCode`, not `referenceCode`
    /// like every other tRPC call.
    public static func deleteURL(web: URL) -> URL {
        web.appending(path: "/api/live/v1/trpc/web.images.delete")
            .appending(queryItems: [URLQueryItem(name: "batch", value: "1")])
    }

    // MARK: - Building the requests

    /// A boundary that cannot turn up inside a JPEG by accident.
    public static func boundary() -> String {
        "----iCacheBox\(UUID().uuidString.replacingOccurrences(of: "-", with: ""))"
    }

    public static func contentType(boundary: String) -> String {
        "multipart/form-data; boundary=\(boundary)"
    }

    /// The body of the upload: one part, called `image`, with the bytes in it.
    ///
    /// `fileName` is only what the server writes in its log; the picture is known by its guid afterwards.
    public static func multipartBody(_ data: Data, fileName: String, mimeType: String = "image/jpeg",
                                     boundary: String) -> Data {
        var body = Data()
        func add(_ text: String) { body.append(Data(text.utf8)) }
        add("--\(boundary)\r\n")
        add("Content-Disposition: form-data; name=\"image\"; filename=\"\(safe(fileName))\"\r\n")
        add("Content-Type: \(mimeType)\r\n\r\n")
        body.append(data)
        add("\r\n--\(boundary)--\r\n")
        return body
    }

    /// Title and text of a picture, form-encoded as the website sends them. A field that is empty is left
    /// out, like c:geo does - an empty `name` would wipe the title the server already has.
    public static func captionBody(name: String, description: String) -> Data? {
        var fields: [(String, String)] = []
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = description.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { fields.append(("name", title)) }
        if !text.isEmpty { fields.append(("description", text)) }
        guard !fields.isEmpty else { return nil }
        let encoded = fields.map { "\(formEncode($0.0))=\(formEncode($0.1))" }.joined(separator: "&")
        return Data(encoded.utf8)
    }

    public static let captionContentType = "application/x-www-form-urlencoded; charset=utf-8"

    /// The body of the delete request. Its keys are the ones the server wants, `refCode` included.
    public static func deleteBody(logReference: String, guid: String) throws -> Data {
        let entry: [String: Any] = ["refCode": logReference, "guid": guid]
        return try JSONSerialization.data(withJSONObject: ["0": entry],
                                          options: [.sortedKeys, .withoutEscapingSlashes])
    }

    // MARK: - Reading the answer

    /// The guid and the address out of the upload answer, or what went wrong.
    public static func uploaded(_ data: Data) throws -> Uploaded {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GCWebError.parserChanged("Antwort auf das Bild ist kein JSON")
        }
        if let success = object["success"] as? Bool, !success {
            throw GCWebError.logRefused(message(in: object) ?? "Das Bild wurde nicht angenommen.")
        }
        guard let guid = object["guid"] as? String, !guid.isEmpty,
              let url = object["url"] as? String, !url.isEmpty else {
            if let text = message(in: object) { throw GCWebError.logRefused(text) }
            throw GCWebError.parserChanged("Antwort auf das Bild ohne guid")
        }
        return Uploaded(guid: guid, url: url,
                        thumbnailURL: object["thumbnailUrl"] as? String ?? "")
    }

    private static func message(in object: [String: Any]) -> String? {
        for key in ["message", "error", "errorMessage"] {
            if let text = object[key] as? String, !text.isEmpty { return text }
        }
        return nil
    }

    // MARK: - What the file is

    /// The MIME type that goes on the part, read from the first bytes rather than from the file name:
    /// the name comes from the device, the bytes are what the server gets.
    public static func mimeType(of data: Data) -> String {
        let head = [UInt8](data.prefix(12))
        if head.starts(with: [0xFF, 0xD8, 0xFF]) { return "image/jpeg" }
        if head.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "image/png" }
        if head.starts(with: [0x47, 0x49, 0x46]) { return "image/gif" }
        if head.count >= 12, head.starts(with: [0x52, 0x49, 0x46, 0x46]),
           Array(head[8..<12]) == [0x57, 0x45, 0x42, 0x50] { return "image/webp" }
        if head.count >= 12, Array(head[4..<8]) == [0x66, 0x74, 0x79, 0x70] { return "image/heic" }
        return "application/octet-stream"
    }

    /// The endings geocaching.com serves, so that nothing odd lands in a file name.
    public static func ending(for mimeType: String) -> String {
        switch mimeType {
        case "image/png": "png"
        case "image/gif": "gif"
        case "image/webp": "webp"
        case "image/heic": "heic"
        default: "jpg"
        }
    }

    /// A file name with nothing in it that could mean a path.
    static func safe(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let cleaned = String(name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
        return cleaned.isEmpty ? "bild.jpg" : String(cleaned.prefix(80))
    }

    /// Form encoding as the server reads it: a space is `+`, everything outside the unreserved set is
    /// percent-escaped (`URLComponents` would leave `&` and `+` standing).
    static func formEncode(_ text: String) -> String {
        var out = ""
        for byte in Array(text.utf8) {
            let scalar = UnicodeScalar(byte)
            if (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x61 && byte <= 0x7A)
                || (byte >= 0x30 && byte <= 0x39) || scalar == "-" || scalar == "_" || scalar == "."
                || scalar == "~" {
                out.unicodeScalars.append(scalar)
            } else if scalar == " " {
                out.append("+")
            } else {
                out += String(format: "%%%02X", byte)
            }
        }
        return out
    }
}
