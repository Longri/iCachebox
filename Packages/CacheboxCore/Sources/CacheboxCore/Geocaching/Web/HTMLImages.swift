import Foundation

/// The images a cache description points at - the ones a tour offline has to bring along, because the
/// description is HTML and its `<img>` tags would otherwise ask the network every time it is opened.
///
/// Not in Cachebox as a separate step (it has its own "Beschreibungsbilder" download); here the addresses
/// are read straight out of the text and the files are kept like all other cache images
/// (`CacheImageKind.description`). Pure functions, no network.
public enum HTMLImages {
    /// More than this many images in one description are left out: a listing with a hundred pictures is
    /// either a gallery that belongs in the spoilers or an attempt to fill the phone.
    public static let limit = 60

    private static let tag = try! NSRegularExpression(
        pattern: #"<img\b[^>]*?\bsrc\s*=\s*(["'])(.*?)\1"#,
        options: [.caseInsensitive, .dotMatchesLineSeparators])

    /// The addresses of the `<img>` tags in `html` exactly as written, in order, without doubles.
    public static func sources(in html: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        let range = NSRange(html.startIndex..., in: html)
        tag.enumerateMatches(in: html, range: range) { match, _, _ in
            guard let match, let value = Range(match.range(at: 2), in: html) else { return }
            let source = String(html[value])
            if seen.insert(source).inserted { result.append(source) }
        }
        return result
    }

    /// An address as the web view would read it, but only if it is one an image may be fetched from:
    /// absolute or relative to `base`, always `https` (an `http` address is tried as `https`; App
    /// Transport Security would refuse the other anyway), no `data:` and no script addresses.
    public static func resolve(_ source: String, base: URL) -> URL? {
        var text = source.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "&amp;", with: "&")
        guard !text.isEmpty else { return nil }
        if text.hasPrefix("//") { text = "https:" + text }
        guard let url = URL(string: text, relativeTo: base)?.absoluteURL,
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let scheme = parts.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = parts.host, !host.isEmpty else { return nil }
        parts.scheme = "https"
        if scheme == "http", parts.port == 80 { parts.port = nil }
        parts.fragment = nil
        return parts.url
    }

    /// The images of a description, resolved, without doubles and capped at `limit`.
    public static func images(in html: String, base: URL) -> [URL] {
        var seen = Set<String>()
        var result: [URL] = []
        for source in sources(in: html) {
            guard let url = resolve(source, base: base), seen.insert(url.absoluteString).inserted else { continue }
            result.append(url)
            if result.count == limit { break }
        }
        return result
    }

    /// `html` with the `src` of every `<img>` that has a downloaded file pointed at `scheme://<code>/<file>`.
    /// The web view hands that address to its scheme handler, which answers from the image folder. An image
    /// without a file keeps its address and is fetched online, as before.
    public static func offline(_ html: String, images: [CacheImage], base: URL, scheme: String) -> String {
        var files: [String: (code: String, file: String)] = [:]
        for image in images where image.kind == .description {
            if let file = image.fileName { files[image.url] = (image.cacheCode, file) }
        }
        guard !files.isEmpty else { return html }
        var result = ""
        var last = html.startIndex
        let range = NSRange(html.startIndex..., in: html)
        tag.enumerateMatches(in: html, range: range) { match, _, _ in
            guard let match, let value = Range(match.range(at: 2), in: html),
                  let url = resolve(String(html[value]), base: base),
                  let hit = files[url.absoluteString],
                  let code = hit.code.addingPercentEncoding(withAllowedCharacters: .urlHostAllowed),
                  let file = hit.file.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { return }
            result += html[last..<value.lowerBound] + "\(scheme)://\(code)/\(file)"
            last = value.upperBound
        }
        return result + html[last...]
    }
}

extension CacheDatabase {
    /// The base a relative image address in a description is read against.
    public static let imageBase = URL(string: "https://www.geocaching.com/")!

    /// Notes the images the description of a cache points at (short and long text, only as far as they
    /// are HTML) and answers with the files of images that are not in the text any more, so the caller can
    /// delete them. A file already downloaded for an address that is still in the text stays.
    @discardableResult
    public func noteDescriptionImages(cacheCode: String) throws -> [String] {
        guard let cache = try cache(code: cacheCode) else { return [] }
        var html = ""
        if cache.shortDescriptionIsHTML { html += cache.shortDescription + "\n" }
        if cache.longDescriptionIsHTML { html += cache.longDescription }
        let images = HTMLImages.images(in: html, base: Self.imageBase).enumerated().map { index, url in
            CacheImage(id: url.absoluteString, cacheCode: cacheCode, kind: .description,
                       url: url.absoluteString, sortIndex: index)
        }
        return try replaceImages(images, cacheCode: cacheCode, kind: .description)
    }
}
