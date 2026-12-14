import Foundation

/// An annual meteor shower from the International Meteor Organization's working list.
///
/// Showers return when the Earth reaches the same solar longitude, so a peak can be
/// predicted for any year from one table. Radiant positions are J2000 and drift each
/// day; the daily drift is taken from the IMO's radiant ephemeris.
struct MeteorShower: Identifiable, Hashable, Sendable {
    enum Kind: Sendable {
        /// Visible at night, with a zenithal hourly rate.
        case night
        /// Rates vary from year to year; outbursts are possible.
        case variable
        /// The radiant is close to the sun, so it can only be detected by radio.
        case daytime
    }

    /// IAU three-letter code.
    let code: String
    let name: String
    let kind: Kind
    /// First and last days of activity, as (month, day).
    let start: (month: Int, day: Int)
    let end: (month: Int, day: Int)
    /// Solar longitude of the maximum, degrees (J2000).
    let peakLongitude: Double
    /// Radiant at the maximum, degrees.
    let rightAscension: Double
    let declination: Double
    /// Radiant drift, degrees per day.
    let rightAscensionDrift: Double
    let declinationDrift: Double
    /// Geocentric entry velocity, km/s.
    let velocity: Double
    /// Typical zenithal hourly rate at the maximum; nil when it varies or is radio only.
    let zhr: Double?
    /// How fast activity falls away before and after the maximum: the ZHR drops by a factor
    /// of ten for every 1/B degrees of solar longitude.
    let riseSlope: Double
    let fallSlope: Double

    var id: String { code }

    static func == (lhs: MeteorShower, rhs: MeteorShower) -> Bool { lhs.code == rhs.code }
    func hash(into hasher: inout Hasher) { hasher.combine(code) }

    var zhrText: String? {
        guard let zhr else { return nil }
        return zhr >= 50 ? "\(Int(zhr))+" : "\(Int(zhr))"
    }
}

extension MeteorShower {
    /// From the IMO Meteor Shower Calendar 2027, tables 5–7. Showers with a ZHR of 3 or
    /// less are left out unless they are known for outbursts. The antihelion source has
    /// no single radiant and is left out too.
    static let all: [MeteorShower] = [
        .init(code: "QUA", name: "Quadrantids", kind: .night, start: (12, 28), end: (1, 12), peakLongitude: 283.15,
              rightAscension: 230, declination: 49, rightAscensionDrift: 0.6, declinationDrift: -0.2,
              velocity: 41, zhr: 80, riseSlope: 1.8, fallSlope: 1.8),
        .init(code: "LYR", name: "April Lyrids", kind: .night, start: (4, 14), end: (4, 30), peakLongitude: 32.32,
              rightAscension: 271, declination: 34, rightAscensionDrift: 1.1, declinationDrift: 0,
              velocity: 49, zhr: 18, riseSlope: 0.35, fallSlope: 0.35),
        .init(code: "PPU", name: "π-Puppids", kind: .variable, start: (4, 15), end: (4, 28), peakLongitude: 33.5,
              rightAscension: 110, declination: -45, rightAscensionDrift: 0.5, declinationDrift: -0.1,
              velocity: 18, zhr: nil, riseSlope: 0.5, fallSlope: 0.5),
        .init(code: "APS", name: "April Piscids", kind: .daytime, start: (4, 20), end: (4, 25), peakLongitude: 32.6,
              rightAscension: 5, declination: 5, rightAscensionDrift: 0, declinationDrift: 0,
              velocity: 29, zhr: nil, riseSlope: 0.5, fallSlope: 0.5),
        .init(code: "ETA", name: "η-Aquariids", kind: .night, start: (4, 19), end: (5, 28), peakLongitude: 45.5,
              rightAscension: 338, declination: -1, rightAscensionDrift: 0.85, declinationDrift: 0.4,
              velocity: 66, zhr: 50, riseSlope: 0.08, fallSlope: 0.08),
        .init(code: "NOC", name: "Northern ω-Cetids", kind: .daytime, start: (5, 1), end: (5, 17), peakLongitude: 45.5,
              rightAscension: 9, declination: 17, rightAscensionDrift: 0, declinationDrift: 0,
              velocity: 36, zhr: nil, riseSlope: 0.15, fallSlope: 0.15),
        .init(code: "OCE", name: "Southern ω-Cetids", kind: .daytime, start: (5, 1), end: (5, 17), peakLongitude: 45.5,
              rightAscension: 20, declination: -6, rightAscensionDrift: 0, declinationDrift: 0,
              velocity: 37, zhr: nil, riseSlope: 0.15, fallSlope: 0.15),
        .init(code: "SMA", name: "Southern May Arietids", kind: .daytime, start: (5, 1), end: (5, 17), peakLongitude: 47.1,
              rightAscension: 28, declination: 8, rightAscensionDrift: 0, declinationDrift: 0,
              velocity: 28, zhr: nil, riseSlope: 0.15, fallSlope: 0.15),
        .init(code: "ARI", name: "Daytime Arietids", kind: .daytime, start: (5, 14), end: (6, 24), peakLongitude: 76.7,
              rightAscension: 43, declination: 24, rightAscensionDrift: 1.0, declinationDrift: 0,
              velocity: 38, zhr: 30, riseSlope: 0.1, fallSlope: 0.1),
        .init(code: "ZPE", name: "Daytime ζ-Perseids", kind: .daytime, start: (5, 30), end: (6, 20), peakLongitude: 78.6,
              rightAscension: 67, declination: 23, rightAscensionDrift: 1.1, declinationDrift: 0,
              velocity: 29, zhr: nil, riseSlope: 0.12, fallSlope: 0.12),
        .init(code: "JBO", name: "June Boötids", kind: .variable, start: (6, 22), end: (7, 2), peakLongitude: 90.3,
              rightAscension: 221, declination: 48, rightAscensionDrift: 0.1, declinationDrift: -0.1,
              velocity: 18, zhr: nil, riseSlope: 0.5, fallSlope: 0.5),
        .init(code: "BTA", name: "Daytime β-Taurids", kind: .daytime, start: (6, 15), end: (7, 5), peakLongitude: 94,
              rightAscension: 82, declination: 20, rightAscensionDrift: 0.8, declinationDrift: 0.4,
              velocity: 29, zhr: nil, riseSlope: 0.12, fallSlope: 0.12),
        .init(code: "CAP", name: "α-Capricornids", kind: .night, start: (7, 3), end: (8, 15), peakLongitude: 128,
              rightAscension: 307, declination: -10, rightAscensionDrift: 0.9, declinationDrift: 0.27,
              velocity: 23, zhr: 5, riseSlope: 0.07, fallSlope: 0.07),
        .init(code: "SDA", name: "Southern δ-Aquariids", kind: .night, start: (7, 12), end: (8, 23), peakLongitude: 128,
              rightAscension: 340, declination: -16, rightAscensionDrift: 0.75, declinationDrift: 0.2,
              velocity: 41, zhr: 25, riseSlope: 0.09, fallSlope: 0.09),
        .init(code: "PER", name: "Perseids", kind: .night, start: (7, 17), end: (8, 24), peakLongitude: 140.0,
              rightAscension: 48, declination: 58, rightAscensionDrift: 1.35, declinationDrift: 0.12,
              velocity: 59, zhr: 110, riseSlope: 0.2, fallSlope: 0.4),
        .init(code: "AUR", name: "Aurigids", kind: .night, start: (8, 28), end: (9, 5), peakLongitude: 158.6,
              rightAscension: 91, declination: 39, rightAscensionDrift: 1.1, declinationDrift: 0,
              velocity: 66, zhr: 6, riseSlope: 1.0, fallSlope: 1.0),
        .init(code: "SPE", name: "September ε-Perseids", kind: .night, start: (9, 5), end: (9, 21), peakLongitude: 166.7,
              rightAscension: 48, declination: 40, rightAscensionDrift: 1.05, declinationDrift: 0.05,
              velocity: 64, zhr: 8, riseSlope: 0.5, fallSlope: 0.5),
        .init(code: "KLE", name: "Daytime κ-Leonids", kind: .daytime, start: (9, 20), end: (9, 30), peakLongitude: 183,
              rightAscension: 162, declination: 15, rightAscensionDrift: 0, declinationDrift: 0,
              velocity: 44, zhr: nil, riseSlope: 0.3, fallSlope: 0.3),
        .init(code: "DSX", name: "Daytime Sextantids", kind: .daytime, start: (9, 20), end: (10, 6), peakLongitude: 188,
              rightAscension: 156, declination: -2, rightAscensionDrift: 0.8, declinationDrift: 0,
              velocity: 32, zhr: 5, riseSlope: 0.15, fallSlope: 0.15),
        .init(code: "DRA", name: "Draconids", kind: .variable, start: (10, 6), end: (10, 10), peakLongitude: 195.4,
              rightAscension: 263, declination: 56, rightAscensionDrift: 0, declinationDrift: 0,
              velocity: 20, zhr: nil, riseSlope: 1.5, fallSlope: 1.5),
        .init(code: "ORI", name: "Orionids", kind: .night, start: (10, 2), end: (11, 7), peakLongitude: 208,
              rightAscension: 95, declination: 16, rightAscensionDrift: 0.7, declinationDrift: 0.08,
              velocity: 66, zhr: 20, riseSlope: 0.12, fallSlope: 0.12),
        .init(code: "STA", name: "Southern Taurids", kind: .night, start: (9, 20), end: (11, 20), peakLongitude: 223,
              rightAscension: 52, declination: 15, rightAscensionDrift: 0.8, declinationDrift: 0.13,
              velocity: 27, zhr: 7, riseSlope: 0.03, fallSlope: 0.03),
        .init(code: "NTA", name: "Northern Taurids", kind: .night, start: (10, 20), end: (12, 10), peakLongitude: 230,
              rightAscension: 58, declination: 22, rightAscensionDrift: 0.9, declinationDrift: 0.15,
              velocity: 29, zhr: 5, riseSlope: 0.03, fallSlope: 0.03),
        .init(code: "LEO", name: "Leonids", kind: .night, start: (11, 6), end: (11, 30), peakLongitude: 235.27,
              rightAscension: 152, declination: 22, rightAscensionDrift: 0.65, declinationDrift: -0.3,
              velocity: 71, zhr: 15, riseSlope: 0.4, fallSlope: 0.4),
        .init(code: "AMO", name: "α-Monocerotids", kind: .variable, start: (11, 15), end: (11, 25), peakLongitude: 239.32,
              rightAscension: 117, declination: 1, rightAscensionDrift: 0, declinationDrift: 0,
              velocity: 65, zhr: nil, riseSlope: 1.5, fallSlope: 1.5),
        .init(code: "PHO", name: "Phoenicids", kind: .variable, start: (11, 20), end: (12, 5), peakLongitude: 249.5,
              rightAscension: 8, declination: -27, rightAscensionDrift: 0, declinationDrift: 0,
              velocity: 15, zhr: nil, riseSlope: 0.5, fallSlope: 0.5),
        .init(code: "AND", name: "Andromedids", kind: .night, start: (11, 12), end: (12, 10), peakLongitude: 254,
              rightAscension: 25, declination: 51, rightAscensionDrift: 0, declinationDrift: 0,
              velocity: 18, zhr: 5, riseSlope: 0.1, fallSlope: 0.1),
        .init(code: "PUP", name: "Puppid-Velids", kind: .night, start: (12, 1), end: (12, 15), peakLongitude: 255,
              rightAscension: 123, declination: -45, rightAscensionDrift: 0, declinationDrift: 0,
              velocity: 44, zhr: 10, riseSlope: 0.1, fallSlope: 0.1),
        .init(code: "HYD", name: "σ-Hydrids", kind: .night, start: (12, 3), end: (12, 20), peakLongitude: 257,
              rightAscension: 125, declination: 2, rightAscensionDrift: 0.8, declinationDrift: -0.2,
              velocity: 58, zhr: 7, riseSlope: 0.15, fallSlope: 0.15),
        .init(code: "GEM", name: "Geminids", kind: .night, start: (12, 4), end: (12, 20), peakLongitude: 262.2,
              rightAscension: 112, declination: 33, rightAscensionDrift: 1.0, declinationDrift: -0.07,
              velocity: 35, zhr: 150, riseSlope: 0.39, fallSlope: 0.81),
        .init(code: "URS", name: "Ursids", kind: .night, start: (12, 17), end: (12, 26), peakLongitude: 270.7,
              rightAscension: 217, declination: 76, rightAscensionDrift: 0, declinationDrift: -0.4,
              velocity: 33, zhr: 10, riseSlope: 0.8, fallSlope: 0.8),
        .init(code: "ACE", name: "α-Centaurids", kind: .night, start: (1, 31), end: (2, 20), peakLongitude: 319.4,
              rightAscension: 211, declination: -58, rightAscensionDrift: 1.25, declinationDrift: -0.3,
              velocity: 58, zhr: 6, riseSlope: 0.3, fallSlope: 0.3),
    ]
}

/// One shower's maximum in a particular year, with its activity window.
struct MeteorPeak: Identifiable, Hashable, Sendable {
    let shower: MeteorShower
    let peak: Date
    let start: Date
    let end: Date

    var id: String { "\(shower.code)-\(Int(peak.timeIntervalSince1970))" }

    func isActive(at date: Date) -> Bool { (start...end).contains(date) }

    /// The radiant, drifted from its position at the maximum.
    func radiant(at date: Date) -> (rightAscension: Double, declination: Double) {
        let clamped = min(max(date, start), end)
        let days = clamped.timeIntervalSince(peak) / 86400
        let ra = (shower.rightAscension + shower.rightAscensionDrift * days).normalizedDegrees
        return (ra, shower.declination + shower.declinationDrift * days)
    }

    /// Elevation and azimuth of the radiant, degrees.
    func radiantPosition(from point: Coordinate, at date: Date) -> Sky.Horizontal {
        let radiant = radiant(at: date)
        return Sky.horizontal(rightAscension: radiant.rightAscension, declination: radiant.declination, from: point, at: date)
    }

    /// The rate an observer would see with the radiant overhead under a dark sky,
    /// from a simple exponential activity profile. A rough guide only.
    func estimatedZHR(at date: Date) -> Double? {
        guard let zhr = shower.zhr, isActive(at: date) else { return nil }
        var offset = Sky.solarLongitude(at: date) - shower.peakLongitude
        offset = (offset + 540).truncatingRemainder(dividingBy: 360) - 180
        let slope = offset < 0 ? shower.riseSlope : shower.fallSlope
        return zhr * pow(10, -slope * abs(offset))
    }

    /// The highest the radiant gets from a latitude, ignoring drift.
    func maximumElevation(latitude: Double) -> Double {
        90 - abs(latitude - shower.declination)
    }

    /// Hourly samples of radiant elevation.
    func elevations(from point: Coordinate, start: Date, hours: Int = 24, step: TimeInterval = 900) -> [Sample] {
        stride(from: 0, through: Double(hours) * 3600, by: step).map { offset in
            let date = start.addingTimeInterval(offset)
            return Sample(date: date, value: radiantPosition(from: point, at: date).elevation)
        }
    }

    /// Spans within the samples where the radiant is above `threshold` degrees.
    static func windows(_ samples: [Sample], above threshold: Double) -> [ClosedRange<Date>] {
        var windows: [ClosedRange<Date>] = []
        var opened: Date?
        for sample in samples {
            if sample.value >= threshold {
                if opened == nil { opened = sample.date }
            } else if let begin = opened {
                windows.append(begin...sample.date)
                opened = nil
            }
        }
        if let begin = opened, let last = samples.last { windows.append(begin...last.date) }
        return windows
    }
}

enum MeteorCalendar {
    /// Each shower's maximum that is next to come or under way at `date`, soonest first.
    /// A shower stays listed until its activity ends.
    static func peaks(around date: Date, showers: [MeteorShower] = MeteorShower.all) -> [MeteorPeak] {
        showers.compactMap { shower in
            let year = Calendar.utc.component(.year, from: date)
            return (year - 1...year + 1)
                .map { peak(of: shower, inYearOf: $0) }
                .filter { $0.end > date }
                .min { $0.peak < $1.peak }
        }
        .sorted { $0.peak < $1.peak }
    }

    /// The maximum of a shower whose peak falls in, or close to, the given calendar year.
    static func peak(of shower: MeteorShower, inYearOf year: Int) -> MeteorPeak {
        // Find the crossing nearest the first of July, so the year the peak lands in is unambiguous.
        let midyear = Calendar.utc.date(from: DateComponents(year: year, month: 7, day: 1))!
        let peak = Sky.date(ofSolarLongitude: shower.peakLongitude, near: midyear)
        let peakYear = Calendar.utc.component(.year, from: peak)

        func day(_ monthDay: (month: Int, day: Int), endOfDay: Bool) -> Date {
            // A window that wraps past New Year starts in the previous year or ends in the next.
            var y = peakYear
            let peakMonth = Calendar.utc.component(.month, from: peak)
            if monthDay.month == 12 && peakMonth == 1 { y -= 1 }
            if monthDay.month == 1 && peakMonth == 12 { y += 1 }
            let start = Calendar.utc.date(from: DateComponents(year: y, month: monthDay.month, day: monthDay.day))!
            return endOfDay ? start.addingTimeInterval(86400 - 1) : start
        }
        return MeteorPeak(shower: shower, peak: peak, start: min(day(shower.start, endOfDay: false), peak),
                          end: max(day(shower.end, endOfDay: true), peak))
    }
}

/// Low-precision positions of the sun and moon (Meeus, Astronomical Algorithms),
/// good to about a hundredth of a degree for the sun and a degree for the moon.
enum Sky {
    struct Horizontal: Sendable {
        let elevation: Double
        let azimuth: Double
    }

    static func julianDay(_ date: Date) -> Double {
        date.timeIntervalSince1970 / 86400 + 2_440_587.5
    }

    /// Geometric solar longitude referred to the J2000 equinox, as the IMO uses, degrees.
    static func solarLongitude(at date: Date) -> Double {
        let t = (julianDay(date) - 2_451_545) / 36525
        let meanLongitude = 280.46646 + 36000.76983 * t + 0.0003032 * t * t
        let anomaly = (357.52911 + 35999.05029 * t - 0.0001537 * t * t).radians
        let center = (1.914602 - 0.004817 * t - 0.000014 * t * t) * sin(anomaly)
            + (0.019993 - 0.000101 * t) * sin(2 * anomaly)
            + 0.000289 * sin(3 * anomaly)
        // Precess from the equinox of date back to J2000.
        return (meanLongitude + center - 1.397 * t).normalizedDegrees
    }

    /// When the sun reaches a J2000 solar longitude, within half a year of `date`.
    static func date(ofSolarLongitude target: Double, near date: Date) -> Date {
        var guess = date
        for _ in 0..<6 {
            var difference = target - solarLongitude(at: guess)
            difference = (difference + 540).truncatingRemainder(dividingBy: 360) - 180
            guess.addTimeInterval(difference / 0.985_647 * 86400)
            if abs(difference) < 1e-6 { break }
        }
        return guess
    }

    /// Greenwich mean sidereal time, degrees.
    static func siderealTime(at date: Date) -> Double {
        let days = julianDay(date) - 2_451_545
        let t = days / 36525
        return (280.46061837 + 360.98564736629 * days + 0.000387933 * t * t).normalizedDegrees
    }

    static func horizontal(rightAscension: Double, declination: Double, from point: Coordinate, at date: Date) -> Horizontal {
        let hourAngle = (siderealTime(at: date) + point.longitude - rightAscension).radians
        let latitude = point.latitude.radians, dec = declination.radians
        let sinElevation = sin(latitude) * sin(dec) + cos(latitude) * cos(dec) * cos(hourAngle)
        let elevation = asin(min(max(sinElevation, -1), 1))
        // Azimuth measured from north through east.
        let azimuth = atan2(-sin(hourAngle) * cos(dec), cos(latitude) * sin(dec) - sin(latitude) * cos(dec) * cos(hourAngle))
        return Horizontal(elevation: elevation.degrees, azimuth: azimuth.degrees.normalizedDegrees)
    }

    struct MoonPhase: Sendable {
        /// Fraction of the disk lit, 0–1.
        let illumination: Double
        let waxing: Bool

        var name: String {
            switch illumination {
            case ..<0.03: "New Moon"
            case 0.97...: "Full Moon"
            case 0.47..<0.53: waxing ? "First Quarter" : "Last Quarter"
            case ..<0.5: waxing ? "Waxing Crescent" : "Waning Crescent"
            default: waxing ? "Waxing Gibbous" : "Waning Gibbous"
            }
        }

        var symbol: String {
            switch illumination {
            case ..<0.03: "moonphase.new.moon"
            case 0.97...: "moonphase.full.moon"
            case 0.47..<0.53: waxing ? "moonphase.first.quarter" : "moonphase.last.quarter"
            case ..<0.5: waxing ? "moonphase.waxing.crescent" : "moonphase.waning.crescent"
            default: waxing ? "moonphase.waxing.gibbous" : "moonphase.waning.gibbous"
            }
        }
    }

    static func moonPhase(at date: Date) -> MoonPhase {
        let t = (julianDay(date) - 2_451_545) / 36525
        let elongation = (297.8501921 + 445267.1114034 * t).normalizedDegrees
        let sunAnomaly = (357.5291092 + 35999.0502909 * t).radians
        let moonAnomaly = (134.9633964 + 477198.8675055 * t).radians
        let d = elongation.radians
        let phaseAngle = 180 - elongation
            - 6.289 * sin(moonAnomaly)
            + 2.100 * sin(sunAnomaly)
            - 1.274 * sin(2 * d - moonAnomaly)
            - 0.658 * sin(2 * d)
            - 0.214 * sin(2 * moonAnomaly)
            - 0.110 * sin(d)
        return MoonPhase(illumination: (1 + cos(phaseAngle.radians)) / 2, waxing: elongation < 180)
    }

    /// The 16-point compass name for an azimuth.
    static func compassPoint(_ azimuth: Double) -> String {
        let points = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
        return points[Int((azimuth.normalizedDegrees + 11.25) / 22.5) % 16]
    }
}

extension Double {
    fileprivate var radians: Double { self * .pi / 180 }
    fileprivate var degrees: Double { self * 180 / .pi }
    fileprivate var normalizedDegrees: Double {
        let value = truncatingRemainder(dividingBy: 360)
        return value < 0 ? value + 360 : value
    }
}

/// A local notification about a meteor shower, worked out ahead of time.
struct MeteorReminder: Equatable, Sendable {
    let identifier: String
    let date: Date
    let title: String
    let body: String
}

extension MeteorCalendar {
    /// Showers worth a reminder: the strong night showers and the main daytime radio showers.
    static func isNotable(_ shower: MeteorShower) -> Bool {
        (shower.zhr ?? 0) >= 10 || ["ZPE", "BTA"].contains(shower.code)
    }

    /// Reminders for the notable showers peaking in the next `days` days: one three days
    /// ahead, and one as the peak nears, when the radiant climbs past 20° from the grid
    /// square in the 12 hours before the peak, or else six hours before the peak.
    static func reminders(from now: Date, days: Double = 45, origin: Coordinate?, grid: String?,
                          timeZone: TimeZone = .current) -> [MeteorReminder] {
        let time = Date.FormatStyle(date: .omitted, time: .shortened, timeZone: timeZone)
        let day = Date.FormatStyle(timeZone: timeZone).weekday(.wide).month(.wide).day()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        var reminders: [MeteorReminder] = []
        for peak in peaks(around: now) where isNotable(peak.shower) && peak.peak > now && peak.peak.timeIntervalSince(now) < days * 86400 {
            let shower = peak.shower
            let year = calendar.component(.year, from: peak.peak)
            let rate = shower.zhrText.map { "ZHR about \($0)" } ?? "Radio only"
            let moon = Sky.moonPhase(at: peak.peak)
            let moonText = "Moon \(Int((moon.illumination * 100).rounded()))% lit"

            // Three days ahead, at 9 in the morning local time.
            var components = calendar.dateComponents([.year, .month, .day], from: peak.peak.addingTimeInterval(-3 * 86400))
            components.hour = 9
            if let ahead = calendar.date(from: components), ahead > now {
                let kindText = shower.kind == .daytime ? "Daytime radio shower: good for meteor scatter." : "\(rate), \(moonText.lowercased())."
                reminders.append(MeteorReminder(
                    identifier: "meteor-\(shower.code)-\(year)-ahead",
                    date: ahead,
                    title: "\(shower.name) Peak \(peak.peak.formatted(day))",
                    body: "Maximum expected around \(peak.peak.formatted(time)). \(kindText)"))
            }

            // As the peak nears: when the radiant climbs past 20°, or six hours before.
            var near = peak.peak.addingTimeInterval(-6 * 3600)
            var radiantText = ""
            if let origin, let grid {
                let start = peak.peak.addingTimeInterval(-12 * 3600)
                let samples = peak.elevations(from: origin, start: start, hours: 12, step: 600)
                if let rise = MeteorPeak.windows(samples, above: 20).last?.lowerBound, rise > start {
                    near = rise
                }
                let elevation = peak.radiantPosition(from: origin, at: near).elevation
                if elevation >= 0 {
                    radiantText = " The radiant is \(Int(elevation.rounded()))° up from \(grid)."
                } else if let rises = MeteorPeak.windows(peak.elevations(from: origin, start: near, hours: 12, step: 600), above: 0).first?.lowerBound {
                    radiantText = " The radiant rises from \(grid) at \(rises.formatted(time))."
                } else {
                    radiantText = " The radiant stays below the horizon from \(grid) around the peak."
                }
            }
            if near > now {
                reminders.append(MeteorReminder(
                    identifier: "meteor-\(shower.code)-\(year)-near",
                    date: near,
                    title: "\(shower.name) Nearing Peak",
                    body: "Maximum around \(peak.peak.formatted(time)), \(rate).\(radiantText)"))
            }
        }
        return reminders.sorted { $0.date < $1.date }
    }
}
