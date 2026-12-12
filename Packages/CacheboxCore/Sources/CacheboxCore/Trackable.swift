import Foundation

/// A trackable: a travel bug, a geocoin, anything with a `TB…` code that travels from cache to cache.
///
/// Cachebox keeps the same thing in `Trackable` (CB_Core), with the fields its official API hands out.
/// Here the fields come from two places - the small JSON interface of the website (inventory and the
/// trackables of one cache) and the trackable's own page - so everything beyond code and name is
/// optional: a trackable listed in a cache is known by code and name long before anybody opened its page.
public struct Trackable: Identifiable, Hashable, Codable, Sendable {
    /// The public code, `TB…`. Written on the tag, and what every address uses.
    public var code: String
    public var id: String { code }
    public var name: String
    /// The cache this trackable is listed in, as far as this app knows. Empty when it is held by a person.
    public var cacheCode: String

    /// The secret number under the tag. Only the finder has it, and geocaching.com wants it for every log
    /// that lays a hand on the trackable (retrieve, grab, discover). Never shown in full by this app.
    public var trackingCode: String
    /// `true` while this trackable is in the signed-in user's own inventory.
    public var isInInventory: Bool

    // MARK: - What the trackable's own page adds

    /// The small icon of its type, e.g. a travel bug tag or a coin.
    public var iconURL: String
    /// The owner's own picture of the trackable, if there is one.
    public var imageURL: String
    /// The type as geocaching.com names it, e.g. "Travel Bug Dog Tag".
    public var type: String
    /// Who owns it (released it into the wild).
    public var owner: String
    /// Who holds it right now - a user name, or empty when it lies in a cache.
    public var holder: String
    /// Where it was released.
    public var origin: String
    /// What the owner wants it to do.
    public var goal: String
    /// The owner's description.
    public var details: String
    public var released: Date?
    /// How far it has travelled, in kilometres.
    public var distanceKilometres: Double?
    /// Where it was last seen, in words - a cache name or a user name.
    public var spottedName: String
    public var spotted: Spotted
    public var isMissing: Bool
    public var isArchived: Bool
    /// A locked trackable takes no logs at all (geocaching.com locks them on request of the owner).
    public var isLocked: Bool
    /// When this app last read the trackable's page.
    public var fetchedAt: Date?

    /// Where a trackable was last seen.
    public enum Spotted: String, Codable, Sendable {
        case unknown, cache, user, owner
    }

    public init(code: String, name: String, cacheCode: String = "", trackingCode: String = "",
                isInInventory: Bool = false, iconURL: String = "", imageURL: String = "",
                type: String = "", owner: String = "", holder: String = "", origin: String = "",
                goal: String = "", details: String = "", released: Date? = nil,
                distanceKilometres: Double? = nil, spottedName: String = "",
                spotted: Spotted = .unknown, isMissing: Bool = false, isArchived: Bool = false,
                isLocked: Bool = false, fetchedAt: Date? = nil) {
        self.code = code
        self.name = name
        self.cacheCode = cacheCode
        self.trackingCode = trackingCode
        self.isInInventory = isInInventory
        self.iconURL = iconURL
        self.imageURL = imageURL
        self.type = type
        self.owner = owner
        self.holder = holder
        self.origin = origin
        self.goal = goal
        self.details = details
        self.released = released
        self.distanceKilometres = distanceKilometres
        self.spottedName = spottedName
        self.spotted = spotted
        self.isMissing = isMissing
        self.isArchived = isArchived
        self.isLocked = isLocked
        self.fetchedAt = fetchedAt
    }

    /// `true` once the user knows the number under the tag. Without it geocaching.com refuses every log
    /// that takes hold of the trackable.
    public var hasTrackingCode: Bool { !trackingCode.isEmpty }

    /// The code as it may be shown: the last two characters only, so a screenshot gives nothing away.
    public var maskedTrackingCode: String {
        guard trackingCode.count > 2 else { return String(repeating: "•", count: trackingCode.count) }
        return String(repeating: "•", count: trackingCode.count - 2) + trackingCode.suffix(2)
    }

    /// Whether `code` looks like a geocaching.com trackable code rather than a tracking number.
    ///
    /// geocaching.com leaves out I, L, O, S and U in the codes it hands out (the same letters it leaves
    /// out of `GC…`), so a string with one of them is a tracking number the user typed, not a `TB…`.
    public static func isTrackableCode(_ text: String) -> Bool {
        let code = text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard code.count >= 3, code.hasPrefix("TB") else { return false }
        return code.dropFirst(2).allSatisfy { "0123456789ABCDEFGHJKMNPQRTVWXYZ".contains($0) }
    }
}

/// What a user can write on a trackable.
///
/// The numbers are geocaching.com's own log type ids, the same ones Cachebox keeps in `LogType.gsLogTypeId`
/// and c:geo in `LogTypeTrackable.gcApiId`. They are what goes on the wire, so they must not be changed.
public enum TrackableLogType: String, Codable, Sendable, CaseIterable, Identifiable {
    public var id: String { rawValue }

    /// Just a word about the trackable; always allowed, needs no cache and no tracking code.
    case note
    /// Seen it, held it, put it back - needs the tracking code.
    case discovered
    /// Carried it to this cache without dropping it (only for one's own inventory).
    case visited
    /// Left it in this cache.
    case dropped
    /// Took it over from another person, not out of a cache - needs the tracking code.
    case grabbed
    /// Took it out of the cache it was listed in - needs the tracking code and the cache.
    case retrieved
    /// It is not in the cache where it should be.
    case markMissing
    /// The owner takes it out of the game.
    case archived
    case moveToCollection
    case moveToInventory

    /// geocaching.com's id, as it goes into the log.
    public var gcLogTypeID: Int {
        switch self {
        case .note: 4
        case .discovered: 48
        case .visited: 75
        case .dropped: 14
        case .grabbed: 19
        case .retrieved: 13
        case .markMissing: 16
        case .archived: 5
        case .moveToCollection: 69
        case .moveToInventory: 70
        }
    }

    public init?(gcLogTypeID id: Int) {
        guard let match = Self.allCases.first(where: { $0.gcLogTypeID == id }) else { return nil }
        self = match
    }

    /// What the user reads, in the words Cachebox uses in German.
    public var label: String {
        switch self {
        case .note: "Notiz"
        case .discovered: "Entdeckt"
        case .visited: "Besucht"
        case .dropped: "Abgelegt"
        case .grabbed: "Übernommen"
        case .retrieved: "Aufgenommen"
        case .markMissing: "Als fehlend melden"
        case .archived: "Archiviert"
        case .moveToCollection: "In die Sammlung"
        case .moveToInventory: "Ins Inventar"
        }
    }

    /// Whether the log has to name a cache. c:geo `LogTypeTrackable.isCoordinatesNeeded` says the same
    /// the other way round: everything but "retrieved" and "note" wants a place - and "retrieved" wants
    /// the cache it came out of, which the log page knows by itself.
    public var needsCache: Bool {
        switch self {
        case .visited, .dropped, .discovered, .retrieved: true
        default: false
        }
    }

    /// Whether geocaching.com wants the number under the tag.
    ///
    /// Cachebox `Trackable.isLogTypePossible` offers these three only once the user has entered it.
    public var needsTrackingCode: Bool {
        switch self {
        case .retrieved, .grabbed, .discovered: true
        default: false
        }
    }

    /// The types that may be chosen for a trackable in the user's own inventory while a cache log is
    /// written (c:geo `LogTypeTrackable.getLogTypesAllowedForInventory`): leave it, carry it along,
    /// or drop it here.
    public static let inventoryActions: [TrackableLogType] = [.visited, .dropped]
}

/// One log on a trackable - what others wrote, and what the user wrote.
public struct TrackableLog: Identifiable, Hashable, Codable, Sendable {
    /// geocaching.com's own code for the log (`TL…`), or its guid on older pages.
    public var id: String
    public var trackableCode: String
    public var type: TrackableLogType
    public var date: Date
    public var author: String
    public var text: String
    /// The cache the log was written at, where there is one.
    public var cacheCode: String
    public var cacheName: String

    public init(id: String, trackableCode: String, type: TrackableLogType, date: Date,
                author: String = "", text: String = "", cacheCode: String = "", cacheName: String = "") {
        self.id = id
        self.trackableCode = trackableCode
        self.type = type
        self.date = date
        self.author = author
        self.text = text
        self.cacheCode = cacheCode
        self.cacheName = cacheName
    }
}

/// Which log types a trackable takes right now.
///
/// Straight out of Cachebox `Trackable.isLogTypePossible(LogType, userName)`, which asks three questions
/// in this order: does it lie in a cache, is it mine, or does somebody else hold it. The tracking code
/// decides whether the user may take hold of it at all.
public func trackableLogTypes(for trackable: Trackable, user: String) -> [TrackableLogType] {
    if trackable.isLocked { return [] }
    var types: [TrackableLogType] = [.note]

    if !trackable.cacheCode.isEmpty {
        // it lies in a cache
        types.append(.markMissing)
        if trackable.hasTrackingCode {
            types.append(.retrieved)
            types.append(.discovered)
        }
        return types
    }

    let holder = trackable.holder.trimmingCharacters(in: .whitespaces)
    if !user.isEmpty, holder.caseInsensitiveCompare(user) == .orderedSame || trackable.isInInventory {
        // it is in the user's own inventory
        types.append(contentsOf: [.dropped, .visited, .markMissing, .moveToCollection, .moveToInventory])
        return types
    }

    // somebody else holds it
    if trackable.hasTrackingCode {
        types.append(contentsOf: [.grabbed, .discovered])
    }
    types.append(contentsOf: [.markMissing, .moveToCollection, .moveToInventory])
    return types
}
