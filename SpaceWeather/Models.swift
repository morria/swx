import Foundation

struct Sample: Identifiable, Hashable, Sendable {
    let date: Date
    let value: Double
    var id: Date { date }
}

struct KpForecast: Identifiable, Sendable {
    let date: Date
    let kp: Double
    let predicted: Bool
    var id: Date { date }
}

/// One day of the NOAA R/S/G scales product.
struct ScaleDay: Sendable {
    var date: Date?
    var r: Int?
    var s: Int?
    var g: Int?
    var rMinorProbability: Int?
    var rMajorProbability: Int?
    var sProbability: Int?
}

/// One minute of solar wind as it arrives at Earth.
struct WindPoint: Sendable {
    let date: Date
    let speed: Double?
    let bz: Double?
}

struct Flare: Identifiable, Sendable {
    let begin: Date
    let peak: Date
    let end: Date?
    let peakClass: String
    /// Peak long-channel X-ray flux, W/m².
    let peakFlux: Double
    var id: Date { begin }
}

struct OutlookDay: Identifiable, Sendable {
    let date: Date
    var ap: Double?
    var f107: Double?
    var id: Date { date }
}

/// Everything the app shows, assembled from one round of SWPC requests.
struct Snapshot: Sendable {
    var fetched = Date()

    /// Daily noon (20:00 UTC) Penticton 10.7 cm flux, oldest first.
    var sfiSeries: [Sample] = []
    var sfi90DayMean: Double?

    /// Daily SWPC sunspot number, oldest first.
    var ssnSeries: [Sample] = []
    /// Predicted 13-month smoothed sunspot number for the current month.
    var smoothedSSN: Double?
    var smoothedSSNDate: Date?
    var cycle: [Sample] = []

    /// Observed 3-hour planetary K index, oldest first.
    var kpSeries: [Sample] = []
    /// Daily planetary A index derived from the 3-hour values.
    var aDaily: [Sample] = []
    /// Mean of the last eight 3-hour a values.
    var aIndex: Double?
    var kpForecast: [KpForecast] = []

    /// GOES long-channel (0.1–0.8 nm) X-ray flux, W/m².
    var xray: [Sample] = []
    /// GOES ≥10 MeV integral proton flux, pfu.
    var protons: [Sample] = []

    var windSpeed: Double?
    var windDate: Date?
    var bt: Double?
    var bz: Double?
    var magDate: Date?
    /// Minute-by-minute solar wind for the last 24 hours, kept between refreshes.
    var windPoints: [WindPoint] = []
    var windPointsFetched: Date?
    /// Five-minute means of the above.
    var windSeries: [Sample] = []
    var bzSeries: [Sample] = []

    /// Hourly Dst index from Kyoto, nT.
    var dstSeries: [Sample] = []
    /// X-ray flares of the last seven days, newest first.
    var flares: [Flare] = []

    /// Keyed by day offset: 0 is the last 24 hours, 1–3 are forecast days.
    var scales: [Int: ScaleDay] = [:]
    var outlook: [OutlookDay] = []

    var isEmpty: Bool {
        sfiSeries.isEmpty && kpSeries.isEmpty && xray.isEmpty && ssnSeries.isEmpty
    }
}

extension Calendar {
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}
