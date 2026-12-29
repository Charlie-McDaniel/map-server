import WidgetKit
import SwiftUI
import CoreLocation
import MapKit

// Home-screen widget: mini map snapshot + distance/bearing to mark.
// Lock-screen (accessory) widget: text guidance only — iOS strips
// color map images there. Never blank: with no mark or no shared
// data it still renders a map and says what to do next.
struct GuidanceEntry: TimelineEntry {
    let date: Date
    let text: String
    let mapImage: UIImage?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> GuidanceEntry {
        GuidanceEntry(date: .now, text: "➤ Mark: —", mapImage: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (GuidanceEntry) -> Void) {
        makeEntry { completion($0) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GuidanceEntry>) -> Void) {
        makeEntry { entry in
            let next = Calendar.current.date(byAdding: .minute, value: 5, to: .now)!
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }

    private func makeEntry(completion: @escaping (GuidanceEntry) -> Void) {
        // Last position written by the app; 0,0 means none written yet.
        let hasFix = !(SharedStore.lastLat == 0 && SharedStore.lastLng == 0)
        let me = hasFix
            ? CLLocation(latitude: SharedStore.lastLat, longitude: SharedStore.lastLng)
            : CLLocation(latitude: 32.9, longitude: -116.9) // San Diego County

        guard let target = SharedStore.target else {
            // No shared mark: still show a map centered on last position
            // (or San Diego) plus instructions, instead of a blank widget.
            // Seeing this text after dropping a mark means the App Group
            // is not sharing data between app and widget.
            snapshot(center: me.coordinate,
                     span: .init(latitudeDelta: 0.05, longitudeDelta: 0.05),
                     me: hasFix ? me.coordinate : nil, mark: nil) { image in
                completion(GuidanceEntry(
                    date: .now,
                    text: "No mark yet — open MapServer, tap map to drop one",
                    mapImage: image))
            }
            return
        }

        let dist = me.distance(from: CLLocation(latitude: target.lat, longitude: target.lng))
        let brg = bearingDegrees(from: me.coordinate, to: target.coordinate)
        let text = hasFix
            ? "➤ \(target.name) \(formatDistance(dist)) \(Int(brg.rounded()))° \(compassPoint(brg))"
            : "➤ \(target.name) — waiting for GPS fix"

        let center = CLLocationCoordinate2D(
            latitude: (me.coordinate.latitude + target.lat) / 2,
            longitude: (me.coordinate.longitude + target.lng) / 2)
        let span = MKCoordinateSpan(
            latitudeDelta: max(abs(me.coordinate.latitude - target.lat) * 1.6, 0.02),
            longitudeDelta: max(abs(me.coordinate.longitude - target.lng) * 1.6, 0.02))
        snapshot(center: center, span: span,
                 me: hasFix ? me.coordinate : nil, mark: target.coordinate) { image in
            completion(GuidanceEntry(date: .now, text: text, mapImage: image))
        }
    }

    private func snapshot(center: CLLocationCoordinate2D, span: MKCoordinateSpan,
                          me: CLLocationCoordinate2D?, mark: CLLocationCoordinate2D?,
                          completion: @escaping (UIImage?) -> Void) {
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: center, span: span)
        options.size = CGSize(width: 600, height: 300)
        options.mapType = .hybrid
        MKMapSnapshotter(options: options).start { snap, _ in
            guard let snap else { completion(nil); return }
            let renderer = UIGraphicsImageRenderer(size: snap.image.size)
            let image = renderer.image { _ in
                snap.image.draw(at: .zero)
                if let me, let mark {
                    let a = snap.point(for: me), b = snap.point(for: mark)
                    let path = UIBezierPath()
                    path.move(to: a); path.addLine(to: b)
                    UIColor.systemYellow.setStroke(); path.lineWidth = 3
                    path.setLineDash([8, 6], count: 2, phase: 0); path.stroke()
                }
                if let me {
                    UIColor.systemBlue.setFill()
                    let p = snap.point(for: me)
                    UIBezierPath(ovalIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)).fill()
                }
                if let mark {
                    UIColor.systemRed.setFill()
                    let p = snap.point(for: mark)
                    UIBezierPath(ovalIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)).fill()
                }
            }
            completion(image)
        }
    }
}

struct MapWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    var entry: GuidanceEntry

    var body: some View {
        if family == .accessoryRectangular {
            // Lock screen: text only, iOS renders accessory widgets monochrome.
            Text(entry.text)
                .font(.caption.bold())
                .minimumScaleFactor(0.6)
                .lineLimit(3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .widgetURL(URL(string: "mapserver://open"))
        } else {
            ZStack(alignment: .bottomLeading) {
                if let image = entry.mapImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color(.systemGray5)
                }
                Text(entry.text)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.6)
                    .lineLimit(2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(.black.opacity(0.65),
                                in: RoundedRectangle(cornerRadius: 8))
                    .padding(6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .widgetURL(URL(string: "mapserver://open"))
        }
    }
}

@main
struct MapWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MapWidget", provider: Provider()) { entry in
            MapWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Map Server Directions")
        .description("Mini map plus distance and bearing to your mark.")
        .supportedFamilies([.accessoryRectangular, .systemSmall, .systemMedium])
    }
}
