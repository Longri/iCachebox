import Foundation

/// One recorded position of a track.
public struct TrackPoint: Equatable, Sendable {
    public var coordinate: Coordinate
    /// Height above sea level in metres, if the fix had one.
    public var altitude: Double?
    public var time: Date?
    /// Direction of travel from GPS in degrees (GPX 1.0 `course`).
    public var course: Double?
    /// Speed over ground in metres per second (GPX 1.0 `speed`).
    public var speed: Double?

    public init(coordinate: Coordinate, altitude: Double? = nil, time: Date? = nil,
                course: Double? = nil, speed: Double? = nil) {
        self.coordinate = coordinate
        self.altitude = altitude
        self.time = time
        self.course = course
        self.speed = speed
    }
}

/// A track: one or more segments of points. A pause during recording starts a new segment, so that no line is
/// drawn (and no length counted) across the gap - Cachebox keeps the one segment and draws it.
public struct Track: Equatable, Sendable {
    public var name: String
    public var segments: [[TrackPoint]]

    public init(name: String, segments: [[TrackPoint]] = []) {
        self.name = name
        self.segments = segments
    }

    public var pointCount: Int { segments.reduce(0) { $0 + $1.count } }
    public var isEmpty: Bool { pointCount == 0 }

    /// Length in metres, the sum of the distances inside the segments.
    public var length: Double {
        var total = 0.0
        for segment in segments {
            for (a, b) in zip(segment, segment.dropFirst()) { total += a.coordinate.distance(to: b.coordinate) }
        }
        return total
    }

    /// Metres climbed, counted with `TrackAscent` (Cachebox sums up every height step of 25 m or more, up and down).
    public var ascent: Double {
        var counter = TrackAscent()
        for segment in segments {
            for point in segment { counter.add(point.altitude) }
        }
        return counter.total
    }

    public var startTime: Date? { segments.lazy.flatMap { $0 }.compactMap(\.time).first }
    public var endTime: Date? { segments.reversed().lazy.flatMap { $0.reversed() }.compactMap(\.time).first }

    /// Time between the first and the last point (pauses included).
    public var duration: TimeInterval? {
        guard let start = startTime, let end = endTime, end >= start else { return nil }
        return end.timeIntervalSince(start)
    }

    /// The smallest box around all points, nil without points.
    public var bounds: TrackBounds? {
        var result: TrackBounds?
        for point in segments.joined() {
            let c = point.coordinate
            if var b = result {
                b.minLatitude = min(b.minLatitude, c.latitude)
                b.maxLatitude = max(b.maxLatitude, c.latitude)
                b.minLongitude = min(b.minLongitude, c.longitude)
                b.maxLongitude = max(b.maxLongitude, c.longitude)
                result = b
            } else {
                result = TrackBounds(minLatitude: c.latitude, maxLatitude: c.latitude,
                                     minLongitude: c.longitude, maxLongitude: c.longitude)
            }
        }
        return result
    }
}

public struct TrackBounds: Equatable, Sendable {
    public var minLatitude: Double
    public var maxLatitude: Double
    public var minLongitude: Double
    public var maxLongitude: Double

    public var center: Coordinate {
        Coordinate(latitude: (minLatitude + maxLatitude) / 2, longitude: (minLongitude + maxLongitude) / 2)
    }
}

/// Adds up the metres climbed. The phone's height is noisy, so a change only counts once it is `threshold` metres
/// away from the last counted height; going down just moves that reference (Cachebox counts both directions from
/// 25 m on, this one only the way up and from 10 m on, so that a walk over a hill shows its climb).
public struct TrackAscent: Sendable {
    public var threshold: Double
    public private(set) var total = 0.0
    private var reference: Double?

    public init(threshold: Double = 10) { self.threshold = threshold }

    public mutating func add(_ altitude: Double?) {
        guard let altitude else { return }
        guard let ref = reference else { reference = altitude; return }
        let step = altitude - ref
        if abs(step) >= threshold {
            if step > 0 { total += step }
            reference = altitude
        }
    }
}
