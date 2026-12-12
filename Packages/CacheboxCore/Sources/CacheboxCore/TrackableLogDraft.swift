import Foundation

/// A trackable log the user wrote, kept until it goes to geocaching.com.
///
/// Cachebox does the same thing: its `TB_Log` dialog offers "Direkt loggen" and "Nur Entwurf", and a
/// draft lands in the same database as the cache drafts (`DraftsDatabase`). It stands on its own - the
/// trackable may be out of reach by the time the user has a network again, so the code, the name and
/// above all the number under the tag travel with it.
public struct TrackableLogDraft: Identifiable, Hashable, Codable, Sendable {
    /// Row id in the draft database; 0 while it has not been saved.
    public var id: Int64
    /// Identity across devices. The row id cannot do that job.
    public var uuid: String
    public var trackableCode: String
    public var trackableName: String
    /// The icon of the trackable's type, so the list can show it without going to the network.
    public var iconURL: String
    /// The number under the tag. Without it geocaching.com refuses retrieve, grab and discover.
    public var trackingCode: String
    public var type: TrackableLogType
    public var date: Date
    public var text: String
    /// The cache this happened at, where the type wants one.
    public var cacheCode: String
    public var cacheName: String
    public var isUploaded: Bool
    public var uploadedAt: Date?
    /// `TL…`, the log's own code on geocaching.com once it was posted.
    public var logReference: String

    public init(id: Int64 = 0, uuid: String = "", trackableCode: String, trackableName: String = "",
                iconURL: String = "", trackingCode: String = "", type: TrackableLogType = .note,
                date: Date = Date(), text: String = "", cacheCode: String = "", cacheName: String = "",
                isUploaded: Bool = false, uploadedAt: Date? = nil, logReference: String = "") {
        self.id = id
        self.uuid = uuid
        self.trackableCode = trackableCode
        self.trackableName = trackableName
        self.iconURL = iconURL
        self.trackingCode = trackingCode
        self.type = type
        self.date = date
        self.text = text
        self.cacheCode = cacheCode
        self.cacheName = cacheName
        self.isUploaded = isUploaded
        self.uploadedAt = uploadedAt
        self.logReference = logReference
    }

    public var isPending: Bool { !isUploaded }

    /// What the list writes above the text.
    public var typeTitle: String {
        cacheName.isEmpty ? type.label : "\(type.label) · \(cacheName)"
    }

    /// Address of the posted log, once there is one.
    public var logURL: URL? {
        guard logReference.hasPrefix("TL") else { return nil }
        return URL(string: "https://coord.info/\(logReference)")
    }

    /// What is still missing before this can go out, in the user's words - `nil` when it may go.
    public var missing: String? {
        if trackableCode.isEmpty { return "Kein Trackable." }
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Der Text fehlt." }
        if type.needsTrackingCode, trackingCode.isEmpty {
            return "Die Nummer unter dem Anhänger fehlt."
        }
        // "retrieved" finds its cache on the log page, "discovered" often happens nowhere near one -
        // the same two Cachebox lets through without a selected cache.
        if type == .visited || type == .dropped, cacheCode.isEmpty { return "Der Cache fehlt." }
        return nil
    }
}
