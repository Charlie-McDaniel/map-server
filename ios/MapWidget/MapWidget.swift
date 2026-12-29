import WidgetKit
import SwiftUI
import CoreLocation
import MapKit

// Lock-screen widget: mini map snapshot + distance/bearing to mark.
// Map image renders in timeline provider; refreshes on GPS updates.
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
        guard let target = SharedStore.target else {
            completion(GuidanceEntry(date: .now, text: "No mark set", mapImage: nil))
            return
        }
        let me = CLLocation(latitude: SharedStore.lastLat, longitude: SharedStore.lastLng)
        let dist = me.distance(from: CLLocation(latitude: target.lat, longitude: target.lng))
        let brg = bearingDegrees(from: me.coordinate, to: target.coordinate)
        let text = "➤ \(target.name) \(formatDistance(dist)) \(Int(brg.rounded()))° \(compassPoint(brg))"

        // Frame both position and mark
        let center = CLLocationCoordinate2D(
            latitude: (me.coordinate.latitude + target.lat) / 2,
            longitude: (me.coordinate.longitude + target.lng) / 2)
        let span = MKCoordinateSpan(
            latitudeDelta: max(abs(me.coordinate.latitude - target.lat) * 1.6, 0.02),
            longitudeDelta: max(abs(me.coordinate.longitude - target.lng) * 1.6, 0.02))
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: center, span: span)
        options.size = CGSize(width: 400, height: 200)
        options.mapType = .hybrid
        MKMapSnapshotter(options: options).start { snap, _ in
            var image = snap?.image
            if let snap {
                // Draw position (blue) and mark (red) dots
                let renderer = UIGraphicsImageRenderer(size: snap.image.size)
                image = renderer.image { _ in
                    snap.image.draw(at: .zero)
                    let mePoint = snap.point(for: me.coordinate)
                    let markPoint = snap.point(for: target.coordinate)
                    UIColor.systemBlue.setFill()
                    UIBezierPath(ovalIn: CGRect(x: mePoint.x - 6, y: mePoint.y - 6, width: 12, height: 12)).fill()
                    UIColor.systemRed.setFill()
                    UIBezierPath(ovalIn: CGRect(x: markPoint.x - 6, y: markPoint.y - 6, width: 12, height: 12)).fill()
                }
            }
            completion(GuidanceEntry(date: .now, text: text, mapImage: image))
        }
    }
}

struct MapWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    var entry: GuidanceEntry

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let image = entry.mapImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            Text(entry.text)
                .font(family == .accessoryInline ? .body : .caption.bold())
                .minimumScaleFactor(0.6)
                .padding(4)
                .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
                .foregroundStyle(.white)
                .padding(2)
        }
        .widgetURL(URL(string: "mapserver://open"))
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
        .supportedFamilies([.accessoryRectangular, .accessoryInline, .systemSmall, .systemMedium])
    }
}
