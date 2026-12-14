import CacheboxCore
import MapKit
import Observation
import UIKit

/// The tracks on the map: a line per segment, in the colour of the track (Cachebox `TrackLayer`, which draws the
/// track being recorded in blue). The coordinator watches `TrackModel.shapes` itself, like it does the position,
/// so that a new point of the recording does not go through SwiftUI and touch the thousands of markers.
extension MapsforgeMapView.Coordinator {
    /// The colours of the recorded tracks; the track being recorded is always blue.
    static let trackColors: [UIColor] = [.systemRed, .systemPurple, .systemOrange, .systemTeal, .systemPink, .systemBrown]

    static func trackColor(for line: MKPolyline) -> UIColor {
        guard let title = line.title, let index = Int(title), index >= 0 else { return .systemBlue }
        return trackColors[index % trackColors.count]
    }

    func observe(_ tracks: TrackModel?, on mapView: CacheMapView) {
        guard tracks !== self.tracks else { return }
        self.tracks = tracks
        tracksChanged(on: mapView)
    }

    /// Reads the shapes and registers for the next change (Observation calls `onChange` once, before the value is
    /// set, so the new value is read on the next turn of the main queue).
    private func tracksChanged(on mapView: CacheMapView) {
        guard let tracks else {
            sync([], on: mapView)
            return
        }
        let shapes = withObservationTracking {
            tracks.shapes
        } onChange: { [weak self, weak mapView] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, let mapView, self.tracks === tracks else { return }
                    self.tracksChanged(on: mapView)
                }
            }
        }
        sync(shapes, on: mapView)
    }

    /// Replaces what changed: a shape with another version gets new lines (the new ones go in before the old ones
    /// leave, so that the line does not blink), one that is gone loses its lines.
    private func sync(_ shapes: [TrackShape], on mapView: CacheMapView) {
        var keep: Set<String> = []
        for shape in shapes {
            keep.insert(shape.id)
            if let shown = trackOverlays[shape.id], shown.version == shape.version { continue }
            let lines = shape.segments.compactMap { segment -> MKPolyline? in
                guard segment.count > 1 else { return nil }
                let coordinates = segment.map {
                    CLLocationCoordinate2D(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
                }
                let line = MKPolyline(coordinates: coordinates, count: coordinates.count)
                line.title = String(shape.colorIndex)
                return line
            }
            if !lines.isEmpty { mapView.addOverlays(lines, level: .aboveLabels) }
            if let old = trackOverlays[shape.id] { mapView.removeOverlays(old.lines) }
            trackOverlays[shape.id] = (shape.version, lines)
        }
        for (id, shown) in trackOverlays where !keep.contains(id) {
            mapView.removeOverlays(shown.lines)
            trackOverlays[id] = nil
        }
    }

    func trackRenderer(for line: MKPolyline) -> MKOverlayRenderer {
        let renderer = MKPolylineRenderer(polyline: line)
        renderer.strokeColor = Self.trackColor(for: line).withAlphaComponent(0.85)
        renderer.lineWidth = 4
        renderer.lineJoin = .round
        renderer.lineCap = .round
        return renderer
    }
}
