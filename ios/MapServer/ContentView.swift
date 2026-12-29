import SwiftUI
import MapKit
import CoreLocation
import WidgetKit

// Native Map Server: live tracking, marks, bearing guidance.
// San Diego County first. Lock-screen widget reads SharedStore.
final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var location: CLLocation?
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        location = loc
        SharedStore.lastLat = loc.coordinate.latitude
        SharedStore.lastLng = loc.coordinate.longitude
        WidgetCenter.shared.reloadAllTimelines()
    }
}

struct ContentView: View {
    @StateObject private var loc = LocationManager()
    @State private var marks: [Mark] = SharedStore.marks
    @State private var target: Mark? = SharedStore.target
    @State private var camera: MapCameraPosition = .region(
        MKCoordinateRegion(center: .init(latitude: 32.9, longitude: -116.9),
                           span: .init(latitudeDelta: 1.0, longitudeDelta: 1.4)))

    var body: some View {
        ZStack(alignment: .bottom) {
            MapReader { proxy in
                Map(position: $camera) {
                    UserAnnotation()
                    ForEach(marks) { mark in
                        Marker(mark.name, coordinate: mark.coordinate)
                    }
                    if let me = loc.location?.coordinate, let target {
                        MapPolyline(coordinates: [me, target.coordinate])
                            .stroke(.yellow, style: StrokeStyle(lineWidth: 2, dash: [6, 8]))
                    }
                }
                .mapStyle(.hybrid(elevation: .realistic))
                .onLongPressGesture { point in
                    if let coord = proxy.convert(point, from: .local) { addMark(at: coord) }
                }
            }
            guidanceBar
        }
    }

    private var guidanceBar: some View {
        VStack(spacing: 6) {
            if let me = loc.location, let target {
                let dist = me.distance(from: CLLocation(latitude: target.lat, longitude: target.lng))
                let brg = bearingDegrees(from: me.coordinate, to: target.coordinate)
                Text("➤ \(target.name): \(formatDistance(dist)) at \(Int(brg.rounded()))° \(compassPoint(brg))")
                    .font(.headline)
            } else {
                Text("Long-press map to drop a mark").font(.headline)
            }
            HStack {
                Button("◎ Center") {
                    if let c = loc.location?.coordinate {
                        camera = .region(MKCoordinateRegion(center: c,
                            span: .init(latitudeDelta: 0.05, longitudeDelta: 0.05)))
                    }
                }
                Menu("⚑ Marks") {
                    ForEach(marks) { mark in
                        Button(mark.name) { target = mark; SharedStore.target = mark }
                    }
                    if !marks.isEmpty {
                        Button("Clear all", role: .destructive) {
                            marks = []; target = nil
                            SharedStore.marks = []; SharedStore.target = nil
                        }
                    }
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding()
    }

    private func addMark(at coord: CLLocationCoordinate2D) {
        let mark = Mark(name: "Mark \(marks.count + 1)", lat: coord.latitude, lng: coord.longitude)
        marks.append(mark)
        target = mark
        SharedStore.marks = marks
        SharedStore.target = mark
        WidgetCenter.shared.reloadAllTimelines()
    }
}
