import Foundation

/// Great-circle intersections for the solver, on the unit sphere with plain vectors.
///
/// Cachebox (`Coordinate.Intersection`) intersects two straight lines in the latitude/longitude plane. That is
/// close to the truth over a few hundred metres and drifts away from it over kilometres, because the lines of a
/// plane map are not the shortest paths on the globe. Here the lines are great circles - what a person walking
/// "straight towards" a point really follows - so the answers differ slightly from Cachebox's on long lines.
enum SolverGeodesy {
    private struct Vector {
        var x, y, z: Double
        static func - (a: Vector, b: Vector) -> Vector { Vector(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z) }
        static func + (a: Vector, b: Vector) -> Vector { Vector(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z) }
        static func * (a: Vector, k: Double) -> Vector { Vector(x: a.x * k, y: a.y * k, z: a.z * k) }
        func dot(_ o: Vector) -> Double { x * o.x + y * o.y + z * o.z }
        func cross(_ o: Vector) -> Vector { Vector(x: y * o.z - z * o.y, y: z * o.x - x * o.z, z: x * o.y - y * o.x) }
        var length: Double { dot(self).squareRoot() }
        var unit: Vector? { length > 1e-12 ? self * (1 / length) : nil }
    }

    private static func vector(_ c: Coordinate) -> Vector {
        let φ = c.latitude * .pi / 180, λ = c.longitude * .pi / 180
        return Vector(x: cos(φ) * cos(λ), y: cos(φ) * sin(λ), z: sin(φ))
    }

    private static func coordinate(_ v: Vector) -> Coordinate {
        Coordinate(latitude: atan2(v.z, (v.x * v.x + v.y * v.y).squareRoot()) * 180 / .pi,
                   longitude: atan2(v.y, v.x) * 180 / .pi)
    }

    /// The point where the great circle through `a` and `b` crosses the one through `c` and `d`. There are two
    /// (opposite each other); the one near the four given points is taken. Nil if the two lines are the same
    /// or the points of one line coincide.
    static func intersection(_ a: Coordinate, _ b: Coordinate, _ c: Coordinate, _ d: Coordinate) -> Coordinate? {
        let (pa, pb, pc, pd) = (vector(a), vector(b), vector(c), vector(d))
        guard let n1 = pa.cross(pb).unit, let n2 = pc.cross(pd).unit, let cut = n1.cross(n2).unit else { return nil }
        let centre = pa + pb + pc + pd
        return coordinate(cut.dot(centre) >= 0 ? cut : cut * -1)
    }

    /// The point where the great circle that leaves `a` on `bearingA` meets the one that leaves `b` on
    /// `bearingB` (degrees, 0 = north, clockwise). Of the two crossing points the one that lies ahead of both
    /// starting points is taken; if neither does, the one that is ahead of them the most.
    static func crossbearing(_ a: Coordinate, _ bearingA: Double, _ b: Coordinate, _ bearingB: Double) -> Coordinate? {
        guard let (pa, da) = leaving(a, bearing: bearingA), let (pb, db) = leaving(b, bearing: bearingB),
              let cut = pa.cross(da).cross(pb.cross(db)).unit else { return nil }
        let ahead: (Vector) -> Double = { min($0.dot(da), $0.dot(db)) }
        return coordinate(ahead(cut) >= ahead(cut * -1) ? cut : cut * -1)
    }

    /// The start point and the unit vector that points away from it on `bearing`.
    private static func leaving(_ c: Coordinate, bearing: Double) -> (Vector, Vector)? {
        let p = vector(c)
        let north = Vector(x: 0, y: 0, z: 1)
        guard let east = north.cross(p).unit else { return nil }   // at a pole there is no "east"
        let northward = p.cross(east)
        let θ = bearing * .pi / 180
        return (p, northward * cos(θ) + east * sin(θ))
    }
}
