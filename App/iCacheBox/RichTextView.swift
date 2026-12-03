import CacheboxCore
import SwiftUI

/// Shows a text that may carry HTML: the logs from geocaching.com come as the browser gets them
/// (`<p>`, `<br>`, `<b>`, colours from `<font>` or `style="…"`, links, lists), a log from a GPX file is
/// usually plain. `HTMLText` in CacheboxCore reads the tags, this view draws them.
///
/// Not in Cachebox: there the logs come from the official API as plain text and are shown in a plain
/// `EditTextField`. A `WKWebView` per log - as the description tab uses one (`HTMLView`) - would be far too
/// heavy for a list of 35 logs, so the text is drawn with `Text` and an `AttributedString`.
struct RichTextView: View {
    let text: String
    /// The size everything is measured against; a `<font size>` or `font-size` scales from here.
    var textStyle: Font.TextStyle = .subheadline

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let blocks = RichTextCache.blocks(text)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(blocks.indices, id: \.self) { index in
                row(blocks[index])
                    .padding(.leading, CGFloat(blocks[index].indent) * 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func row(_ block: HTMLBlock) -> some View {
        switch block.kind {
        case .rule:
            Divider()
        case .item(let marker):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(marker)
                    .font(.system(size: baseSize))
                    .foregroundStyle(.secondary)
                paragraph(block)
            }
        case .quote:
            paragraph(block)
                .padding(.leading, 10)
                .overlay(alignment: .leading) {
                    Rectangle()
                        .frame(width: 3)
                        .foregroundStyle(.secondary.opacity(0.35))
                }
        default:
            paragraph(block)
        }
    }

    private func paragraph(_ block: HTMLBlock) -> some View {
        Text(attributed(block))
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
    }

    /// The size of the text style the view is set to, so that it follows the system's text size.
    private var baseSize: CGFloat {
        UIFont.preferredFont(forTextStyle: RichTextView.uiTextStyle(textStyle)).pointSize
    }

    /// The background the text is drawn on - a colour from the log is lifted off it where it would
    /// disappear (black text from the white page of geocaching.com in the dark mode here).
    private var background: HTMLColor {
        scheme == .dark ? HTMLColor(red: 0.11, green: 0.11, blue: 0.12) : .white
    }

    private func attributed(_ block: HTMLBlock) -> AttributedString {
        var result = AttributedString()
        for run in block.runs {
            var piece = AttributedString(run.text)
            let size = baseSize * run.style.size
            var font = Font.system(size: size, design: run.style.monospaced ? .monospaced : .default)
            if run.style.bold { font = font.bold() }
            if run.style.italic { font = font.italic() }
            piece.font = font
            if run.style.underline { piece.underlineStyle = .single }
            if run.style.strikethrough { piece.strikethroughStyle = .single }
            // a colour of its own is measured against what it is drawn on: the background of the run
            // where it brought one, otherwise the background of the view
            let behind = run.style.background.flatMap { $0.alpha > 0.5 ? $0 : nil } ?? background
            if let color = run.style.color {
                piece.foregroundColor = Color(color.readable(on: behind))
            }
            if let fill = run.style.background, fill.alpha > 0 {
                piece.backgroundColor = Color(fill)
            }
            if let link = run.style.link, let url = URL(string: link) {
                piece.link = url
                if run.style.color == nil { piece.underlineStyle = .single }
            }
            result.append(piece)
        }
        return result
    }

    private static func uiTextStyle(_ style: Font.TextStyle) -> UIFont.TextStyle {
        switch style {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}

extension Color {
    init(_ color: HTMLColor) {
        self.init(red: color.red, green: color.green, blue: color.blue, opacity: color.alpha)
    }
}

/// Reading the tags costs microseconds, but a `List` asks for the body of a row again and again - so each
/// text is read once.
@MainActor
enum RichTextCache {
    private static var blocksByText: [String: [HTMLBlock]] = [:]

    static func blocks(_ text: String) -> [HTMLBlock] {
        if let known = blocksByText[text] { return known }
        let blocks = HTMLText.blocks(text)
        if blocksByText.count > 400 { blocksByText.removeAll() }
        blocksByText[text] = blocks
        return blocks
    }
}
