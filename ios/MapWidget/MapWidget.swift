import WidgetKit
import SwiftUI
import CoreLocation

// Lock-screen directions widget: distance + bearing to the current mark.
// Add via: long-press lock screen → Customize → add Map Server widget.
struct GuidanceEntry: TimelineEntry {
    let date: Date
    let text: String
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> GuidanceEntry {
        GuidanceEntry(date: .now, text: "➤ Mark: —")
    }

    func getSnapshot(in context: Context, completion: @escaping (GuidanceEntry) -> Void) {
        completion(entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GuidanceEntry>) -> Void) {
        // Refresh every 5 minutes; app also reloads timelines on each GPS update.
        let next = Calendar.current.date(byAdding: .minute, value: 5, to: .now)!
        completion(Timeline(entries: [entry()], policy: .after(next)))
    }

    private func entry() -> GuidanceEntry {
        guard let target = SharedStore.target else {
            return GuidanceEntry(date: .now, text: "No mark set")
        }
        let me = CLLocation(latitude: SharedStore.lastLat, longitude: SharedStore.lastLng)
        let dist = me.distance(from: CLLocation(latitude: target.lat, longitude: target.lng))
        let brg = bearingDegrees(from: me.coordinate, to: target.coordinate)
        return GuidanceEntry(date: .now,
            text: "➤ \(target.name) \(formatDistance(dist)) \(Int(brg.rounded()))° \(compassPoint(brg))")
    }
}

struct MapWidgetEntryView: View {
    var entry: GuidanceEntry
    var body: some View {
        Text(entry.text)
            .font(.headline)
            .minimumScaleFactor(0.6)
            .widgetURL(URL(string: "mapserver://open"))
    }
}

@main
struct MapWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MapWidget", provider: Provider()) { entry in
            MapWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Map Server Directions")
        .description("Distance and bearing to your mark.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline, .systemSmall])
    }
}
