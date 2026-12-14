import Foundation

/// Which template a log starts from.
///
/// Cachebox keeps one text per kind of log (`FoundTemplate` and its siblings in the settings, filled by
/// `Replacer`). Here there are three, because the other log types (note, maintenance, owner logs) do not
/// share a text the way finds and DNFs do.
public enum LogTemplateKind: String, CaseIterable, Identifiable, Sendable {
    case found, notFound, other

    public var id: String { rawValue }

    public init(for type: LogType) {
        if type.countsAsFound {
            self = .found
        } else if type == .didNotFind {
            self = .notFound
        } else {
            self = .other
        }
    }

    public var title: String {
        switch self {
        case .found: "Gefunden"
        case .notFound: "Nicht gefunden"
        case .other: "Notiz und Sonstiges"
        }
    }

    /// The key in the user's settings, which travel between the devices with the rest of the user's data.
    public var settingKey: String { "logTemplate.\(rawValue)" }

    /// A line to show in an empty editor, so it is clear what may be written there.
    public var example: String {
        switch self {
        case .found: "Gefunden am ##date## um ##time## (Fund ##finds##). Danke an ##owner## für ##cache##!"
        case .notFound: "Heute leider nicht gefunden. Ich schaue noch einmal vorbei. – ##user##"
        case .other: "##date##: "
        }
    }
}

/// What a template can be filled with. Everything is optional-minded: what is not known becomes empty.
public struct LogTemplateContext: Sendable {
    /// The day of the log.
    public var date: Date
    /// The moment of writing; `##time##` is this, because a log has only a day.
    public var now: Date
    /// Which find this is (`LogDraft.foundNumber`), 0 for none.
    public var finds: Int
    public var owner: String
    public var cacheName: String
    public var cacheCode: String
    /// The name on geocaching.com, when signed in.
    public var user: String
    public var calendar: Calendar
    public var locale: Locale

    public init(date: Date = Date(), now: Date = Date(), finds: Int = 0, owner: String = "",
                cacheName: String = "", cacheCode: String = "", user: String = "",
                calendar: Calendar = .current, locale: Locale = .current) {
        self.date = date
        self.now = now
        self.finds = finds
        self.owner = owner
        self.cacheName = cacheName
        self.cacheCode = cacheCode
        self.user = user
        self.calendar = calendar
        self.locale = locale
    }
}

/// Text templates with placeholders for a log.
///
/// The placeholders are written `##name##`, the way Cachebox writes its own (`##finds##`, `##owner##`,
/// `##date##`, `##time##`); a few are added here. What is not a placeholder - including an unknown name -
/// stays exactly as typed, so a text with `##` in it is never damaged.
public enum LogTemplate {
    /// The placeholders and what they stand for, for the page where the templates are written.
    public static let placeholders: [(token: String, meaning: String)] = [
        ("##date##", "das Datum des Logs"),
        ("##time##", "die Uhrzeit jetzt"),
        ("##datetime##", "Datum und Uhrzeit"),
        ("##finds##", "die Fundzahl dieses Funds"),
        ("##owner##", "der Owner des Caches"),
        ("##cache##", "der Name des Caches"),
        ("##code##", "der GC-Code"),
        ("##user##", "dein Name auf geocaching.com"),
    ]

    public static func render(_ template: String, _ context: LogTemplateContext) -> String {
        guard template.contains("##") else { return template }
        func format(_ date: Date, date dateStyle: DateFormatter.Style, time timeStyle: DateFormatter.Style) -> String {
            let formatter = DateFormatter()
            formatter.locale = context.locale
            formatter.calendar = context.calendar
            formatter.timeZone = context.calendar.timeZone
            formatter.dateStyle = dateStyle
            formatter.timeStyle = timeStyle
            return formatter.string(from: date)
        }
        let values: [String: String] = [
            "date": format(context.date, date: .medium, time: .none),
            "time": format(context.now, date: .none, time: .short),
            "datetime": format(context.date, date: .medium, time: .none) + " "
                + format(context.now, date: .none, time: .short),
            "finds": context.finds > 0 ? String(context.finds) : "",
            "owner": context.owner,
            "cache": context.cacheName,
            "code": context.cacheCode,
            "user": context.user,
        ]
        var result = ""
        var rest = Substring(template)
        while let open = rest.range(of: "##") {
            result += rest[..<open.lowerBound]
            let afterOpen = rest[open.upperBound...]
            if let close = afterOpen.range(of: "##"),
               let value = values[afterOpen[..<close.lowerBound].lowercased()] {
                result += value
                rest = afterOpen[close.upperBound...]
            } else {
                // not a placeholder: one mark stays and the search goes on one character further, so that
                // `###owner###` is a `#`, the owner and a `#`
                result += "#"
                rest = rest[rest.index(after: open.lowerBound)...]
            }
        }
        return result + rest
    }
}
