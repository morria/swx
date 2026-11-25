import SwiftUI

/// Low-precision solar position, good to a few minutes of time.
enum Sun {
    enum Phase {
        case day, greyline, night

        var title: String {
            switch self {
            case .day: "Daylight"
            case .greyline: "Greyline"
            case .night: "Night"
            }
        }

        var tint: Color {
            switch self {
            case .day: .yellow
            case .greyline: .orange
            case .night: .indigo
            }
        }

        var symbol: String {
            switch self {
            case .day: "sun.max.fill"
            case .greyline: "sun.horizon.fill"
            case .night: "moon.stars.fill"
            }
        }

        var advice: String {
            switch self {
            case .day: "D-layer absorption limits the low bands; the higher bands carry the DX."
            case .greyline: "Low-band paths along the terminator are enhanced for a short while."
            case .night: "The low bands are open; the higher bands close as the F layer thins."
            }
        }
    }

    private static func declination(day: Double) -> Double {
        -23.44 * cos(2 * .pi * (day + 10) / 365)
    }

    /// Minutes by which apparent solar time leads mean solar time.
    private static func equationOfTime(day: Double) -> Double {
        let b = 2 * Double.pi * (day - 81) / 364
        return 9.87 * sin(2 * b) - 7.53 * cos(b) - 1.5 * sin(b)
    }

    private static func dayOfYear(_ date: Date) -> Double {
        Double(Calendar.utc.ordinality(of: .day, in: .year, for: date) ?? 1)
    }

    static func subsolarPoint(at date: Date) -> Coordinate {
        let day = dayOfYear(date)
        let hours = date.timeIntervalSince(Calendar.utc.startOfDay(for: date)) / 3600
        return Coordinate(
            latitude: declination(day: day),
            longitude: (12 - hours - equationOfTime(day: day) / 60) * 15
        )
    }

    /// Degrees above the horizon.
    static func elevation(at point: Coordinate, date: Date) -> Double {
        let sun = subsolarPoint(at: date)
        let lat1 = point.latitude * .pi / 180, lat2 = sun.latitude * .pi / 180
        let dLon = (sun.longitude - point.longitude) * .pi / 180
        let cosine = sin(lat1) * sin(lat2) + cos(lat1) * cos(lat2) * cos(dLon)
        return 90 - acos(min(max(cosine, -1), 1)) * 180 / .pi
    }

    /// The greyline is taken as the sun within 6° of the horizon (civil twilight).
    static func phase(at point: Coordinate, date: Date) -> Phase {
        let elevation = elevation(at: point, date: date)
        return elevation >= 6 ? .day : (elevation <= -6 ? .night : .greyline)
    }

    /// The next sunrise and the next sunset after `date`; nil during polar day or night.
    static func nextRiseAndSet(at point: Coordinate, after date: Date) -> (rise: Date, set: Date)? {
        let days = [-86400.0, 0, 86400].compactMap { riseAndSet(at: point, around: date.addingTimeInterval($0)) }
        guard let rise = days.map(\.rise).filter({ $0 > date }).min(),
              let set = days.map(\.set).filter({ $0 > date }).min() else { return nil }
        return (rise, set)
    }

    /// Sunrise and sunset for the solar day nearest `date`; nil during polar day or night.
    static func riseAndSet(at point: Coordinate, around date: Date) -> (rise: Date, set: Date)? {
        let day = dayOfYear(date)
        let noonHours = 12 - point.longitude / 15 - equationOfTime(day: day) / 60
        var noon = Calendar.utc.startOfDay(for: date).addingTimeInterval(noonHours * 3600)
        if noon.timeIntervalSince(date) > 12 * 3600 { noon.addTimeInterval(-86400) }
        if date.timeIntervalSince(noon) > 12 * 3600 { noon.addTimeInterval(86400) }

        let latitude = point.latitude * .pi / 180
        let declination = declination(day: day) * .pi / 180
        // −0.833° allows for refraction and the sun's radius.
        let cosine = (sin(-0.833 * .pi / 180) - sin(latitude) * sin(declination)) / (cos(latitude) * cos(declination))
        guard abs(cosine) <= 1 else { return nil }
        let half = acos(cosine) * 180 / .pi / 15 * 3600
        return (noon.addingTimeInterval(-half), noon.addingTimeInterval(half))
    }
}
