import Foundation

/// Writes a track as GPX 1.0 (like Cachebox' `TrackRecorder`, so that course and speed fit in) and keeps the file a
/// complete, valid GPX after every single point: the head is written once, followed by a fixed tail
/// (`</trkseg></trk></gpx>`) that every new point overwrites and writes again behind itself. iOS ends an app in the
/// background without a warning, and a file that is only closed on "Stop" would then be lost.
///
/// A pause ends the segment: `appendPoint(_, startsSegment: true)` closes the open `<trkseg>` and opens another
/// (not for the first point, which belongs to the segment the head opened).
public final class TrackFileWriter {
    public let url: URL
    private let handle: FileHandle
    /// Where the tail starts, i.e. where the next point goes.
    private var tailOffset: UInt64
    private var isClosed = false
    /// The head already opens the first `<trkseg>`, so the first point never starts another one.
    private var hasPoints = false

    static let tail = Data("</trkseg>\n</trk>\n</gpx>\n".utf8)

    /// Creates `<stem>.gpx` in `directory` (and the directory), with `-2`, `-3` … behind the stem if there is one.
    public init(directory: URL, stem: String, startedAt: Date = Date()) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var candidate = directory.appendingPathComponent(stem + ".gpx")
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(stem)-\(n).gpx")
            n += 1
        }
        let head = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.0" creator="iCacheBox" xmlns="http://www.topografix.com/GPX/1/0">
        <time>\(TrackFormat.time(startedAt))</time>
        <trk><trkseg>

        """
        var data = Data(head.utf8)
        tailOffset = UInt64(data.count)
        data.append(Self.tail)
        guard FileManager.default.createFile(atPath: candidate.path, contents: data) else {
            throw CocoaError(.fileWriteUnknown)
        }
        url = candidate
        handle = try FileHandle(forWritingTo: candidate)
    }

    deinit { try? handle.close() }

    /// Writes a point in front of the tail and syncs the file.
    public func appendPoint(_ point: TrackPoint, startsSegment: Bool = false) throws {
        guard !isClosed else { return }
        var xml = startsSegment && hasPoints ? "</trkseg>\n<trkseg>\n" : ""
        xml += "<trkpt lat=\"\(TrackFormat.number(point.coordinate.latitude, decimals: 7))\""
        xml += " lon=\"\(TrackFormat.number(point.coordinate.longitude, decimals: 7))\">\n"
        if let altitude = point.altitude { xml += "  <ele>\(TrackFormat.number(altitude, decimals: 1))</ele>\n" }
        if let time = point.time { xml += "  <time>\(TrackFormat.time(time))</time>\n" }
        if let course = point.course { xml += "  <course>\(TrackFormat.number(course, decimals: 1))</course>\n" }
        if let speed = point.speed { xml += "  <speed>\(TrackFormat.number(speed, decimals: 2))</speed>\n" }
        xml += "</trkpt>\n"
        var data = Data(xml.utf8)
        let written = UInt64(data.count)
        data.append(Self.tail)
        try handle.seek(toOffset: tailOffset)
        try handle.write(contentsOf: data)
        try handle.synchronize()
        tailOffset += written
        hasPoints = true
    }

    public func close() {
        guard !isClosed else { return }
        isClosed = true
        try? handle.synchronize()
        try? handle.close()
    }
}
