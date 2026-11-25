import Foundation
import SwiftUI

struct Band: Identifiable, Hashable, Sendable {
    let name: String
    let mhz: Double
    var id: String { name }

    static let all: [Band] = [
        Band(name: "160 m", mhz: 1.9),
        Band(name: "80 m", mhz: 3.6),
        Band(name: "40 m", mhz: 7.1),
        Band(name: "30 m", mhz: 10.1),
        Band(name: "20 m", mhz: 14.1),
        Band(name: "17 m", mhz: 18.1),
        Band(name: "15 m", mhz: 21.2),
        Band(name: "12 m", mhz: 24.9),
        Band(name: "10 m", mhz: 28.3),
    ]
}

/// The mode the operator wants to work; a band counts as open when it supports it.
enum OperatingMode: String, CaseIterable, Identifiable, Sendable {
    case ssb, cw, ft8

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ssb: "SSB"
        case .cw: "CW"
        case .ft8: "FT8"
        }
    }

    /// The weakest signal level that still supports this mode.
    var level: SignalLevel {
        switch self {
        case .ssb: .strong
        case .cw: .workable
        case .ft8: .weak
        }
    }
}

struct Transmitter: Equatable, Sendable {
    var powerWatts = 100.0
    var mode = OperatingMode.cw

    static let powerChoices: [Double] = [5, 10, 25, 50, 100, 200, 500, 1000, 1500]

    var powerText: String {
        "\(powerWatts.formatted(.number.precision(.fractionLength(0)))) W"
    }
}

/// What a predicted signal-to-noise ratio would support.
enum SignalLevel: Int, CaseIterable, Sendable {
    case closed, weak, workable, strong

    /// Thresholds are SNR in a 2.5 kHz bandwidth.
    init(snr: Double) {
        self = snr >= 10 ? .strong : (snr >= -3 ? .workable : (snr >= -18 ? .weak : .closed))
    }

    var label: String {
        switch self {
        case .closed: "Closed"
        case .weak: "Weak"
        case .workable: "Fair"
        case .strong: "Strong"
        }
    }

    var mode: String {
        switch self {
        case .closed: "No path"
        case .weak: "FT8"
        case .workable: "CW"
        case .strong: "SSB"
        }
    }

    var color: Color {
        switch self {
        case .closed: .gray
        case .weak: .orange
        case .workable: .yellow
        case .strong: .green
        }
    }
}

/// Predicted signal for one band on a polar grid of bearing and distance around the station.
struct BandMap: Identifiable, Sendable {
    static let bearingCount = 60
    static let ringCount = 50
    static let ringKm = 400.0
    static var maxKm: Double { Double(ringCount) * ringKm }

    /// What the values mean: a signal-to-noise ratio in dB from the live model, or the
    /// percentage of days a mode works from VOACAP.
    enum Scale: Sendable { case signal, reliability }

    let band: Band
    /// Indexed `bearing * ringCount + ring`.
    let snr: [Float]
    var scale = Scale.signal
    var id: String { band.id }

    func level(bearing: Int, ring: Int) -> SignalLevel {
        let value = Double(snr[bearing * Self.ringCount + ring])
        switch scale {
        case .signal: return SignalLevel(snr: value)
        case .reliability: return value >= 75 ? .strong : (value >= 50 ? .workable : (value >= 10 ? .weak : .closed))
        }
    }

    /// The value at the cell containing a bearing and distance.
    func value(bearing: Double, km: Double) -> Double {
        let column = Int((bearing / 360 * Double(Self.bearingCount)).rounded()) % Self.bearingCount
        let ring = min(max(Int(km / Self.ringKm), 0), Self.ringCount - 1)
        return Double(snr[column * Self.ringCount + ring])
    }

    /// The best level anywhere, and the farthest distance at which it is reached.
    var best: (level: SignalLevel, km: Double) {
        var best = SignalLevel.closed
        var farthest = 0
        for bearing in 0..<Self.bearingCount {
            for ring in 0..<Self.ringCount {
                let level = level(bearing: bearing, ring: ring)
                if level.rawValue > best.rawValue {
                    best = level
                    farthest = ring
                } else if level == best, ring > farthest {
                    farthest = ring
                }
            }
        }
        return (best, Double(farthest + 1) * Self.ringKm)
    }

    /// The farthest distance with a signal at `minimum` level or better, if any.
    func reachKm(_ minimum: SignalLevel) -> Double? {
        var farthest: Int?
        for bearing in 0..<Self.bearingCount {
            for ring in (0..<Self.ringCount).reversed() where level(bearing: bearing, ring: ring).rawValue >= minimum.rawValue {
                farthest = max(farthest ?? 0, ring)
                break
            }
        }
        return farthest.map { Double($0 + 1) * Self.ringKm }
    }
}

/// A simplified real-time HF path model.
///
/// Each path is split into equal F2 hops. The hop MUF comes from the measured critical
/// frequency at the hop midpoint and the secant law; D-layer absorption comes from the
/// sun's zenith angle (the CCIR 252 formula) plus NOAA's flare absorption. The result is a
/// median signal-to-noise ratio for the station's power into simple antennas over the short path.
/// It ignores E-layer modes, sporadic E, auroral absorption and antenna patterns.
struct PathModel: Sendable {
    let origin: Coordinate
    let ionosphere: Ionosphere
    let sunspotNumber: Double
    let date: Date
    var transmitter = Transmitter()

    private static let earth = 6371.0
    static let circumference = 2 * Double.pi * earth
    private static let gyro = 1.2
    private static let minElevation = 3.0 * Double.pi / 180

    /// The parts of a path that do not depend on frequency.
    struct Geometry: Sendable {
        var hops = 0
        var slantKm = 0.0
        var muf = Double.infinity
        var solarAbsorption = 0.0
        var flareAbsorption = 0.0
    }

    func maps() -> [BandMap] {
        let bearings = BandMap.bearingCount, rings = BandMap.ringCount
        var geometry: [Geometry] = []
        geometry.reserveCapacity(bearings * rings)
        for bearing in 0..<bearings {
            for ring in 0..<rings {
                geometry.append(self.geometry(
                    bearing: Double(bearing) * 360 / Double(bearings),
                    km: (Double(ring) + 0.5) * BandMap.ringKm
                ))
            }
        }
        return Band.all.map { band in
            BandMap(band: band, snr: geometry.map { Float(snr(band.mhz, $0)) })
        }
    }

    /// The long path leaves in the opposite direction and goes the other way round the world.
    func snr(_ band: Band, to target: Coordinate, longPath: Bool = false) -> Double {
        let (bearing, km) = Self.bearingAndDistance(from: origin, to: target)
        if longPath {
            return snr(band.mhz, geometry(bearing: (bearing + 180).truncatingRemainder(dividingBy: 360), km: Self.circumference - km))
        }
        return snr(band.mhz, geometry(bearing: bearing, km: km))
    }

    func geometry(bearing: Double, km: Double) -> Geometry {
        // Fewest hops that keep the take-off angle above the minimum for a 300 km layer.
        var hops = 1
        while hops < 16, Self.elevation(hopKm: km / Double(hops), height: 300) < Self.minElevation {
            hops += 1
        }
        let hopKm = km / Double(hops)
        let sun = Sun.subsolarPoint(at: date)

        var result = Geometry(hops: hops)
        for hop in 0..<hops {
            let midpoint = Self.destination(from: origin, bearing: bearing, km: (Double(hop) + 0.5) * hopKm)
            addHop(midpoint: midpoint, hopKm: hopKm, sun: sun, to: &result)
        }
        return result
    }

    private func addHop(midpoint: Coordinate, hopKm: Double, sun: Coordinate, to result: inout Geometry) {
        let R = Self.earth
        let half = hopKm / (2 * R)
        let layer = ionosphere.f2(at: midpoint)
        let height = min(max(layer.hmF2, 200), 450)
        let elevation = max(Self.elevation(hopKm: hopKm, height: height), 0.02)

        // Secant law at the F2 layer, plus half the gyrofrequency for the extraordinary wave.
        let sinF2 = R * cos(elevation) / (R + height)
        result.muf = min(result.muf, layer.foF2 / (1 - sinF2 * sinF2).squareRoot() + Self.gyro / 2)
        result.slantKm += 2 * (R * R + (R + height) * (R + height) - 2 * R * (R + height) * cos(half)).squareRoot()

        // Obliquity through the D layer at 100 km.
        let sinD = R * cos(elevation) / (R + 100)
        let secD = 1 / (1 - sinD * sinD).squareRoot()

        let zenith = Self.angle(from: midpoint, to: sun)
        let daylight = pow(max(cos(0.881 * min(zenith, 1.78)), 0), 1.3)
        // A small floor stands in for residual night-time absorption.
        result.solarAbsorption += secD * max((1 + 0.0037 * sunspotNumber) * daylight, 0.04)
        result.flareAbsorption += secD * pow(ionosphere.highestAffectedFrequency(at: midpoint), 1.5)
    }

    /// Conditions for a single 3,000 km hop reflecting from the ionosphere above the station.
    func overhead() -> Overhead {
        let layer = ionosphere.f2(at: origin)
        var hop = Geometry(hops: 1)
        addHop(midpoint: origin, hopKm: 3000, sun: Sun.subsolarPoint(at: date), to: &hop)

        // Frequencies up to the MUF that would support the operator's mode over that hop.
        let usable = stride(from: 1.8, through: min(30.0, hop.muf), by: 0.1).filter {
            SignalLevel(snr: snr($0, hop)).rawValue >= transmitter.mode.level.rawValue
        }
        return Overhead(
            foF2: layer.foF2,
            hmF2: layer.hmF2,
            muf3000: hop.muf,
            flareAbsorption: ionosphere.highestAffectedFrequency(at: origin),
            usable: usable.first.flatMap { low in usable.last.map { low...$0 } }
        )
    }

    private func snr(_ mhz: Double, _ path: Geometry) -> Double {
        let freeSpace = 32.45 + 20 * log10(mhz) + 20 * log10(max(path.slantKm, 1))
        let absorption = 677.2 * path.solarAbsorption / (pow(mhz + Self.gyro, 1.98) + 10.2)
            + path.flareAbsorption / pow(mhz, 1.5)
        let ground = 2.0 * Double(path.hops - 1)
        // ITU-R P.533 loss for operating above the basic MUF.
        let aboveMUF = mhz > path.muf ? min(130 * pow(mhz / path.muf - 1, 2), 81) : 0
        let excess = 6.0

        let signal = 10 * log10(transmitter.powerWatts) - freeSpace - absorption - ground - aboveMUF - excess
        // Residential man-made noise (ITU-R P.372) in 2.5 kHz, dBW.
        let noise = 72.5 - 27.7 * log10(mhz) - 204 + 34
        return signal - noise
    }

    // MARK: Spherical geometry

    private static func elevation(hopKm: Double, height: Double) -> Double {
        let half = hopKm / (2 * earth)
        return atan2(cos(half) - earth / (earth + height), sin(half))
    }

    static func destination(from start: Coordinate, bearing: Double, km: Double) -> Coordinate {
        let lat1 = start.latitude * .pi / 180, lon1 = start.longitude * .pi / 180
        let angle = km / earth, heading = bearing * .pi / 180
        let lat2 = asin(sin(lat1) * cos(angle) + cos(lat1) * sin(angle) * cos(heading))
        let lon2 = lon1 + atan2(sin(heading) * sin(angle) * cos(lat1), cos(angle) - sin(lat1) * sin(lat2))
        var longitude = lon2 * 180 / .pi
        longitude -= ((longitude + 180) / 360).rounded(.down) * 360
        return Coordinate(latitude: lat2 * 180 / .pi, longitude: longitude)
    }

    /// Central angle in radians.
    private static func angle(from a: Coordinate, to b: Coordinate) -> Double {
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        return acos(min(max(sin(lat1) * sin(lat2) + cos(lat1) * cos(lat2) * cos(dLon), -1), 1))
    }

    static func bearingAndDistance(from a: Coordinate, to b: Coordinate) -> (bearing: Double, km: Double) {
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let heading = atan2(sin(dLon) * cos(lat2), cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon))
        let bearing = (heading * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        return (bearing, angle(from: a, to: b) * earth)
    }
}

/// The ionosphere directly above the station.
struct Overhead: Sendable {
    /// F2 critical frequency in MHz: the highest frequency reflected straight back down.
    let foF2: Double
    let hmF2: Double
    /// Maximum usable frequency in MHz for a 3,000 km hop.
    let muf3000: Double
    /// Highest frequency in MHz with 1 dB of flare or proton absorption; 0 when there is none.
    let flareAbsorption: Double
    /// Frequencies in MHz that support the operator's mode over a 3,000 km hop, if any.
    let usable: ClosedRange<Double>?
}

/// Well-known DX areas used as landmarks on the polar diagrams.
struct Landmark: Identifiable, Sendable {
    let prefix: String
    let name: String
    let coordinate: Coordinate
    var id: String { prefix }

    static let all: [Landmark] = [
        Landmark(prefix: "W2", name: "New York", coordinate: Coordinate(latitude: 41, longitude: -74)),
        Landmark(prefix: "W6", name: "California", coordinate: Coordinate(latitude: 37, longitude: -120)),
        Landmark(prefix: "KL7", name: "Alaska", coordinate: Coordinate(latitude: 61, longitude: -150)),
        Landmark(prefix: "KH6", name: "Hawaii", coordinate: Coordinate(latitude: 21, longitude: -157)),
        Landmark(prefix: "PY", name: "Brazil", coordinate: Coordinate(latitude: -15, longitude: -47)),
        Landmark(prefix: "LU", name: "Argentina", coordinate: Coordinate(latitude: -34.6, longitude: -58.4)),
        Landmark(prefix: "G", name: "England", coordinate: Coordinate(latitude: 52, longitude: -1)),
        Landmark(prefix: "EA", name: "Spain", coordinate: Coordinate(latitude: 40, longitude: -4)),
        Landmark(prefix: "UA", name: "Moscow", coordinate: Coordinate(latitude: 55.7, longitude: 37.6)),
        Landmark(prefix: "ZS", name: "South Africa", coordinate: Coordinate(latitude: -30, longitude: 25)),
        Landmark(prefix: "4X", name: "Israel", coordinate: Coordinate(latitude: 31.8, longitude: 35)),
        Landmark(prefix: "VU", name: "India", coordinate: Coordinate(latitude: 20, longitude: 78)),
        Landmark(prefix: "BY", name: "China", coordinate: Coordinate(latitude: 35, longitude: 105)),
        Landmark(prefix: "JA", name: "Japan", coordinate: Coordinate(latitude: 36, longitude: 138)),
        Landmark(prefix: "YB", name: "Indonesia", coordinate: Coordinate(latitude: -6, longitude: 107)),
        Landmark(prefix: "VK", name: "Australia", coordinate: Coordinate(latitude: -33.9, longitude: 151)),
        Landmark(prefix: "ZL", name: "New Zealand", coordinate: Coordinate(latitude: -41, longitude: 174)),
    ]
}
