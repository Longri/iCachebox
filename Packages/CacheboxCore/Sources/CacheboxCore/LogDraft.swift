import Foundation

// A log the user wrote: first saved here, uploaded later or right away - the way Cachebox does it
// (`Draft`, `Drafts`, `DraftsDatabase`, `EditDraft`, `UploadDraftsOrLogs`).
//
// Cachebox calls these "Drafts" (earlier "Field Notes") and keeps them in a database of their own, next
// to the cache lists, because a draft outlives the list its cache came from. This does the same.

extension LogType {
    /// Groundspeak's own id of the log type, as it goes over the wire (Cachebox `LogType.gsLogTypeId`,
    /// c:geo `LogType.id`).
    ///
    /// Groundspeak lists "Unarchive" twice (1 and 12) and "Post Reviewer Note" twice (18 and 68);
    /// as in Cachebox the first of each is used.
    public var gcLogTypeID: Int {
        switch self {
        case .found: 2
        case .didNotFind: 3
        case .note: 4
        case .archive: 5
        case .needsArchived: 7
        case .willAttend: 9
        case .attended: 10
        case .webcamPhoto: 11
        case .unarchive: 1
        case .disable: 22
        case .enable: 23
        case .publish: 24
        case .retract: 25
        case .needsMaintenance: 45
        case .ownerMaintenance: 46
        case .updateCoordinates: 47
        case .reviewerNote: 18
        case .announcement: 74
        case .other: 4
        }
    }

    /// The type behind a Groundspeak id, e.g. out of the log page of a cache.
    public init?(gcLogTypeID id: Int) {
        guard let type = Self.allCases.first(where: { $0.gcLogTypeID == id && $0 != .other }) else { return nil }
        self = type
    }

    /// Number of the Cachebox sprite for this type (`LogType.iconId`, drawn as `log<n>icon`).
    public var iconID: Int {
        switch self {
        case .found: 0
        case .didNotFind: 1
        case .note: 2
        case .publish: 3
        case .enable: 4
        case .needsMaintenance: 5
        case .disable: 6
        case .ownerMaintenance: 7
        case .willAttend: 8
        case .attended: 9
        case .webcamPhoto: 10
        case .archive, .unarchive: 11
        case .reviewerNote: 12
        case .needsArchived: 13
        case .retract: 14
        case .announcement: 15
        case .updateCoordinates: 16
        case .other: 2
        }
    }

    /// Counts as a find on geocaching.com (Cachebox marks the cache as found for these three).
    public var countsAsFound: Bool {
        self == .found || self == .attended || self == .webcamPhoto
    }

    /// The name Groundspeak writes into a field-note file (`geocache_visits.txt`), which Garmin devices
    /// and the website's draft import read. Cachebox writes its own shorter words there ("note"); these
    /// are the names the import actually expects.
    public var fieldNoteName: String {
        switch self {
        case .found: "Found it"
        case .didNotFind: "Didn't find it"
        case .attended: "Attended"
        case .willAttend: "Will Attend"
        case .webcamPhoto: "Webcam Photo Taken"
        case .needsMaintenance: "Needs Maintenance"
        case .ownerMaintenance: "Owner Maintenance"
        case .needsArchived: "Needs Archived"
        default: "Write note"
        }
    }

    /// The types a user may write for a cache, in the order of the Cachebox menu
    /// (`ShowDrafts.getContextMenu`): the find type that fits the cache, DNF, then maintenance and note.
    /// Only caches of geocaching.com get the last two there, so only they get them here.
    public static func userTypes(for cache: CacheType, isOwner: Bool = false,
                                 isGeocachingCom: Bool = true) -> [LogType] {
        var types: [LogType] = []
        if cache.isEvent {
            types += [.willAttend, .attended]
        } else if cache == .webcam {
            types.append(.webcamPhoto)
        } else {
            types.append(.found)
        }
        types.append(.didNotFind)
        if isGeocachingCom {
            types += [.needsMaintenance, .note]
            // Cachebox offers these three under "Owner-Logtypen" when the cache is the user's own
            if isOwner { types += [.enable, .disable, .ownerMaintenance] }
        }
        return types
    }
}

/// A log the user wrote for a cache, kept until it is uploaded (Cachebox `Draft`).
///
/// It stands on its own: the cache it belongs to may live in any list, or in none any more, so everything
/// needed to show and to upload it is in here.
public struct LogDraft: Identifiable, Hashable, Codable, Sendable {
    /// Row id in the draft database; 0 while the draft has not been saved yet.
    public var id: Int64
    public var cacheCode: String
    public var cacheName: String
    public var cacheType: CacheType
    /// The list the cache was in when the draft was written, so that "Cache wählen" finds it again.
    public var listName: String
    /// When the cache was found (Cachebox lets the user change date and time).
    public var date: Date
    public var type: LogType
    public var text: String
    /// The find number the log says ("#123"); Cachebox counts it up from the setting `foundOffset`.
    public var foundNumber: Int
    /// A favourite point goes with the log (premium members only).
    public var usedFavoritePoint: Bool
    public var isUploaded: Bool
    public var uploadedAt: Date?
    /// `GL…`, the log's own code on geocaching.com once it was posted (Cachebox `gcLogReference`).
    public var logReference: String
    /// Identity across devices, filled when the draft is first saved. The row id cannot do that job: two
    /// devices count their rows up on their own and would both call their first draft number 1.
    public var uuid: String

    public init(id: Int64 = 0, cacheCode: String, cacheName: String = "", cacheType: CacheType = .other,
                listName: String = "", date: Date = Date(), type: LogType = .found, text: String = "",
                foundNumber: Int = 0, usedFavoritePoint: Bool = false, isUploaded: Bool = false,
                uploadedAt: Date? = nil, logReference: String = "", uuid: String = "") {
        self.id = id
        self.cacheCode = cacheCode
        self.cacheName = cacheName
        self.cacheType = cacheType
        self.listName = listName
        self.date = date
        self.type = type
        self.text = text
        self.foundNumber = foundNumber
        self.usedFavoritePoint = usedFavoritePoint
        self.isUploaded = isUploaded
        self.uploadedAt = uploadedAt
        self.logReference = logReference
        self.uuid = uuid
    }

    /// Only a cache of geocaching.com can be logged there (Cachebox checks the same way).
    public var isGeocachingCom: Bool { cacheCode.uppercased().hasPrefix("GC") }

    /// Whether the draft is waiting to go to geocaching.com.
    public var isPending: Bool { !isUploaded }

    /// The headline Cachebox writes above a draft (`Draft.getTypeString`).
    public var typeTitle: String {
        type == .found && foundNumber > 0 ? "#\(foundNumber) - Found it!" : type.fieldNoteName
    }

    /// Address of the posted log, once there is one (Cachebox `BrowseLog`).
    public var logURL: URL? {
        guard logReference.hasPrefix("GL") else { return nil }
        return URL(string: "https://coord.info/\(logReference)")
    }
}
