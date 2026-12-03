import Foundation

/// A colour out of HTML or CSS, in the range 0…1 per channel.
///
/// Not in Cachebox: the Android app shows log texts in a plain `EditTextField` and the official API hands
/// out plain text, so there is nothing to colour. The logs from the web pages carry HTML.
public struct HTMLColor: Equatable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = min(max(red, 0), 1)
        self.green = min(max(green, 0), 1)
        self.blue = min(max(blue, 0), 1)
        self.alpha = min(max(alpha, 0), 1)
    }

    public static let black = HTMLColor(red: 0, green: 0, blue: 0)
    public static let white = HTMLColor(red: 1, green: 1, blue: 1)

    /// Relative luminance as WCAG 2.1 defines it: 0 is black, 1 is white.
    public var luminance: Double {
        func channel(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
    }

    /// Contrast ratio between two colours (WCAG 2.1), 1 = the same, 21 = black on white.
    public func contrast(to other: HTMLColor) -> Double {
        let mine = luminance, theirs = other.luminance
        return (max(mine, theirs) + 0.05) / (min(mine, theirs) + 0.05)
    }

    /// This colour moved `amount` (0…1) towards another one; the alpha stays.
    public func mixed(with other: HTMLColor, _ amount: Double) -> HTMLColor {
        let part = min(max(amount, 0), 1)
        return HTMLColor(red: red + (other.red - red) * part,
                         green: green + (other.green - green) * part,
                         blue: blue + (other.blue - blue) * part,
                         alpha: alpha)
    }

    /// The same colour, moved towards white or black until it stands out from the background it is drawn on.
    ///
    /// A log written in black on geocaching.com's white page would be invisible in the dark mode of the app,
    /// and a pale yellow is unreadable on a white one. The hue stays, only the brightness gives way - and only
    /// as far as it must.
    public func readable(on background: HTMLColor, minimumContrast: Double = 3.5) -> HTMLColor {
        guard alpha > 0, contrast(to: background) < minimumContrast else { return self }
        let target: HTMLColor = background.luminance < 0.5 ? .white : .black
        var result = self
        for step in 1...20 {
            result = mixed(with: target, Double(step) / 20)
            if result.contrast(to: background) >= minimumContrast { break }
        }
        return result
    }

    /// Reads `#rgb`, `#rrggbb`, `#rrggbbaa`, `rgb(…)`, `rgba(…)` and the usual CSS colour names.
    public init?(css text: String) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty, value != "inherit", value != "initial", value != "currentcolor" else { return nil }
        if value == "transparent" {
            self.init(red: 0, green: 0, blue: 0, alpha: 0)
            return
        }
        if value.hasPrefix("#") {
            guard let color = HTMLColor(hex: String(value.dropFirst())) else { return nil }
            self = color
            return
        }
        if value.hasPrefix("rgb") {
            guard let open = value.firstIndex(of: "("), let close = value.lastIndex(of: ")"), open < close else { return nil }
            let numbers = value[value.index(after: open)..<close]
                .split(whereSeparator: { $0 == "," || $0 == " " || $0 == "/" })
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard numbers.count >= 3 else { return nil }
            func channel(_ text: String) -> Double? {
                if text.hasSuffix("%") { return Double(text.dropLast()).map { $0 / 100 } }
                return Double(text).map { $0 / 255 }
            }
            guard let red = channel(numbers[0]), let green = channel(numbers[1]), let blue = channel(numbers[2])
            else { return nil }
            var alpha = 1.0
            if numbers.count > 3 {
                let text = numbers[3]
                alpha = text.hasSuffix("%") ? (Double(text.dropLast()) ?? 100) / 100 : (Double(text) ?? 1)
            }
            self.init(red: red, green: green, blue: blue, alpha: alpha)
            return
        }
        guard let hex = HTMLColor.names[value], let color = HTMLColor(hex: hex) else { return nil }
        self = color
    }

    private init?(hex: String) {
        let digits = Array(hex)
        func value(_ characters: [Character]) -> Double? {
            guard let number = UInt32(String(characters), radix: 16) else { return nil }
            return Double(number) / 255
        }
        switch digits.count {
        case 3, 4:
            let doubled = digits.map { [$0, $0] }
            guard let red = value(doubled[0]), let green = value(doubled[1]), let blue = value(doubled[2])
            else { return nil }
            let alpha = digits.count == 4 ? (value(doubled[3]) ?? 1) : 1
            self.init(red: red, green: green, blue: blue, alpha: alpha)
        case 6, 8:
            guard let red = value(Array(digits[0..<2])), let green = value(Array(digits[2..<4])),
                  let blue = value(Array(digits[4..<6])) else { return nil }
            let alpha = digits.count == 8 ? (value(Array(digits[6..<8])) ?? 1) : 1
            self.init(red: red, green: green, blue: blue, alpha: alpha)
        default:
            return nil
        }
    }

    /// The CSS colour names that turn up in log texts; the rest of the 148 would only add weight.
    static let names: [String: String] = [
        "aqua": "00ffff", "beige": "f5f5dc", "black": "000000", "blue": "0000ff", "brown": "a52a2a",
        "chocolate": "d2691e", "crimson": "dc143c", "cyan": "00ffff", "darkblue": "00008b",
        "darkcyan": "008b8b", "darkgray": "a9a9a9", "darkgreen": "006400", "darkgrey": "a9a9a9",
        "darkmagenta": "8b008b", "darkorange": "ff8c00", "darkred": "8b0000", "darkviolet": "9400d3",
        "deeppink": "ff1493", "dimgray": "696969", "dodgerblue": "1e90ff", "firebrick": "b22222",
        "forestgreen": "228b22", "fuchsia": "ff00ff", "gold": "ffd700", "gray": "808080",
        "green": "008000", "greenyellow": "adff2f", "grey": "808080", "hotpink": "ff69b4",
        "indigo": "4b0082", "ivory": "fffff0", "khaki": "f0e68c", "lavender": "e6e6fa",
        "lightblue": "add8e6", "lightgray": "d3d3d3", "lightgreen": "90ee90", "lightgrey": "d3d3d3",
        "lime": "00ff00", "limegreen": "32cd32", "magenta": "ff00ff", "maroon": "800000",
        "midnightblue": "191970", "navy": "000080", "olive": "808000", "orange": "ffa500",
        "orangered": "ff4500", "pink": "ffc0cb", "plum": "dda0dd", "purple": "800080",
        "red": "ff0000", "royalblue": "4169e1", "salmon": "fa8072", "seagreen": "2e8b57",
        "sienna": "a0522d", "silver": "c0c0c0", "skyblue": "87ceeb", "steelblue": "4682b4",
        "tan": "d2b48c", "teal": "008080", "tomato": "ff6347", "turquoise": "40e0d0",
        "violet": "ee82ee", "white": "ffffff", "yellow": "ffff00", "yellowgreen": "9acd32",
    ]
}

// MARK: - Runs and blocks

/// How a piece of text is drawn.
public struct HTMLStyle: Equatable, Hashable, Sendable {
    public var bold = false
    public var italic = false
    public var underline = false
    public var strikethrough = false
    public var monospaced = false
    /// Factor on the normal font size, 1 = unchanged.
    public var size: Double = 1
    public var color: HTMLColor?
    public var background: HTMLColor?
    /// The address of the link this text sits in.
    public var link: String?

    public init() {}
}

/// A piece of text with one style.
public struct HTMLRun: Equatable, Sendable {
    public var text: String
    public var style: HTMLStyle

    public init(_ text: String, style: HTMLStyle = HTMLStyle()) {
        self.text = text
        self.style = style
    }
}

/// One paragraph, heading, list item, quote or rule.
public struct HTMLBlock: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case paragraph
        case heading(Int)
        /// A list item; the marker is the bullet or the number in front of it.
        case item(marker: String)
        case quote
        /// `<pre>`: whitespace is kept as it is.
        case preformatted
        /// `<hr>`: a line, without text.
        case rule
    }

    public var kind: Kind = .paragraph
    /// How deep the block is nested in lists and quotes.
    public var indent: Int = 0
    public var runs: [HTMLRun] = []

    public init(kind: Kind = .paragraph, indent: Int = 0, runs: [HTMLRun] = []) {
        self.kind = kind
        self.indent = indent
        self.runs = runs
    }

    /// The text of the whole block, without any style.
    public var text: String { runs.map(\.text).joined() }
}

// MARK: - Reader

/// Turns the HTML of a log text into blocks of styled text.
///
/// Not a port: Cachebox shows log texts as plain text, because the official API hands them out that way. The
/// logs iCacheBox reads from the web pages are HTML, as the browser gets them - `<p>`, `<br>`, `<b>`, colours
/// from `<font>` or `style="…"`, links, lists. A web view per log would be far too heavy for a list of 35, so
/// the tags are read here and the app draws them itself (`RichTextView`).
///
/// Written to survive the HTML people really write: unbalanced tags are closed by the next block, an unknown
/// tag is ignored, and text that carries no markup at all comes back untouched, line breaks and all.
public enum HTMLText {
    /// The blocks of a text. Text without markup becomes a single paragraph, exactly as it came in.
    public static func blocks(_ html: String) -> [HTMLBlock] {
        guard looksLikeMarkup(html) else {
            let text = html.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? [] : [HTMLBlock(runs: [HTMLRun(text)])]
        }
        var reader = Reader(html)
        return reader.read()
    }

    /// Whether a text carries tags or entities at all. A `<` on its own ("5 < 6", "<3") is not markup.
    public static func looksLikeMarkup(_ text: String) -> Bool {
        if text.contains("<"),
           text.range(of: "<\\s*/?[a-zA-Z][a-zA-Z0-9]*(\\s[^<>]*)?/?>", options: .regularExpression) != nil {
            return true
        }
        return text.contains("&")
            && text.range(of: "&(#[0-9]{1,6}|#x[0-9a-fA-F]{1,6}|[a-zA-Z]{2,10});", options: .regularExpression) != nil
    }

    /// The text without any markup, in one piece (for search, sharing and the one-line previews).
    public static func plain(_ html: String) -> String {
        blocks(html).map(\.text).joined(separator: "\n")
    }
}

/// The reader itself: one pass over the characters, a stack for the styles.
private struct Reader {
    private let characters: [Character]
    /// True when the text has no block tags at all; then its own line breaks are the paragraphs (someone wrote
    /// plain text and only put a `<b>` in it). With `<p>` or `<br>` in the text, HTML rules apply and a line
    /// break in the source is just whitespace.
    private let keepsLineBreaks: Bool
    private var index = 0

    private var blocks: [HTMLBlock] = []
    private var current = HTMLBlock()
    private var style = HTMLStyle()
    private var stack: [(tag: String, style: HTMLStyle)] = []
    private var lists: [(ordered: Bool, count: Int)] = []
    private var indent = 0
    private var quotes = 0
    private var preformatted = 0
    private var skipUntil: String?

    init(_ html: String) {
        characters = Array(html)
        keepsLineBreaks = html.range(of: "<\\s*/?(p|div|br|li|ul|ol|table|tr|td|th|h[1-6]|pre|blockquote)\\b",
                                     options: [.regularExpression, .caseInsensitive]) == nil
    }

    static let voidTags: Set<String> = ["br", "hr", "img", "input", "meta", "link", "area", "base", "col", "wbr"]
    static let blockTags: Set<String> = ["p", "div", "tr", "table", "tbody", "thead", "center", "section",
                                         "article", "aside", "nav", "main", "header", "footer", "form",
                                         "figure", "figcaption", "dl", "dt", "dd", "address", "fieldset"]
    static let hiddenTags: Set<String> = ["script", "style", "head", "noscript", "select", "option", "iframe"]

    mutating func read() -> [HTMLBlock] {
        while index < characters.count {
            if characters[index] == "<" {
                switch readTag() {
                case .tag(let tag): handle(tag)
                case .skipped: break
                case .literal: appendText("<")
                }
            } else {
                readText()
            }
        }
        flush()
        return blocks
    }

    // MARK: Scanner

    private enum Scanned {
        case tag(Tag)
        case skipped
        case literal
    }

    private struct Tag {
        var name: String
        var attributes: [String: String] = [:]
        var isClose = false
        var isSelfClosing = false
    }

    /// Reads one tag at the current `<`. A comment or a declaration is swallowed, a stray `<` stays text.
    private mutating func readTag() -> Scanned {
        let start = index
        if match("<!--") {
            index = find("-->", from: index) ?? characters.count
            return .skipped
        }
        if match("<!") || match("<?") {
            index = (find(">", from: index) ?? characters.count - 1) + 1
            return .skipped
        }
        var position = start + 1
        var isClose = false
        if position < characters.count, characters[position] == "/" {
            isClose = true
            position += 1
        }
        guard position < characters.count, characters[position].isLetter else {
            index = start + 1
            return .literal
        }
        var name = ""
        while position < characters.count, characters[position].isLetter || characters[position].isNumber {
            name.append(characters[position])
            position += 1
        }
        var tag = Tag(name: name.lowercased(), isClose: isClose)
        // attributes
        while position < characters.count, characters[position] != ">" {
            while position < characters.count, characters[position].isWhitespace { position += 1 }
            if position < characters.count, characters[position] == "/" {
                tag.isSelfClosing = true
                position += 1
                continue
            }
            guard position < characters.count, characters[position] != ">" else { break }
            var key = ""
            while position < characters.count, !characters[position].isWhitespace,
                  characters[position] != "=", characters[position] != ">" {
                key.append(characters[position])
                position += 1
            }
            while position < characters.count, characters[position].isWhitespace { position += 1 }
            var value = ""
            if position < characters.count, characters[position] == "=" {
                position += 1
                while position < characters.count, characters[position].isWhitespace { position += 1 }
                if position < characters.count, characters[position] == "\"" || characters[position] == "'" {
                    let quote = characters[position]
                    position += 1
                    while position < characters.count, characters[position] != quote {
                        value.append(characters[position])
                        position += 1
                    }
                    position += 1
                } else {
                    while position < characters.count, !characters[position].isWhitespace, characters[position] != ">" {
                        value.append(characters[position])
                        position += 1
                    }
                }
            }
            if !key.isEmpty { tag.attributes[key.lowercased()] = HTMLText.decodeEntities(value) }
        }
        index = min(position + 1, characters.count)
        return .tag(tag)
    }

    private mutating func readText() {
        var text = ""
        while index < characters.count, characters[index] != "<" {
            text.append(characters[index])
            index += 1
        }
        appendText(HTMLText.decodeEntities(text))
    }

    private func match(_ text: String) -> Bool {
        let needle = Array(text)
        guard index + needle.count <= characters.count else { return false }
        return Array(characters[index..<(index + needle.count)]) == needle
    }

    private func find(_ text: String, from position: Int) -> Int? {
        let needle = Array(text)
        guard !needle.isEmpty, characters.count >= needle.count else { return nil }
        var start = position
        while start + needle.count <= characters.count {
            if Array(characters[start..<(start + needle.count)]) == needle { return start + needle.count }
            start += 1
        }
        return nil
    }

    // MARK: Text

    private mutating func appendText(_ text: String) {
        guard !text.isEmpty, skipUntil == nil else { return }
        var value = text
        if preformatted == 0 {
            value = collapse(value)
            // no whitespace at the start of a block or right after a line break
            while value.first == " ", lastCharacter == nil || lastCharacter == "\n" { value.removeFirst() }
        }
        guard !value.isEmpty else { return }
        append(HTMLRun(value, style: style))
    }

    private mutating func append(_ run: HTMLRun) {
        if let last = current.runs.last, last.style == run.style {
            current.runs[current.runs.count - 1].text += run.text
        } else {
            current.runs.append(run)
        }
    }

    private var lastCharacter: Character? {
        current.runs.last(where: { !$0.text.isEmpty })?.text.last
    }

    /// What HTML counts as whitespace. A non-breaking space is none of it: `&nbsp;` is a character the
    /// writer put there on purpose.
    static func isSpace(_ character: Character) -> Bool {
        character == " " || character == "\t" || character == "\n" || character == "\r"
            || character == "\u{000B}" || character == "\u{000C}"
    }

    /// Every run of whitespace becomes one space - or one line break where the text brought its own.
    private func collapse(_ text: String) -> String {
        var result = ""
        var whitespace = false
        var newline = false
        for character in text {
            if Reader.isSpace(character) {
                whitespace = true
                if character == "\n" || character == "\r" { newline = true }
            } else {
                if whitespace { result.append(keepsLineBreaks && newline ? "\n" : " ") }
                whitespace = false
                newline = false
                result.append(character)
            }
        }
        if whitespace { result.append(keepsLineBreaks && newline ? "\n" : " ") }
        return result
    }

    // MARK: Blocks

    private mutating func flush() {
        trim()
        current.runs.removeAll { $0.text.isEmpty }
        if !current.runs.isEmpty { blocks.append(current) }
        current = HTMLBlock(kind: quotes > 0 ? .quote : .paragraph, indent: indent)
    }

    private mutating func trim() {
        let onlyBreaks = current.kind == .preformatted
        func isTrimmable(_ character: Character) -> Bool {
            onlyBreaks ? (character == "\n" || character == "\r") : Reader.isSpace(character)
        }
        while let first = current.runs.first {
            var text = first.text
            while let character = text.first, isTrimmable(character) { text.removeFirst() }
            current.runs[0].text = text
            if text.isEmpty, current.runs.count > 1 { current.runs.removeFirst() } else { break }
        }
        while let last = current.runs.last {
            var text = last.text
            while let character = text.last, isTrimmable(character) { text.removeLast() }
            current.runs[current.runs.count - 1].text = text
            if text.isEmpty, current.runs.count > 1 { current.runs.removeLast() } else { break }
        }
    }

    // MARK: Tags

    private mutating func handle(_ tag: Tag) {
        if let open = skipUntil {
            if tag.isClose, tag.name == open { skipUntil = nil }
            return
        }
        if Reader.hiddenTags.contains(tag.name) {
            if !tag.isClose, !tag.isSelfClosing { skipUntil = tag.name }
            return
        }
        if tag.isClose {
            close(tag.name)
        } else {
            open(tag)
        }
    }

    private mutating func open(_ tag: Tag) {
        var next = style
        apply(tag, to: &next)
        if !Reader.voidTags.contains(tag.name), !tag.isSelfClosing { stack.append((tag.name, style)) }

        switch tag.name {
        case "br":
            if preformatted == 0, lastCharacter == " " { trimTrailingSpace() }
            append(HTMLRun("\n", style: next))
        case "hr":
            flush()
            blocks.append(HTMLBlock(kind: .rule, indent: indent))
        case "ul", "ol":
            flush()
            lists.append((tag.name == "ol", 0))
            indent += 1
            current.indent = indent
        case "li":
            flush()
            var marker = "•"
            if !lists.isEmpty {
                lists[lists.count - 1].count += 1
                if lists[lists.count - 1].ordered { marker = "\(lists[lists.count - 1].count)." }
            }
            current = HTMLBlock(kind: .item(marker: marker), indent: max(indent, 1))
        case "blockquote":
            flush()
            quotes += 1
            indent += 1
            current = HTMLBlock(kind: .quote, indent: indent)
        case "h1", "h2", "h3", "h4", "h5", "h6":
            flush()
            current.kind = .heading(Int(String(tag.name.dropFirst())) ?? 1)
        case "pre":
            flush()
            preformatted += 1
            current.kind = .preformatted
        case "img":
            let source = tag.attributes["src"] ?? ""
            let alt = (tag.attributes["alt"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !source.isEmpty || !alt.isEmpty {
                var imageStyle = next
                if imageStyle.link == nil, !source.isEmpty { imageStyle.link = Reader.absolute(source) }
                if !current.runs.isEmpty, lastCharacter != " ", lastCharacter != "\n" {
                    append(HTMLRun(" ", style: style))
                }
                append(HTMLRun(alt.isEmpty ? "Bild" : alt, style: imageStyle))
            }
        case "td", "th":
            if !current.runs.isEmpty, lastCharacter != " ", lastCharacter != "\n" { append(HTMLRun("  ", style: next)) }
        case _ where Reader.blockTags.contains(tag.name):
            flush()
        default:
            break
        }
        style = next
    }

    private mutating func close(_ name: String) {
        switch name {
        case "ul", "ol":
            flush()
            if !lists.isEmpty { lists.removeLast() }
            indent = max(0, indent - 1)
            current.indent = indent
        case "blockquote":
            flush()
            quotes = max(0, quotes - 1)
            indent = max(0, indent - 1)
            current = HTMLBlock(kind: quotes > 0 ? .quote : .paragraph, indent: indent)
        case "pre":
            flush()
            preformatted = max(0, preformatted - 1)
        case "li", "h1", "h2", "h3", "h4", "h5", "h6":
            flush()
        case _ where Reader.blockTags.contains(name):
            flush()
        default:
            break
        }
        if let position = stack.lastIndex(where: { $0.tag == name }) {
            style = stack[position].style
            stack.removeSubrange(position...)
        }
    }

    private mutating func trimTrailingSpace() {
        guard var text = current.runs.last?.text, text.last == " " else { return }
        text.removeLast()
        current.runs[current.runs.count - 1].text = text
    }

    /// What a tag does to the style - its own meaning first, its `style` attribute on top.
    private func apply(_ tag: Tag, to style: inout HTMLStyle) {
        switch tag.name {
        case "b", "strong": style.bold = true
        case "i", "em", "cite", "dfn", "var": style.italic = true
        case "u", "ins": style.underline = true
        case "s", "strike", "del": style.strikethrough = true
        case "code", "tt", "kbd", "samp", "pre": style.monospaced = true
        case "small": style.size *= 0.85
        case "big": style.size *= 1.2
        case "sub", "sup": style.size *= 0.75
        case "mark": style.background = HTMLColor(css: "yellow")
        case "h1": style.bold = true; style.size *= 1.5
        case "h2": style.bold = true; style.size *= 1.35
        case "h3": style.bold = true; style.size *= 1.2
        case "h4", "h5", "h6": style.bold = true
        case "a":
            if let href = tag.attributes["href"]?.trimmingCharacters(in: .whitespaces), !href.isEmpty,
               !href.hasPrefix("#") {
                style.link = Reader.absolute(href)
            }
        case "font":
            if let color = tag.attributes["color"].flatMap({ HTMLColor(css: $0) }) { style.color = color }
            if let size = tag.attributes["size"] { style.size = Reader.fontSize(size, relativeTo: style.size) }
            if let face = tag.attributes["face"]?.lowercased(),
               face.contains("mono") || face.contains("courier") { style.monospaced = true }
        default:
            break
        }
        if let css = tag.attributes["style"] { Reader.applyCSS(css, to: &style) }
        style.size = min(max(style.size, 0.5), 3)
    }

    /// The declarations of a `style` attribute that matter for text.
    static func applyCSS(_ css: String, to style: inout HTMLStyle) {
        for declaration in css.split(separator: ";") {
            let parts = declaration.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let name = parts[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let value = parts[1].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            switch name {
            case "color":
                if let color = HTMLColor(css: value) { style.color = color }
            case "background-color", "background":
                if let color = HTMLColor(css: value) { style.background = color }
            case "font-weight":
                if value == "normal" || value == "lighter" {
                    style.bold = false
                } else if value == "bold" || value == "bolder" || (Int(value) ?? 0) >= 600 {
                    style.bold = true
                }
            case "font-style":
                style.italic = value == "italic" || value == "oblique"
            case "text-decoration", "text-decoration-line":
                if value.contains("underline") { style.underline = true }
                if value.contains("line-through") { style.strikethrough = true }
                if value == "none" { style.underline = false; style.strikethrough = false }
            case "font-size":
                style.size = cssSize(value, relativeTo: style.size)
            case "font-family":
                if value.contains("mono") || value.contains("courier") { style.monospaced = true }
            default:
                break
            }
        }
    }

    /// A CSS size as a factor on the normal font size: `px`/`pt` absolute, `em`/`%` on what is there.
    static func cssSize(_ value: String, relativeTo base: Double) -> Double {
        func number(dropping suffix: String) -> Double? {
            guard value.hasSuffix(suffix) else { return nil }
            return Double(value.dropLast(suffix.count).trimmingCharacters(in: .whitespaces))
        }
        if let percent = number(dropping: "%") { return base * percent / 100 }
        if let em = number(dropping: "rem") ?? number(dropping: "em") { return base * em }
        if let pixels = number(dropping: "px") { return pixels / 16 }
        if let points = number(dropping: "pt") { return points / 12 }
        switch value {
        case "xx-small": return 0.6
        case "x-small": return 0.75
        case "small": return 0.85
        case "medium": return 1
        case "large": return 1.2
        case "x-large": return 1.5
        case "xx-large": return 2
        case "smaller": return base * 0.85
        case "larger": return base * 1.2
        default: return base
        }
    }

    /// `<font size="…">`: 1…7 as HTML means them, `+1`/`-1` relative to what is there.
    static func fontSize(_ value: String, relativeTo base: Double) -> Double {
        let text = value.trimmingCharacters(in: .whitespaces)
        let steps = [1: 0.65, 2: 0.82, 3: 1.0, 4: 1.15, 5: 1.5, 6: 2.0, 7: 2.5]
        if text.hasPrefix("+") || text.hasPrefix("-") {
            guard let delta = Int(text) else { return base }
            return base * pow(1.2, Double(delta))
        }
        guard let step = Int(text) else { return base }
        return steps[min(max(step, 1), 7)] ?? 1
    }

    /// Links in a log are often relative to geocaching.com.
    static func absolute(_ href: String) -> String {
        let text = href.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.contains("://") || text.hasPrefix("mailto:") || text.hasPrefix("tel:") { return text }
        if text.hasPrefix("//") { return "https:" + text }
        if text.hasPrefix("/") { return "https://www.geocaching.com" + text }
        return "https://www.geocaching.com/" + text
    }
}

// MARK: - Entities

extension HTMLText {
    /// Named and numeric entities become the characters they mean.
    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = ""
        var rest = Substring(text)
        while let start = rest.firstIndex(of: "&") {
            result += rest[rest.startIndex..<start]
            rest = rest[start...]
            guard let end = rest.prefix(12).firstIndex(of: ";") else {
                result.append("&")
                rest = rest.dropFirst()
                continue
            }
            let name = String(rest[rest.index(after: rest.startIndex)..<end])
            if let character = character(forEntity: name) {
                result += character
                rest = rest[rest.index(after: end)...]
            } else {
                result.append("&")
                rest = rest.dropFirst()
            }
        }
        result += rest
        return result
    }

    private static func character(forEntity name: String) -> String? {
        if name.hasPrefix("#") {
            let digits = name.dropFirst()
            let value: UInt32?
            if digits.hasPrefix("x") || digits.hasPrefix("X") {
                value = UInt32(digits.dropFirst(), radix: 16)
            } else {
                value = UInt32(digits)
            }
            guard let value, let scalar = Unicode.Scalar(value) else { return nil }
            return String(Character(scalar))
        }
        return entities[name]
    }

    /// The named entities that turn up in log texts.
    static let entities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}",
        "ndash": "–", "mdash": "—", "hellip": "…", "bull": "•", "middot": "·", "deg": "°",
        "laquo": "«", "raquo": "»", "bdquo": "„", "ldquo": "“", "rdquo": "”", "lsquo": "‘",
        "rsquo": "’", "sbquo": "‚", "copy": "©", "reg": "®", "trade": "™", "euro": "€",
        "pound": "£", "yen": "¥", "cent": "¢", "sect": "§", "para": "¶", "dagger": "†",
        "times": "×", "divide": "÷", "plusmn": "±", "frac12": "½", "frac14": "¼", "frac34": "¾",
        "sup1": "¹", "sup2": "²", "sup3": "³", "micro": "µ", "permil": "‰", "infin": "∞",
        "ne": "≠", "le": "≤", "ge": "≥", "larr": "←", "rarr": "→", "uarr": "↑", "darr": "↓",
        "harr": "↔", "auml": "ä", "Auml": "Ä", "ouml": "ö", "Ouml": "Ö", "uuml": "ü",
        "Uuml": "Ü", "szlig": "ß", "agrave": "à", "Agrave": "À", "aacute": "á", "Aacute": "Á",
        "acirc": "â", "Acirc": "Â", "atilde": "ã", "Atilde": "Ã", "aring": "å", "Aring": "Å",
        "aelig": "æ", "AElig": "Æ", "ccedil": "ç", "Ccedil": "Ç", "egrave": "è", "Egrave": "È",
        "eacute": "é", "Eacute": "É", "ecirc": "ê", "Ecirc": "Ê", "euml": "ë", "Euml": "Ë",
        "igrave": "ì", "iacute": "í", "icirc": "î", "iuml": "ï", "ntilde": "ñ", "Ntilde": "Ñ",
        "ograve": "ò", "oacute": "ó", "ocirc": "ô", "otilde": "õ", "oslash": "ø", "Oslash": "Ø",
        "ugrave": "ù", "uacute": "ú", "ucirc": "û", "yacute": "ý", "yuml": "ÿ", "thorn": "þ",
        "eth": "ð", "iexcl": "¡", "iquest": "¿", "shy": "\u{00AD}", "ensp": " ", "emsp": " ",
        "thinsp": "\u{2009}", "zwnj": "\u{200C}", "zwj": "\u{200D}", "star": "★", "hearts": "♥",
        "spades": "♠", "clubs": "♣", "diams": "♦", "check": "✓", "smiley": "☺",
    ]
}
