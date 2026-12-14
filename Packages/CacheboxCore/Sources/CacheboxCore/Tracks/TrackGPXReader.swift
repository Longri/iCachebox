import Foundation

/// Reads the tracks of a GPX file (`trk` › `trkseg` › `trkpt`, GPX 1.0 and 1.1): the files the recorder writes and
/// those of other apps. A route (`rte` › `rtept`, what planners export) reads as a track of one segment; single
/// waypoints are not read, they are not a way.
public enum TrackGPXReader {
    public static func read(contentsOf url: URL, name: String? = nil) throws -> Track {
        try read(data: Data(contentsOf: url), name: name ?? url.deletingPathExtension().lastPathComponent)
    }

    /// Whether a GPX file is a track file rather than one with caches: it has a `trk` and no Groundspeak extension.
    /// "Share › iCacheBox" sends both kinds to the app; this decides where the file goes. Looks at the bytes only,
    /// so it is cheap even for a large pocket query.
    public static func looksLikeTrack(at url: URL) -> Bool {
        guard url.pathExtension.lowercased() == "gpx",
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return false }
        let hasTrack = ["<trk>", "<trk ", "<rte>", "<rte "].contains { data.range(of: Data($0.utf8)) != nil }
        return hasTrack && data.range(of: Data("groundspeak.com/cache".utf8)) == nil
    }

    /// All `trk` elements of the file in one track, one segment each `trkseg`. Cut off files (the app was ended in
    /// the middle of a write) give what was read up to there.
    public static func read(data: Data, name: String) throws -> Track {
        let delegate = Delegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldProcessNamespaces = false
        let ok = parser.parse()
        if !ok && delegate.track.isEmpty && delegate.current.isEmpty {
            throw parser.parserError ?? CocoaError(.fileReadCorruptFile)
        }
        delegate.closeSegment()
        return Track(name: name, segments: delegate.track)
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        var track: [[TrackPoint]] = []
        var current: [TrackPoint] = []
        private var inTrack = 0
        private var point: TrackPoint?
        private var text = ""

        func closeSegment() {
            if !current.isEmpty { track.append(current) }
            current = []
        }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName: String?, attributes: [String: String]) {
            text = ""
            switch name {
            case "trk", "rte": inTrack += 1
            case "trkseg": closeSegment()
            case "trkpt", "rtept":
                guard inTrack > 0 else { break }
                if let lat = attributes["lat"].flatMap(Double.init), let lon = attributes["lon"].flatMap(Double.init),
                   (-90...90).contains(lat), (-180...180).contains(lon) {
                    point = TrackPoint(coordinate: Coordinate(latitude: lat, longitude: lon))
                } else {
                    point = nil
                }
            default: break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            switch name {
            case "trk", "rte": inTrack -= 1; closeSegment()
            case "trkseg": closeSegment()
            case "ele": point?.altitude = Double(value)
            case "time" where point != nil: point?.time = TrackFormat.parseTime(value)
            case "course": point?.course = Double(value)
            case "speed": point?.speed = Double(value)
            case "trkpt", "rtept":
                if let point { current.append(point) }
                point = nil
            default: break
            }
            text = ""
        }
    }
}
