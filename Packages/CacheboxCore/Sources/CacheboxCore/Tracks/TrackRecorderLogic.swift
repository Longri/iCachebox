import Foundation

/// One position as the recorder gets it from the location service.
public struct TrackFix: Equatable, Sendable {
    public var coordinate: Coordinate
    public var altitude: Double?
    public var time: Date
    public var course: Double?
    public var speed: Double?
    /// Horizontal accuracy in metres.
    public var accuracy: Double

    public init(coordinate: Coordinate, altitude: Double? = nil, time: Date = Date(), course: Double? = nil,
                speed: Double? = nil, accuracy: Double = 5) {
        self.coordinate = coordinate
        self.altitude = altitude
        self.time = time
        self.course = course
        self.speed = speed
        self.accuracy = accuracy
    }
}

/// Decides which fixes become points of the track (Cachebox `TrackRecorder.recordPosition`) and keeps the
/// numbers shown while recording: length, climb and point count. No files and no location service in here, so
/// that it can be tested.
///
/// A fix is taken when it is further than `distance` metres away from the last point taken. Differences from
/// Cachebox: the first good fix is written as well (Cachebox only keeps it as the reference for the next, so a
/// track starts one step late), fixes that are less accurate than `maxAccuracy` are ignored (the first fixes after
/// a cold start jump around by hundreds of metres), and after a pause the next fix starts a new segment at once.
public struct TrackRecorderLogic: Sendable {
    /// The choices Cachebox offers for the spacing (`trackDistanceArray`), in metres.
    public static let distances = [1, 3, 5, 10, 20]
    public static let defaultDistance = 3

    public var distance: Double
    public var maxAccuracy: Double
    public private(set) var isPaused = false
    public private(set) var length = 0.0
    public private(set) var pointCount = 0
    public private(set) var lastPoint: TrackPoint?
    private var ascent = TrackAscent()
    private var startsSegment = true

    public init(distance: Double = Double(TrackRecorderLogic.defaultDistance), maxAccuracy: Double = 50) {
        self.distance = distance
        self.maxAccuracy = maxAccuracy
    }

    /// Metres climbed so far.
    public var climb: Double { ascent.total }

    public mutating func pause() { isPaused = true }

    /// After a pause the next fix opens a new segment and is taken whatever its distance, and the way across the
    /// gap is not counted.
    public mutating func resume() {
        isPaused = false
        startsSegment = true
    }

    /// The point to write for `fix`, nil if the fix is left out; `startsSegment` tells to open a new segment.
    public mutating func accept(_ fix: TrackFix) -> (point: TrackPoint, startsSegment: Bool)? {
        guard !isPaused, fix.accuracy >= 0, fix.accuracy <= maxAccuracy else { return nil }
        let begins = startsSegment
        if !begins, let last = lastPoint {
            let step = last.coordinate.distance(to: fix.coordinate)
            guard step > distance else { return nil }
            length += step
        }
        let point = TrackPoint(coordinate: fix.coordinate, altitude: fix.altitude, time: fix.time,
                               course: fix.course, speed: fix.speed)
        lastPoint = point
        pointCount += 1
        ascent.add(fix.altitude)
        startsSegment = false
        return (point, begins)
    }
}
