import SwiftUI

enum Level: Sendable {
    case good, moderate, elevated, severe

    var color: Color {
        switch self {
        case .good: .green
        case .moderate: .yellow
        case .elevated: .orange
        case .severe: .red
        }
    }
}

/// One row of a metric's reference scale. A value belongs to the first band whose `upper` exceeds it.
struct ScaleBand: Identifiable {
    let upper: Double
    let range: String
    let label: String
    let level: Level
    var id: String { range }
}

/// The indices that drive HF propagation models.
enum Metric: String, CaseIterable, Identifiable {
    case sfi, ssn, smoothedSSN, xray, kp, aIndex, dst, wind, bz, protons

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sfi: "Solar Flux"
        case .ssn: "Sunspot Number"
        case .smoothedSSN: "Smoothed SSN"
        case .xray: "X-Ray Flux"
        case .kp: "K Index"
        case .aIndex: "A Index"
        case .dst: "Dst Index"
        case .wind: "Solar Wind"
        case .bz: "Bz"
        case .protons: "Proton Flux"
        }
    }

    var symbol: String {
        switch self {
        case .sfi: "sun.max.fill"
        case .ssn: "circle.dotted.circle"
        case .smoothedSSN: "waveform.path.ecg"
        case .xray: "bolt.fill"
        case .kp: "chart.bar.fill"
        case .aIndex: "calendar.day.timeline.left"
        case .dst: "waveform.path"
        case .wind: "wind"
        case .bz: "arrow.up.and.down"
        case .protons: "atom"
        }
    }

    var unit: String {
        switch self {
        case .sfi: "sfu"
        case .wind: "km/s"
        case .bz, .dst: "nT"
        case .protons: "pfu"
        default: ""
        }
    }

    var chartTitle: String {
        switch self {
        case .sfi: "Daily, Last 6 Weeks"
        case .ssn: "Daily, Last 90 Days"
        case .smoothedSSN: "Predicted Solar Cycle"
        case .xray, .protons: "Last 6 Hours"
        case .kp: "3-Hour, Last 7 Days"
        case .aIndex: "Daily, Last 7 Days"
        case .dst: "Hourly, Last 7 Days"
        case .wind, .bz: "Last 24 Hours"
        }
    }

    /// Width in seconds of one bar; nil for line charts.
    var barSpan: TimeInterval? {
        switch self {
        case .kp: 3 * 3600
        case .aIndex: 24 * 3600
        default: nil
        }
    }

    var about: String {
        switch self {
        case .sfi:
            "The 10.7 cm solar radio flux (F10.7), measured at local noon in Penticton, Canada. It tracks the extreme ultraviolet output that ionizes the F2 layer."
        case .ssn:
            "The daily sunspot number reported by NOAA. It swings widely from day to day as active regions rotate across the solar disk."
        case .smoothedSSN:
            "The 13-month smoothed sunspot number NOAA predicts for this month. It describes where the Sun sits in its 11-year cycle."
        case .xray:
            "Solar X-ray output in the 0.1–0.8 nm band from the GOES satellites, expressed as a flare class from A through X."
        case .kp:
            "The planetary K index summarizes disturbance of Earth’s magnetic field over the last three hours, from 0 (calm) to 9 (extreme storm)."
        case .aIndex:
            "The planetary A index averages geomagnetic activity over the last 24 hours on a linear scale, derived from the eight most recent 3-hour K values."
        case .dst:
            "The disturbance storm time index from Kyoto measures how far the ring current around Earth has depressed the magnetic field at the equator. Zero is calm; large negative values mean a storm."
        case .wind:
            "The speed of the solar wind measured upstream of Earth at the L1 point, about an hour before it arrives."
        case .bz:
            "The north–south component of the interplanetary magnetic field at L1. Negative values point south."
        case .protons:
            "The flux of solar protons with energies of 10 MeV and above, measured by GOES in particle flux units."
        }
    }

    var onTheAir: String {
        switch self {
        case .sfi:
            "Higher flux raises the maximum usable frequency. Above about 120, 15 through 10 meters open reliably in daylight; below 80, activity moves to 20 meters and down. Models such as VOACAP and ITURHFProp accept flux or sunspot number as their solar input."
        case .ssn:
            "A rising sunspot number usually means better high-band conditions a few days out. For path predictions, use the smoothed value rather than the daily count."
        case .smoothedSSN:
            "This is the solar input VOACAP, ITURHFProp and other monthly-median models expect. Entering the daily sunspot number instead overstates the swings in predicted MUF."
        case .xray:
            "Flares of class M and above increase D-layer absorption on the sunlit side of Earth within minutes, fading or blacking out the lower HF bands first. The background level also hints at overall ionization."
        case .kp:
            "At 0 to 2, paths are stable. From 4 upward, MUFs drop and polar and high-latitude paths become weak and fluttery. Storm levels can close HF for hours while opening VHF aurora."
        case .aIndex:
            "A sustained A index under 8 with good solar flux gives the best DX conditions. Values above 30 mean the ionosphere is still recovering from a storm, especially on the low bands."
        case .dst:
            "Dst shows how deep a storm is and how far recovery has come, which K does not. The ionosphere, and the higher bands with it, typically stay depressed until Dst has climbed most of the way back toward zero."
        case .wind:
            "Fast wind streams from coronal holes stir the geomagnetic field. Speeds above 500 km/s often precede a rising K index, especially when Bz turns south."
        case .bz:
            "When Bz points south it couples with Earth’s field and lets energy in. A sustained reading below −5 nT commonly leads to a rising K index and degraded HF within the hour."
        case .protons:
            "Above 10 pfu, protons funnel into the polar caps and absorb HF signals there. Expect transpolar paths to fade or vanish until the event ends."
        }
    }

    var scale: [ScaleBand] {
        switch self {
        case .sfi:
            [
                ScaleBand(upper: 80, range: "Below 80", label: "Low", level: .elevated),
                ScaleBand(upper: 120, range: "80–119", label: "Moderate", level: .moderate),
                ScaleBand(upper: 200, range: "120–199", label: "High", level: .good),
                ScaleBand(upper: .infinity, range: "200 and above", label: "Very High", level: .good),
            ]
        case .ssn, .smoothedSSN:
            [
                ScaleBand(upper: 30, range: "Below 30", label: "Low", level: .elevated),
                ScaleBand(upper: 80, range: "30–79", label: "Moderate", level: .moderate),
                ScaleBand(upper: 150, range: "80–149", label: "High", level: .good),
                ScaleBand(upper: .infinity, range: "150 and above", label: "Very High", level: .good),
            ]
        case .xray:
            [
                ScaleBand(upper: 1e-5, range: "A, B, C", label: "Normal", level: .good),
                ScaleBand(upper: 5e-5, range: "M1–M4", label: "Minor Blackout", level: .moderate),
                ScaleBand(upper: 1e-4, range: "M5–M9", label: "Moderate Blackout", level: .elevated),
                ScaleBand(upper: .infinity, range: "X", label: "Strong Blackout", level: .severe),
            ]
        case .kp:
            [
                ScaleBand(upper: 3, range: "0–2", label: "Quiet", level: .good),
                ScaleBand(upper: 4, range: "3", label: "Unsettled", level: .moderate),
                ScaleBand(upper: 5, range: "4", label: "Active", level: .elevated),
                ScaleBand(upper: .infinity, range: "5–9", label: "Storm", level: .severe),
            ]
        case .aIndex:
            [
                ScaleBand(upper: 8, range: "0–7", label: "Quiet", level: .good),
                ScaleBand(upper: 16, range: "8–15", label: "Unsettled", level: .moderate),
                ScaleBand(upper: 30, range: "16–29", label: "Active", level: .elevated),
                ScaleBand(upper: .infinity, range: "30 and above", label: "Storm", level: .severe),
            ]
        case .dst:
            [
                ScaleBand(upper: -100, range: "Below −100", label: "Intense Storm", level: .severe),
                ScaleBand(upper: -50, range: "−100 to −50", label: "Moderate Storm", level: .elevated),
                ScaleBand(upper: -30, range: "−50 to −30", label: "Weak Storm", level: .moderate),
                ScaleBand(upper: .infinity, range: "Above −30", label: "Quiet", level: .good),
            ]
        case .wind:
            [
                ScaleBand(upper: 500, range: "Below 500", label: "Normal", level: .good),
                ScaleBand(upper: 600, range: "500–599", label: "Elevated", level: .moderate),
                ScaleBand(upper: 800, range: "600–799", label: "High", level: .elevated),
                ScaleBand(upper: .infinity, range: "800 and above", label: "Very High", level: .severe),
            ]
        case .bz:
            [
                ScaleBand(upper: -10, range: "Below −10", label: "Strongly South", level: .severe),
                ScaleBand(upper: -5, range: "−10 to −5", label: "South", level: .elevated),
                ScaleBand(upper: 0, range: "−5 to 0", label: "Slightly South", level: .moderate),
                ScaleBand(upper: .infinity, range: "0 and above", label: "North", level: .good),
            ]
        case .protons:
            [
                ScaleBand(upper: 10, range: "Below 10", label: "Normal", level: .good),
                ScaleBand(upper: 100, range: "10–99", label: "Minor Storm", level: .moderate),
                ScaleBand(upper: 1000, range: "100–999", label: "Moderate Storm", level: .elevated),
                ScaleBand(upper: .infinity, range: "1,000 and above", label: "Strong Storm", level: .severe),
            ]
        }
    }

    func band(for value: Double) -> ScaleBand {
        let bands = scale
        return bands.first { value < $0.upper } ?? bands[bands.count - 1]
    }

    func format(_ value: Double) -> String {
        switch self {
        case .xray:
            Metric.flareClass(value)
        case .kp:
            value.formatted(.number.precision(.fractionLength(1)))
        case .bz, .dst:
            // A true minus sign, and no "−0".
            value.rounded() == 0 ? "0" : (value < 0 ? "−" : "+") + abs(value).formatted(.number.precision(.fractionLength(0)))
        case .protons:
            value < 10
                ? value.formatted(.number.precision(.fractionLength(1)))
                : value.formatted(.number.precision(.fractionLength(0)))
        default:
            value.formatted(.number.precision(.fractionLength(0)))
        }
    }

    static func flareClass(_ flux: Double) -> String {
        let classes: [(letter: String, base: Double)] = [("X", 1e-4), ("M", 1e-5), ("C", 1e-6), ("B", 1e-7), ("A", 1e-8)]
        let match = classes.first { flux >= $0.base } ?? classes[classes.count - 1]
        return match.letter + (flux / match.base).formatted(.number.precision(.fractionLength(1)))
    }
}

extension Snapshot {
    func value(_ metric: Metric) -> Double? {
        switch metric {
        case .sfi: sfiSeries.last?.value
        case .ssn: ssnSeries.last?.value
        case .smoothedSSN: smoothedSSN
        case .xray: xray.last?.value
        case .kp: kpSeries.last?.value
        case .aIndex: aIndex
        case .dst: dstSeries.last?.value
        case .wind: windSpeed
        case .bz: bz
        case .protons: protons.last?.value
        }
    }

    func date(_ metric: Metric) -> Date? {
        switch metric {
        case .sfi: sfiSeries.last?.date
        case .ssn: ssnSeries.last?.date
        case .smoothedSSN: smoothedSSNDate
        case .xray: xray.last?.date
        case .kp, .aIndex: kpSeries.last?.date
        case .dst: dstSeries.last?.date
        case .wind: windDate
        case .bz: magDate
        case .protons: protons.last?.date
        }
    }

    func series(_ metric: Metric) -> [Sample] {
        switch metric {
        case .sfi: sfiSeries
        case .ssn: ssnSeries
        case .smoothedSSN: cycle
        case .xray: xray
        case .kp: kpSeries
        case .aIndex: aDaily
        case .dst: dstSeries
        case .wind: windSeries
        case .bz: bzSeries
        case .protons: protons
        }
    }
}
