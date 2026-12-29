import SwiftUI
import MapKit
import CoreLocation
import WidgetKit

// Native Map Server: live tracking, marks, bearing + road-route guidance,
// layer switch, map rotation, landscape, share/print snapshot.
// San Diego County first. Lock-screen widget reads SharedStore.
final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var location: CLLocation?
    @Published var heading: Double = 0
    private let manager = CLLocationManager()
    private var lastWidgetReload = Date.distantPast
    private var lastWidgetCoord: CLLocationCoordinate2D?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
        manager.startUpdatingHeading()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        if newHeading.trueHeading >= 0 { heading = newHeading.trueHeading }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        location = loc
        SharedStore.lastLat = loc.coordinate.latitude
        SharedStore.lastLng = loc.coordinate.longitude
        // Reloading on every GPS update exhausts the widget refresh
        // budget and iOS stops updating it. Reload at most once a
        // minute, or after moving 50 m.
        let moved = lastWidgetCoord.map {
            loc.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude)) > 50
        } ?? true
        if moved || Date().timeIntervalSince(lastWidgetReload) > 60 {
            lastWidgetReload = Date()
            lastWidgetCoord = loc.coordinate
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}

struct ContentView: View {
    @StateObject private var loc = LocationManager()
    @State private var marks: [Mark] = SharedStore.marks
    @State private var target: Mark? = SharedStore.target
    @State private var startMark: Mark?
    @State private var camera: MapCameraPosition = .region(
        MKCoordinateRegion(center: .init(latitude: 32.9, longitude: -116.9),
                           span: .init(latitudeDelta: 1.0, longitudeDelta: 1.4)))
    @State private var styleIndex = 0
    @State private var routeCoords: [CLLocationCoordinate2D] = []
    @State private var routeInfo = ""
    @State private var heading: Double = 0
    @State private var centerCoord = CLLocationCoordinate2D(latitude: 32.9, longitude: -116.9)
    @State private var shareImage: UIImage?
    @State private var shareText: String?
    @State private var nightMode = false
    @State private var headingUp = false
    @State private var showSOS = false
    @State private var editingMark: Mark?
    @State private var editName = ""
    @State private var editNote = ""

    private let styles: [(String, MapStyle)] = [
        ("Hybrid", .hybrid(elevation: .realistic)),
        ("Standard", .standard(elevation: .realistic)),
        ("Satellite", .imagery(elevation: .realistic)),
    ]

    var body: some View {
        ZStack(alignment: .bottom) {
            MapReader { proxy in
                Map(position: $camera, interactionModes: [.pan, .zoom, .rotate, .pitch]) {
                    UserAnnotation()
                    ForEach(marks) { mark in
                        Marker(mark.name, coordinate: mark.coordinate)
                    }
                    if let me = loc.location?.coordinate, let target {
                        MapPolyline(coordinates: [me, target.coordinate])
                            .stroke(.yellow, style: StrokeStyle(lineWidth: 2, dash: [6, 8]))
                    }
                    if routeCoords.count > 1 {
                        MapPolyline(coordinates: routeCoords)
                            .stroke(.blue, lineWidth: 5)
                    }
                }
                .mapStyle(styles[styleIndex].1)
                .onTapGesture { point in
                    if let coord = proxy.convert(point, from: .local) { addMark(at: coord) }
                }
                .onMapCameraChange { context in
                    centerCoord = context.region.center
                    heading = context.camera.heading
                }
            }
            guidanceBar
            if nightMode {
                Color.red.opacity(0.28).blendMode(.multiply).ignoresSafeArea().allowsHitTesting(false)
            }
        }
        .onChange(of: loc.heading) { _, newHeading in
            if headingUp, let c = loc.location?.coordinate {
                camera = .camera(MapCamera(centerCoordinate: c, distance: 5000, heading: newHeading))
            }
        }
        .sheet(isPresented: $showSOS) { sosView }
        .alert("Edit waypoint", isPresented: Binding(get: { editingMark != nil }, set: { if !$0 { editingMark = nil } })) {
            TextField("Name", text: $editName)
            TextField("Note", text: $editNote)
            Button("Save") { saveEdit() }
            Button("Cancel", role: .cancel) { editingMark = nil }
        }
        .sheet(item: $shareImage) { image in
            ShareSheet(items: [image])
        }
        .sheet(item: $shareText) { text in
            ShareSheet(items: [text])
        }
    }

    private var guidanceBar: some View {
        VStack(spacing: 6) {
            guidanceText
            Text("Center MGRS \(mgrsString(lat: centerCoord.latitude, lng: centerCoord.longitude)) · heading \(Int(heading.rounded()))°")
                .font(.caption.monospaced())
            if !routeInfo.isEmpty {
                Text(routeInfo).font(.caption).lineLimit(2)
            }
            HStack(spacing: 6) {
                Button("◎ Center") { centerOnMe() }
                Button(styles[styleIndex].0) { styleIndex = (styleIndex + 1) % styles.count }
                Menu("➤ Route") {
                    Button("From my location") { fetchRoute(from: nil) }
                    ForEach(marks) { a in
                        Menu("From \(a.name)") {
                            ForEach(marks.filter { $0.id != a.id }) { b in
                                Button("to \(b.name)") { target = b; SharedStore.target = b; fetchRoute(from: a) }
                            }
                        }
                    }
                }
                Menu("⎙ Share") {
                    Button("Map snapshot") { snapshot() }
                    if let target {
                        Button("Share \(target.name) coordinates") { shareMark(target) }
                    }
                    ForEach(marks) { mark in
                        Button("Share \(mark.name)") { shareMark(mark) }
                    }
                    if let me = loc.location {
                        Button("Share my location") {
                            shareText = locationText(name: "My location", lat: me.coordinate.latitude, lng: me.coordinate.longitude)
                        }
                    }
                }
                Menu("⚑ Marks") {
                    ForEach(marks) { mark in
                        Menu(mark.name + (mark.note.map { " — \($0)" } ?? "")) {
                            Button("Go to") { target = mark; SharedStore.target = mark }
                            Button("Rename / note") { editingMark = mark; editName = mark.name; editNote = mark.note ?? "" }
                            Button("Share") { shareMark(mark) }
                            Button("Delete", role: .destructive) { deleteMark(mark) }
                        }
                    }
                    if !marks.isEmpty {
                        Button("Clear all", role: .destructive) {
                            marks = []; target = nil; routeCoords = []; routeInfo = ""
                            SharedStore.marks = []; SharedStore.target = nil
                        }
                    }
                }
            }
            .buttonStyle(.borderedProminent)
            .font(.subheadline)
            HStack(spacing: 6) {
                Button(nightMode ? "☀ Day" : "🌙 Night") { nightMode.toggle() }
                Button(headingUp ? "🧭 Heading-up ON" : "🧭 North-up") { headingUp.toggle() }
                Button("🆘 SOS") { showSOS = true }
            }
            .buttonStyle(.bordered)
            .font(.subheadline)
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(8)
    }

    @ViewBuilder private var guidanceText: some View {
        if let me = loc.location, let target {
            let dist = me.distance(from: CLLocation(latitude: target.lat, longitude: target.lng))
            let brg = bearingDegrees(from: me.coordinate, to: target.coordinate)
            Text("➤ \(target.name): \(formatDistance(dist)) at \(Int(brg.rounded()))° \(compassPoint(brg))")
                .font(.headline)
        } else if loc.location == nil {
            Text("Waiting for GPS… tap map to drop a mark").font(.headline)
        } else {
            Text("Tap map to drop a mark").font(.headline)
        }
    }

    private func centerOnMe() {
        if let c = loc.location?.coordinate {
            camera = .camera(MapCamera(centerCoordinate: c, distance: 5000, heading: heading))
        }
    }

    private func addMark(at coord: CLLocationCoordinate2D) {
        let mark = Mark(name: "Mark \(marks.count + 1)", lat: coord.latitude, lng: coord.longitude)
        marks.append(mark)
        target = mark
        SharedStore.marks = marks
        SharedStore.target = mark
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func fetchRoute(from start: Mark?) {
        guard let target else {
            routeInfo = "Drop a mark first."
            return
        }
        let sourceCoord: CLLocationCoordinate2D
        if let start {
            sourceCoord = start.coordinate
        } else if let me = loc.location {
            sourceCoord = me.coordinate
        } else {
            routeInfo = "Need GPS fix, or pick From a mark."
            return
        }
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: sourceCoord))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: target.coordinate))
        request.transportType = .automobile
        MKDirections(request: request).calculate { response, error in
            if let route = response?.routes.first {
                routeCoords = route.polyline.coordinates
                let steps = route.steps.prefix(4).map(\.instructions).joined(separator: " → ")
                routeInfo = "Road: \(formatDistance(route.distance)) · \(steps)"
            } else {
                routeInfo = "No road route (offline?). Follow yellow bearing line."
            }
        }
    }

    private func locationText(name: String, lat: Double, lng: Double) -> String {
        let mgrs = mgrsString(lat: lat, lng: lng)
        return "\(name)\nMGRS: \(mgrs)\nLat/Lon: \(String(format: "%.6f, %.6f", lat, lng))\nApple Maps: https://maps.apple.com/?q=\(lat),\(lng)\nGoogle Maps: https://maps.google.com/?q=\(lat),\(lng)"
    }

    private func shareMark(_ mark: Mark) {
        shareText = locationText(name: mark.name, lat: mark.lat, lng: mark.lng)
    }

    private func saveEdit() {
        guard var mark = editingMark else { return }
        mark.name = editName.isEmpty ? mark.name : editName
        mark.note = editNote.isEmpty ? nil : editNote
        if let i = marks.firstIndex(where: { $0.id == mark.id }) { marks[i] = mark }
        if target?.id == mark.id { target = mark; SharedStore.target = mark }
        SharedStore.marks = marks
        editingMark = nil
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func deleteMark(_ mark: Mark) {
        marks.removeAll { $0.id == mark.id }
        if target?.id == mark.id { target = marks.last; SharedStore.target = target }
        SharedStore.marks = marks
        WidgetCenter.shared.reloadAllTimelines()
    }

    private var sosView: some View {
        VStack(spacing: 16) {
            Text("🆘 SOS").font(.largeTitle.bold()).foregroundStyle(.red)
            if let me = loc.location {
                Text(mgrsString(lat: me.coordinate.latitude, lng: me.coordinate.longitude))
                    .font(.title2.monospaced().bold()).multilineTextAlignment(.center)
                Text(String(format: "%.6f, %.6f", me.coordinate.latitude, me.coordinate.longitude))
                    .font(.title3.monospaced())
                Text("Accuracy ±\(Int(me.horizontalAccuracy)) m · Alt \(Int(me.altitude)) m")
                Button("Share my location") {
                    showSOS = false
                    shareText = locationText(name: "SOS my location", lat: me.coordinate.latitude, lng: me.coordinate.longitude)
                }.buttonStyle(.borderedProminent)
            } else {
                Text("Waiting for GPS fix…").font(.headline)
            }
            Text("Call 911 if emergency.").font(.subheadline)
            Button("Close") { showSOS = false }
        }
        .padding()
    }

    private func snapshot() {
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: centerCoord,
            span: .init(latitudeDelta: 0.2, longitudeDelta: 0.2))
        options.size = CGSize(width: 1200, height: 900)
        options.mapType = styleIndex == 1 ? .standard : .hybrid
        MKMapSnapshotter(options: options).start { snap, _ in
            if let image = snap?.image { shareImage = image }
        }
    }
}

extension MKPolyline {
    var coordinates: [CLLocationCoordinate2D] {
        var coords = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: pointCount)
        getCoordinates(&coords, range: NSRange(location: 0, length: pointCount))
        return coords
    }
}

extension String: Identifiable { public var id: String { self } }

extension UIImage: Identifiable {
    public var id: ObjectIdentifier { ObjectIdentifier(self) }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
