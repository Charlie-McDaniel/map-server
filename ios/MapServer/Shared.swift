import Foundation
import CoreLocation

// Shared between app and lock-screen widget via App Group.
// In Xcode: enable App Groups capability on BOTH targets with this ID.
let appGroupID = "group.com.charliemcdaniel.mapserver"

struct Mark: Codable, Identifiable {
    var id = UUID()
    var name: String
    var lat: Double
    var lng: Double
    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lng) }
}

enum SharedStore {
    static var defaults: UserDefaults { UserDefaults(suiteName: appGroupID) ?? .standard }

    static var marks: [Mark] {
        get {
            guard let data = defaults.data(forKey: "marks"),
                  let decoded = try? JSONDecoder().decode([Mark].self, from: data) else { return [] }
            return decoded
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "marks") }
    }

    static var target: Mark? {
        get {
            guard let data = defaults.data(forKey: "target") else { return nil }
            return try? JSONDecoder().decode(Mark.self, from: data)
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "target") }
    }

    // Last known position, written by the app so the widget can show guidance.
    static var lastLat: Double { get { defaults.double(forKey: "lastLat") } set { defaults.set(newValue, forKey: "lastLat") } }
    static var lastLng: Double { get { defaults.double(forKey: "lastLng") } set { defaults.set(newValue, forKey: "lastLng") } }
}

func bearingDegrees(from a: CLLocationCoordinate2D, to b: CLLocationCoordinate2D) -> Double {
    let dLng = (b.longitude - a.longitude) * .pi / 180
    let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
    let y = sin(dLng) * cos(lat2)
    let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLng)
    return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
}

func compassPoint(_ bearing: Double) -> String {
    ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][Int((bearing / 45).rounded()) % 8]
}

func formatDistance(_ meters: Double) -> String {
    meters < 1000 ? "\(Int(meters.rounded())) m"
                  : String(format: "%.2f mi", meters / 1609.34)
}
