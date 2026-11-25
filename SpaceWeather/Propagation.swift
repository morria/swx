import SwiftUI

enum BandRating: Int {
    case poor, fair, good

    var label: String {
        switch self {
        case .poor: "Poor"
        case .fair: "Fair"
        case .good: "Good"
        }
    }

    var color: Color {
        switch self {
        case .poor: .red
        case .fair: .yellow
        case .good: .green
        }
    }

    func lowered(by steps: Int) -> BandRating {
        BandRating(rawValue: max(0, rawValue - steps)) ?? .poor
    }
}

struct BandEstimate: Identifiable {
    let name: String
    let day: BandRating
    let night: BandRating
    var id: String { name }
}

struct Headline {
    let title: String
    let detail: String
}

/// Rule-of-thumb HF outlook from solar flux, Kp and X-ray flux.
/// This is a general indication, not a path prediction.
extension Snapshot {
    var bandEstimates: [BandEstimate]? {
        guard let sfi = value(.sfi) else { return nil }
        let kp = value(.kp) ?? 0
        let xray = value(.xray) ?? 0

        // Geomagnetic storms depress MUFs everywhere; flares absorb on the sunlit side only.
        let storm = kp >= 7 ? 2 : (kp >= 5 ? 1 : 0)
        let flare = xray >= 1e-4 ? 2 : (xray >= 1e-5 ? 1 : 0)

        func rate(_ value: Double, good: Double, fair: Double) -> BandRating {
            value >= good ? .good : (value >= fair ? .fair : .poor)
        }

        let rows: [(String, BandRating, BandRating)] = [
            // Daytime D-layer absorption limits the low bands; they come alive at night.
            ("80–40 m", sfi < 100 ? .fair : .poor, kp >= 4 ? .fair : .good),
            ("30–20 m", rate(sfi, good: 90, fair: 0), rate(sfi, good: 120, fair: 80)),
            ("17–15 m", rate(sfi, good: 120, fair: 90), rate(sfi, good: .infinity, fair: 150)),
            ("12–10 m", rate(sfi, good: 150, fair: 110), rate(sfi, good: .infinity, fair: 200)),
        ]
        return rows.map { name, day, night in
            BandEstimate(name: name, day: day.lowered(by: storm + flare), night: night.lowered(by: storm))
        }
    }

    var headline: Headline? {
        guard let sfi = value(.sfi) else { return nil }
        let kp = value(.kp) ?? 0
        let xray = value(.xray) ?? 0
        let protons = value(.protons) ?? 0

        let flux = "Solar flux is \(Metric.sfi.band(for: sfi).label.lowercased()) at \(Metric.sfi.format(sfi))"
        let field = "the geomagnetic field is \(Metric.kp.band(for: kp).label.lowercased())"

        if kp >= 5 {
            return Headline(title: "Geomagnetic Storm", detail: "Kp is \(Metric.kp.format(kp)). Expect depressed MUFs and weak high-latitude paths.")
        }
        if xray >= 1e-5 {
            return Headline(title: "Radio Blackout", detail: "An \(Metric.flareClass(xray)) flare is absorbing the lower HF bands on the sunlit side of Earth.")
        }
        if protons >= 10 {
            return Headline(title: "Radiation Storm", detail: "Elevated solar protons are absorbing HF signals on polar paths.")
        }
        if kp >= 4 {
            return Headline(title: "Unsettled Conditions", detail: "\(flux), but \(field).")
        }
        if sfi >= 120 {
            return Headline(title: "Good HF Conditions", detail: "\(flux) and \(field). The high bands should be open in daylight.")
        }
        if sfi >= 80 {
            return Headline(title: "Fair HF Conditions", detail: "\(flux) and \(field). Best results on 20 meters and nearby bands.")
        }
        return Headline(title: "Low-Band Conditions", detail: "\(flux) and \(field). Look to 40 meters and below.")
    }
}
