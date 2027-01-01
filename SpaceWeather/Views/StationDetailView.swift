import SwiftUI

/// The station cards on the Now tab, each with its own explanation.
enum StationTopic: String, Hashable {
    case sun, usable, muf, critical, flare

    var title: String {
        switch self {
        case .sun: "Sun"
        case .usable: "Usable Now"
        case .muf: "MUF"
        case .critical: "Critical Frequency"
        case .flare: "Flare Absorption"
        }
    }

    var about: String {
        switch self {
        case .sun:
            "Where the sun is in your sky right now. Daylight, greyline and night each shape the ionosphere differently. Greyline here means the sun is within 6° of the horizon."
        case .usable:
            "The range of frequencies predicted to carry a signal good enough for your chosen mode over a single 3,000 km hop that reflects from the ionosphere above you. The top of the range is the MUF; the bottom is where D-layer absorption and noise swallow the signal."
        case .muf:
            "The maximum usable frequency for a 3,000 km hop reflecting above your station. It is the critical frequency multiplied by a factor of about three that comes from the shallow angle at which the wave meets the F2 layer."
        case .critical:
            "foF2, the highest frequency the F2 layer above you reflects straight back down. Anything higher sent vertically passes through into space. NOAA’s GloTEC model measures it from the electron density at the layer’s peak."
        case .flare:
            "NOAA’s D-RAP model estimates how much extra the D layer above you is absorbing because of solar flares and proton events. The figure is the highest frequency losing at least 1 dB on a vertical path."
        }
    }

    var onTheAir: String {
        switch self {
        case .sun:
            "By day the D layer absorbs the low bands while the F layer supports the high ones. At night the D layer fades, so 160 through 40 meters open up and the MUF falls. Around sunrise and sunset, paths that run along the terminator can be briefly excellent on the low bands."
        case .usable:
            "Bands inside this range are worth trying for contacts out to a few thousand kilometers. Longer paths depend on the ionosphere far from you, so check the band maps for those."
        case .muf:
            "Bands below the MUF can make this hop; the best signals are usually a little under it. Shorter hops have a lower MUF and longer multi-hop paths depend on every reflection point, so treat this as a guide to regional conditions."
        case .critical:
            "This is the limit for NVIS, near-vertical work out to a few hundred kilometers. If foF2 is below 7 MHz, 40 meters skips over nearby stations and 80 meters is the local band."
        case .flare:
            "When this is zero the D layer is behaving normally. During a flare it can rise to 10 MHz or more on the sunlit side within minutes, wiping out the lower bands until the flare subsides. Lower frequencies are hit hardest."
        }
    }
}

struct StationDetailView: View {
    let topic: StationTopic
    @Environment(Station.self) private var station
    @Environment(PathStore.self) private var paths
    @Environment(\.isWide) private var isWide

    var body: some View {
        List {
            Section {
                TimelineView(.periodic(from: .now, by: 60)) { timeline in
                    header(date: timeline.date)
                        .padding(.vertical, 4)
                }
            }

            let rows = rows(date: Date())
            if !rows.isEmpty {
                Section {
                    ForEach(rows, id: \.0) { title, value in
                        LabeledContent(title, value: value)
                    }
                }
            }

            Section("About") {
                Text(topic.about)
            }

            Section {
                Text(topic.onTheAir)
            } header: {
                Text("On the Air")
            } footer: {
                Text(footer)
            }
        }
        .readableWidth(isWide)
        .navigationTitle(topic.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func header(date: Date) -> some View {
        let overhead = paths.overhead
        switch topic {
        case .sun:
            if let coordinate = station.coordinate {
                let phase = Sun.phase(at: coordinate, date: date)
                let elevation = Sun.elevation(at: coordinate, date: date)
                value(phase.title, unit: "", caption: "Sun \(abs(elevation).formatted(.number.precision(.fractionLength(0))))° \(elevation >= 0 ? "above" : "below") the horizon")
            }
        case .usable:
            value(overhead?.usable.map { "\(mhz($0.lowerBound))–\(mhz($0.upperBound))" } ?? "None",
                  unit: overhead?.usable == nil ? "" : "MHz", caption: "\(paths.mode.title) over a 3,000 km hop")
        case .muf:
            value(overhead.map { mhz($0.muf3000) } ?? "—", unit: "MHz", caption: "3,000 km hop")
        case .critical:
            value(overhead.map { mhz($0.foF2) } ?? "—", unit: "MHz", caption: "foF2 above your station")
        case .flare:
            let affected = overhead?.flareAbsorption ?? 0
            value(affected > 0 ? "≤\(mhz(affected))" : "None", unit: affected > 0 ? "MHz" : "",
                  caption: affected > 0 ? "Frequencies affected overhead" : "The D layer is quiet")
        }
    }

    private func value(_ value: String, unit: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value)
                    .font(.system(size: 48, weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(unit)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            Text(caption)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func rows(date: Date) -> [(String, String)] {
        var rows: [(String, String)] = []
        if let grid = station.gridSquare {
            rows.append(("Grid Square", grid))
        }
        switch topic {
        case .sun:
            if let coordinate = station.coordinate,
               let times = Sun.nextRiseAndSet(at: coordinate, after: date) {
                let events = [("Next Sunrise", times.rise), ("Next Sunset", times.set)].sorted { $0.1 < $1.1 }
                rows += events.map { ($0.0, $0.1.localTime) }
            }
        case .usable, .muf, .critical:
            if let overhead = paths.overhead {
                if topic != .muf { rows.append(("MUF, 3,000 km", "\(mhz(overhead.muf3000)) MHz")) }
                if topic != .critical { rows.append(("Critical Frequency", "\(mhz(overhead.foF2)) MHz")) }
                rows.append(("F2 Layer Height", "\(overhead.hmF2.formatted(.number.precision(.fractionLength(0)))) km"))
            }
        case .flare:
            break
        }
        if topic != .sun, let observed = paths.observed {
            rows.append(("Ionosphere Measured", observed.localTime))
        }
        return rows
    }

    private var footer: String {
        switch topic {
        case .sun: "Calculated on this device from your grid square."
        case .flare: "Source: NOAA SWPC D-RAP"
        default: "Source: NOAA SWPC GloTEC, updated every ten minutes. Signal estimates use a simplified model for \(paths.powerText) and simple antennas."
        }
    }

    private func mhz(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(value < 10 ? 1 : 0)))
    }
}
