import CacheboxCore
import SwiftUI

// How a trackable and its log types are drawn. The icons are the Cachebox ones
// (`Assets.xcassets/CacheboxTrackable`, from `UI_IconPack`; rights: see UI-KONZEPT.md).

extension TrackableLogType {
    /// The Cachebox sprite for this type. The ones Cachebox has no icon for borrow the nearest one.
    var iconName: String {
        switch self {
        case .note, .markMissing, .archived, .moveToCollection, .moveToInventory: "TBNOTE"
        case .discovered: "TBDISCOVER"
        case .visited: "TBVISIT"
        case .dropped: "TBDROP"
        case .grabbed: "TBGRAB"
        case .retrieved: "TBPICKED"
        }
    }

    /// One line saying what this log does, for the type chooser.
    var explanation: String {
        switch self {
        case .note: "Ein Wort zum Trackable, ohne es anzufassen."
        case .discovered: "Gesehen und wieder zurückgelegt."
        case .visited: "Es war mit dir an diesem Cache."
        case .dropped: "Du legst es in diesen Cache."
        case .grabbed: "Du übernimmst es von einer anderen Person."
        case .retrieved: "Du nimmst es aus dem Cache mit."
        case .markMissing: "Es liegt nicht in dem Cache, in dem es liegen sollte."
        case .archived: "Als Besitzer aus dem Spiel nehmen."
        case .moveToCollection: "In deine Sammlung legen."
        case .moveToInventory: "Aus der Sammlung zurück ins Inventar."
        }
    }
}

extension Trackable {
    /// Where it is, in one line.
    var whereabouts: String {
        if isArchived { return "Archiviert" }
        if !cacheCode.isEmpty {
            return spottedName.isEmpty ? "Liegt in \(cacheCode)" : "Liegt in \(spottedName)"
        }
        switch spotted {
        case .user: return holder.isEmpty ? "Bei einer Person" : "Bei \(holder)"
        case .owner: return owner.isEmpty ? "Beim Besitzer" : "Beim Besitzer \(owner)"
        case .cache: return spottedName.isEmpty ? "In einem Cache" : "In \(spottedName)"
        case .unknown: return isInInventory ? "In deinem Inventar" : "Unbekannt"
        }
    }

    /// The travelled distance in the Cachebox style ("1.234 km").
    var distanceText: String? {
        guard let km = distanceKilometres, km > 0 else { return nil }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = km < 10 ? 1 : 0
        return (formatter.string(from: NSNumber(value: km)) ?? "\(Int(km))") + " km"
    }
}

/// The icon of a trackable: the picture geocaching.com names, and the Cachebox travel-bug icon until it
/// is there (and if it never comes).
struct TrackableIcon: View {
    let trackable: Trackable
    var size: CGFloat = 28

    var body: some View {
        Group {
            if let url = URL(string: trackable.iconURL), !trackable.iconURL.isEmpty {
                AsyncImage(url: url) { image in
                    image.resizable().interpolation(.high).scaledToFit()
                } placeholder: {
                    fallback
                }
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
    }

    private var fallback: some View {
        Image("tb")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
    }
}

/// A trackable code as something a sheet can be driven by.
struct TrackableCode: Identifiable, Hashable {
    var id: String

    init(_ code: String) { id = code }
}
