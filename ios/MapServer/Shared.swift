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
    var note: String? = nil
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

// MGRS grid reference (WGS84)
func mgrsString(lat: Double, lng: Double) -> String {
    let a = 6378137.0, f = 1 / 298.257223563, e2 = f * (2 - f), k0 = 0.9996
    let zone = Int(floor((lng + 180) / 6)) + 1
    let lon0 = Double((zone - 1) * 6 - 180 + 3)
    let phi = lat * .pi / 180, lam = (lng - lon0) * .pi / 180
    let n = a / sqrt(1 - e2 * pow(sin(phi), 2))
    let t = pow(tan(phi), 2)
    let c = e2 / (1 - e2) * pow(cos(phi), 2)
    let A = cos(phi) * lam
    let m = a * ((1 - e2/4 - 3*pow(e2,2)/64 - 5*pow(e2,3)/256) * phi
        - (3*e2/8 + 3*pow(e2,2)/32 + 45*pow(e2,3)/1024) * sin(2*phi)
        + (15*pow(e2,2)/256 + 45*pow(e2,3)/1024) * sin(4*phi)
        - (35*pow(e2,3)/3072) * sin(6*phi))
    let x = k0 * n * (A + (1 - t + c) * pow(A,3)/6
        + (5 - 18*t + t*t + 72*c - 58*e2/(1-e2)) * pow(A,5)/120) + 500000
    var y = k0 * (m + n * tan(phi) * (A*A/2 + (5 - t + 9*c + 4*c*c) * pow(A,4)/24
        + (61 - 58*t + t*t + 600*c - 330*e2/(1-e2)) * pow(A,6)/720))
    if lat < 0 { y += 10000000 }
    let bands = Array("CDEFGHJKLMNPQRSTUVWX")
    let band = bands[Int(floor((lat + 80) / 8))]
    let colSets = [Array("ABCDEFGH"), Array("JKLMNPQR"), Array("STUVWXYZ")]
    let col = colSets[(zone - 1) % 3][Int(floor(x / 100000)) - 1]
    var rowIdx = Int(floor(y / 100000)) % 20
    if zone % 2 == 0 { rowIdx = (rowIdx + 5) % 20 }
    let row = Array("ABCDEFGHJKLMNPQRSTUV")[rowIdx]
    return String(format: "%d%c %c%c %05d %05d", zone, band.unicodeScalars.first!.value,
                  col.unicodeScalars.first!.value, row.unicodeScalars.first!.value,
                  Int(x.truncatingRemainder(dividingBy: 100000)),
                  Int(y.truncatingRemainder(dividingBy: 100000)))
}
