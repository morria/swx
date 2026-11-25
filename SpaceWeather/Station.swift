import CoreLocation
import Observation

/// The operator's location, from Core Location or a typed grid square. It never leaves the device.
@MainActor
@Observable
final class Station: NSObject, CLLocationManagerDelegate {
    private(set) var coordinate: Coordinate?
    /// The locator exactly as typed; nil when the location came from GPS.
    private var typedGrid: String?
    /// Power and mode used for band predictions.
    var transmitter = Transmitter() {
        didSet {
            defaults.set(transmitter.powerWatts, forKey: "stationPower")
            defaults.set(transmitter.mode.rawValue, forKey: "stationMode")
        }
    }
    private(set) var isLocating = false
    private(set) var locationDenied = false

    private let manager = CLLocationManager()
    private let defaults = UserDefaults.standard

    override init() {
        super.init()
        manager.delegate = self
        // Propagation varies over hundreds of kilometres; coarse accuracy is plenty.
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        typedGrid = defaults.string(forKey: "stationGrid")
        let power = defaults.double(forKey: "stationPower")
        transmitter = Transmitter(
            powerWatts: power > 0 ? power : 100,
            mode: defaults.string(forKey: "stationMode").flatMap(OperatingMode.init) ?? .cw
        )
        if defaults.object(forKey: "stationLatitude") != nil {
            coordinate = Coordinate(
                latitude: defaults.double(forKey: "stationLatitude"),
                longitude: defaults.double(forKey: "stationLongitude")
            )
        }
    }

    /// The locator as typed, or the 6-character locator of a GPS fix.
    var gridSquare: String? {
        typedGrid ?? coordinate.map(Maidenhead.locator)
    }

    func useCurrentLocation() {
        switch manager.authorizationStatus {
        case .notDetermined:
            isLocating = true
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            locationDenied = true
        default:
            isLocating = true
            manager.requestLocation()
        }
    }

    /// Returns false if the text is not a valid 4- or 6-character locator.
    func setGridSquare(_ text: String) -> Bool {
        guard let coordinate = Maidenhead.coordinate(text) else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        typedGrid = trimmed.prefix(4).uppercased() + trimmed.dropFirst(4).lowercased()
        defaults.set(typedGrid, forKey: "stationGrid")
        set(coordinate)
        return true
    }

    private func set(_ coordinate: Coordinate) {
        self.coordinate = coordinate
        defaults.set(coordinate.latitude, forKey: "stationLatitude")
        defaults.set(coordinate.longitude, forKey: "stationLongitude")
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard isLocating else { return }
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                self.manager.requestLocation()
            case .denied, .restricted:
                isLocating = false
                locationDenied = true
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last?.coordinate else { return }
        let coordinate = Coordinate(latitude: location.latitude, longitude: location.longitude)
        Task { @MainActor in
            isLocating = false
            locationDenied = false
            typedGrid = nil
            defaults.removeObject(forKey: "stationGrid")
            set(coordinate)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            isLocating = false
        }
    }
}

enum Maidenhead {
    static func locator(_ coordinate: Coordinate) -> String {
        let lon = min(max(coordinate.longitude + 180, 0), 359.999)
        let lat = min(max(coordinate.latitude + 90, 0), 179.999)
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWX")
        let field = "\(letters[Int(lon / 20)])\(letters[Int(lat / 10)])"
        let square = "\(Int(lon.truncatingRemainder(dividingBy: 20) / 2))\(Int(lat.truncatingRemainder(dividingBy: 10)))"
        let subLon = Int(lon.truncatingRemainder(dividingBy: 2) * 12)
        let subLat = Int(lat.truncatingRemainder(dividingBy: 1) * 24)
        return field + square + "\(letters[subLon])\(letters[subLat])".lowercased()
    }

    /// The centre of a 4- or 6-character locator.
    static func coordinate(_ text: String) -> Coordinate? {
        let characters = Array(text.trimmingCharacters(in: .whitespaces).uppercased().unicodeScalars)
        guard characters.count == 4 || characters.count == 6 else { return nil }

        func letter(_ index: Int, limit: Int) -> Double? {
            let value = Int(characters[index].value) - 65
            return (0..<limit).contains(value) ? Double(value) : nil
        }
        func digit(_ index: Int) -> Double? {
            let value = Int(characters[index].value) - 48
            return (0..<10).contains(value) ? Double(value) : nil
        }

        guard let fieldLon = letter(0, limit: 18), let fieldLat = letter(1, limit: 18),
              let squareLon = digit(2), let squareLat = digit(3) else { return nil }
        var lon = fieldLon * 20 + squareLon * 2
        var lat = fieldLat * 10 + squareLat
        if characters.count == 6 {
            guard let subLon = letter(4, limit: 24), let subLat = letter(5, limit: 24) else { return nil }
            lon += (subLon + 0.5) / 12
            lat += (subLat + 0.5) / 24
        } else {
            lon += 1
            lat += 0.5
        }
        return Coordinate(latitude: lat - 90, longitude: lon - 180)
    }
}
