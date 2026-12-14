import Foundation
import Testing
@testable import CacheboxCore

@Suite("Tracks")
struct TrackTests {
    private func tempDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tracks-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A point `metres` north of Bremen's market square.
    private func fix(north metres: Double, altitude: Double? = nil, accuracy: Double = 5,
                     time: Date = Date(timeIntervalSince1970: 1_800_000_000)) -> TrackFix {
        let base = Coordinate(latitude: 53.0758, longitude: 8.8072)
        return TrackFix(coordinate: base.projected(bearing: 0, distance: metres), altitude: altitude, time: time,
                        accuracy: accuracy)
    }

    // MARK: Format

    @Test func numbersUseAPointWhateverTheLanguage() {
        #expect(TrackFormat.number(53.0758123, decimals: 7) == "53.0758123")
        #expect(TrackFormat.number(8.5, decimals: 7) == "8.5000000")
        #expect(TrackFormat.number(-0.00001, decimals: 7) == "-0.0000100")      // no "1e-05"
        #expect(TrackFormat.number(-0.00000001, decimals: 7) == "0.0000000")    // no "-0.0000000"
        #expect(TrackFormat.number(1234.56, decimals: 1) == "1234.6")
        #expect(TrackFormat.number(3, decimals: 0) == "3")
        #expect(TrackFormat.number(.nan, decimals: 2) == "0")
    }

    @Test func timeIsUTCWithZ() {
        #expect(TrackFormat.time(Date(timeIntervalSince1970: 1_800_000_000)) == "2027-01-15T08:00:00Z")
        #expect(TrackFormat.parseTime("2027-01-15T08:00:00Z") == Date(timeIntervalSince1970: 1_800_000_000))
        #expect(TrackFormat.parseTime("2027-01-15T08:00:00.500Z") != nil)
        #expect(TrackFormat.parseTime("gestern") == nil)
    }

    @Test func fileNameCarriesTheLocalDate() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 9, minute: 5, second: 7))!
        #expect(TrackFormat.fileStem(date, calendar: calendar) == "Track_2026-12-04-090507")
    }

    // MARK: File

    @Test func theFileIsValidGPXAfterEveryPoint() throws {
        let dir = tempDirectory()
        let writer = try TrackFileWriter(directory: dir, stem: "Test")
        // right after creating: a track without points
        #expect(try TrackGPXReader.read(contentsOf: writer.url).pointCount == 0)
        for i in 0..<6 {
            let f = fix(north: Double(i) * 10, altitude: 12.34)
            try writer.appendPoint(TrackPoint(coordinate: f.coordinate, altitude: f.altitude, time: f.time,
                                              course: 90, speed: 1.4))
            let parser = XMLParser(contentsOf: writer.url)!
            #expect(parser.parse(), "not well-formed after point \(i + 1)")
            #expect(try TrackGPXReader.read(contentsOf: writer.url).pointCount == i + 1)
        }
        let track = try TrackGPXReader.read(contentsOf: writer.url)
        #expect(track.segments.count == 1)
        #expect(abs(track.length - 50) < 0.5)
        #expect(track.segments[0][0].altitude == 12.3)
        #expect(track.segments[0][0].course == 90)
        #expect(track.segments[0][0].speed == 1.4)
        #expect(track.segments[0][0].time == Date(timeIntervalSince1970: 1_800_000_000))
        let text = try String(contentsOf: writer.url, encoding: .utf8)
        #expect(text.hasSuffix("</trkseg>\n</trk>\n</gpx>\n"))
        #expect(text.contains("<gpx version=\"1.0\""))
    }

    @Test func aPauseStartsANewSegmentWithoutALineAcrossTheGap() throws {
        let dir = tempDirectory()
        let writer = try TrackFileWriter(directory: dir, stem: "Pause")
        for i in 0..<3 { try writer.appendPoint(TrackPoint(coordinate: fix(north: Double(i) * 10).coordinate)) }
        try writer.appendPoint(TrackPoint(coordinate: fix(north: 5000).coordinate), startsSegment: true)
        try writer.appendPoint(TrackPoint(coordinate: fix(north: 5010).coordinate))
        let track = try TrackGPXReader.read(contentsOf: writer.url)
        #expect(track.segments.map(\.count) == [3, 2])
        #expect(abs(track.length - 30) < 0.5)       // 20 m + 10 m, not the 5 km between the segments
    }

    @Test func theFirstPointDoesNotLeaveAnEmptySegmentBehind() throws {
        let dir = tempDirectory()
        let writer = try TrackFileWriter(directory: dir, stem: "First")
        // the recorder marks the first point of a track as the start of a segment
        try writer.appendPoint(TrackPoint(coordinate: fix(north: 0).coordinate), startsSegment: true)
        try writer.appendPoint(TrackPoint(coordinate: fix(north: 10).coordinate))
        let text = try String(contentsOf: writer.url, encoding: .utf8)
        #expect(text.components(separatedBy: "<trkseg>").count - 1 == 1)
        #expect(text.components(separatedBy: "</trkseg>").count - 1 == 1)
        #expect(try TrackGPXReader.read(contentsOf: writer.url).segments.map(\.count) == [2])
    }

    @Test func aFileCutOffInTheMiddleOfAPointStillGivesTheEarlierOnes() throws {
        let dir = tempDirectory()
        let writer = try TrackFileWriter(directory: dir, stem: "Cut")
        for i in 0..<4 { try writer.appendPoint(TrackPoint(coordinate: fix(north: Double(i) * 10).coordinate)) }
        var data = try Data(contentsOf: writer.url)
        // chop off the tail and half of the last point, as a killed app could leave it
        let cut = data.range(of: Data("<trkpt".utf8), options: .backwards)!.lowerBound + 12
        data.removeSubrange(cut...)
        let track = try TrackGPXReader.read(data: data, name: "x")
        #expect(track.pointCount == 3)
    }

    @Test func twoTracksInOneSecondGetDifferentFiles() throws {
        let dir = tempDirectory()
        let a = try TrackFileWriter(directory: dir, stem: "Track_x")
        let b = try TrackFileWriter(directory: dir, stem: "Track_x")
        #expect(a.url != b.url)
        #expect(b.url.lastPathComponent == "Track_x-2.gpx")
    }

    @Test func readsGPX11WithSeveralSegmentsAndIgnoresWaypoints() throws {
        let xml = """
        <?xml version="1.0"?>
        <gpx version="1.1" creator="x" xmlns="http://www.topografix.com/GPX/1/1">
          <wpt lat="1" lon="1"><ele>5</ele><time>2027-01-15T08:00:00Z</time></wpt>
          <trk><name>Runde</name>
            <trkseg><trkpt lat="53.1" lon="8.1"><ele>10</ele><time>2027-01-15T08:00:00Z</time></trkpt>
                    <trkpt lat="53.2" lon="8.1"/></trkseg>
            <trkseg><trkpt lat="53.3" lon="8.1"/><trkpt lat="999" lon="8.1"/></trkseg>
          </trk>
        </gpx>
        """
        let track = try TrackGPXReader.read(data: Data(xml.utf8), name: "Runde")
        #expect(track.segments.map(\.count) == [2, 1])        // the point at latitude 999 is dropped
        #expect(track.segments[0][0].altitude == 10)
        #expect(track.bounds?.maxLatitude == 53.3)
    }

    @Test func somethingThatIsNotXMLThrows() {
        #expect(throws: (any Error).self) { try TrackGPXReader.read(data: Data("kein xml".utf8), name: "x") }
    }

    // MARK: Recorder

    @Test func theFirstGoodFixIsWrittenAndTheNextOnesOnlyBeyondTheSpacing() {
        var logic = TrackRecorderLogic(distance: 5)
        #expect(logic.accept(fix(north: 0))?.startsSegment == true)
        #expect(logic.accept(fix(north: 3)) == nil)
        #expect(logic.accept(fix(north: 4.9)) == nil)
        #expect(logic.accept(fix(north: 5.5)) != nil)
        // the spacing counts from the last point taken, not from the last fix
        #expect(logic.accept(fix(north: 8)) == nil)
        #expect(logic.accept(fix(north: 11)) != nil)
        #expect(logic.pointCount == 3)
        #expect(abs(logic.length - 11) < 0.1)
    }

    @Test func inaccurateFixesAreIgnored() {
        var logic = TrackRecorderLogic(distance: 3, maxAccuracy: 50)
        #expect(logic.accept(fix(north: 0, accuracy: 300)) == nil)
        #expect(logic.accept(fix(north: 0, accuracy: -1)) == nil)
        #expect(logic.accept(fix(north: 0, accuracy: 50)) != nil)
        #expect(logic.pointCount == 1)
    }

    @Test func pausingStopsRecordingAndResumingStartsASegment() {
        var logic = TrackRecorderLogic(distance: 3)
        _ = logic.accept(fix(north: 0))
        _ = logic.accept(fix(north: 10))
        logic.pause()
        #expect(logic.accept(fix(north: 20)) == nil)
        logic.resume()
        // the first fix after the pause is taken whatever its distance - and its way is not counted
        let again = logic.accept(fix(north: 2000))
        #expect(again?.startsSegment == true)
        #expect(abs(logic.length - 10) < 0.1)
        let next = logic.accept(fix(north: 2010))
        #expect(next?.startsSegment == false)
        #expect(abs(logic.length - 20) < 0.1)
    }

    @Test func climbCountsOnlyStepsAboveTheThresholdAndOnlyUphill() {
        var ascent = TrackAscent(threshold: 10)
        for altitude in [100.0, 104, 98, 103, 111, 125, 120, 118, 108] { ascent.add(altitude) }
        // 100 → 111 (+11) → 125 (+14); then 108 is 17 below: the reference moves, nothing is added
        #expect(ascent.total == 25)
        ascent.add(nil)
        #expect(ascent.total == 25)
        var logic = TrackRecorderLogic(distance: 3)
        for (i, altitude) in [10.0, 15, 25, 40].enumerated() { _ = logic.accept(fix(north: Double(i) * 10, altitude: altitude)) }
        #expect(logic.climb == 30)
    }

    @Test func aTrackWithoutTimeHasNoDuration() {
        let a = TrackPoint(coordinate: Coordinate(latitude: 1, longitude: 1))
        #expect(Track(name: "x", segments: [[a]]).duration == nil)
        let t = Date(timeIntervalSince1970: 100)
        let b = TrackPoint(coordinate: a.coordinate, time: t), c = TrackPoint(coordinate: a.coordinate, time: t + 90)
        #expect(Track(name: "x", segments: [[b], [c]]).duration == 90)
    }

    // MARK: Store

    @Test func renameKeepsTheFileAndRefusesTakenNames() throws {
        let dir = tempDirectory()
        let store = TrackStore(directory: dir)
        let a = try TrackFileWriter(directory: dir, stem: "Track_a").url
        let b = try TrackFileWriter(directory: dir, stem: "Track_b").url
        let renamed = try #require(store.rename(a, to: "Harz / Runde: Teil 1.gpx"))
        #expect(renamed.lastPathComponent == "Harz - Runde- Teil 1.gpx")
        #expect(FileManager.default.fileExists(atPath: renamed.path))
        #expect(!FileManager.default.fileExists(atPath: a.path))
        #expect(store.rename(b, to: "Harz - Runde- Teil 1") == nil)      // taken
        #expect(store.rename(b, to: "  ..  ") == nil)                    // nothing left of it
        #expect(store.rename(b, to: "Track_b") == b)                     // unchanged
        #expect(store.files().count == 2)
        try store.delete(renamed)
        #expect(store.files().map(\.lastPathComponent) == ["Track_b.gpx"])
    }

    @Test func sanitizingNames() {
        #expect(TrackStore.sanitized("../../etc/passwd") == "-..-etc-passwd")
        #expect(TrackStore.sanitized(".hidden") == "hidden")
        #expect(TrackStore.sanitized("a\nb") == "a-b")
        #expect(TrackStore.sanitized(String(repeating: "x", count: 300)).count == 100)
    }
}
