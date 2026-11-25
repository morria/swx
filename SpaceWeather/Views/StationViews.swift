import SwiftUI

struct BandsCard: View {
    let bands: [BandEstimate]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Card {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                    GridRow {
                        Text("Band")
                        Label("Day", systemImage: "sun.max.fill")
                        Label("Night", systemImage: "moon.fill")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                    ForEach(bands) { band in
                        Divider()
                        GridRow {
                            Text(band.name)
                                .font(.body.weight(.medium))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            StatusLabel(text: band.day.label, color: band.day.color)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            StatusLabel(text: band.night.label, color: band.night.color)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(band.name)
                        .accessibilityValue("Day \(band.day.label), night \(band.night.label)")
                    }
                }
            }
            Text("A general estimate from solar flux, K index and X-ray flux. It is not a prediction for a specific path.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
        }
    }
}

/// Conditions at the operator's own location: the sun, the ionosphere overhead, and each band right now.
struct StationSection: View {
    let coordinate: Coordinate
    let overhead: Overhead?
    let tileMinimum: CGFloat
    @Environment(PathStore.self) private var paths

    private var mode: OperatingMode { paths.mode }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            NavigationLink(value: StationTopic.sun) {
                TimelineView(.periodic(from: .now, by: 60)) { timeline in
                    SunCard(coordinate: coordinate, date: timeline.date)
                }
                .contentShape(.rect(cornerRadius: 22))
            }
            .buttonStyle(.plain)

            if let overhead {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: tileMinimum), spacing: 12)], spacing: 12) {
                    StatTile(
                        topic: .usable, title: "Usable Now", symbol: "antenna.radiowaves.left.and.right",
                        value: overhead.usable.map { "\(mhz($0.lowerBound))–\(mhz($0.upperBound))" } ?? "None",
                        unit: overhead.usable == nil ? "" : "MHz",
                        caption: "\(mode.title) over 3,000 km"
                    )
                    StatTile(
                        topic: .muf, title: "MUF", symbol: "arrow.up.to.line",
                        value: mhz(overhead.muf3000), unit: "MHz",
                        caption: "3,000 km hop"
                    )
                    StatTile(
                        topic: .critical, title: "Critical Freq", symbol: "arrow.up.and.down.circle",
                        value: mhz(overhead.foF2), unit: "MHz",
                        caption: "foF2 · NVIS limit"
                    )
                    StatTile(
                        topic: .flare, title: "Flare Absorption", symbol: "bolt.fill",
                        value: overhead.flareAbsorption > 0 ? "≤\(mhz(overhead.flareAbsorption))" : "None",
                        unit: overhead.flareAbsorption > 0 ? "MHz" : "",
                        caption: overhead.flareAbsorption > 0 ? "Affected overhead" : "D layer is quiet",
                        color: overhead.flareAbsorption > 0 ? .orange : .green
                    )
                }
            }
        }
    }

    private func mhz(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(value < 10 ? 1 : 0)))
    }
}

struct SunCard: View {
    let coordinate: Coordinate
    let date: Date

    var body: some View {
        let phase = Sun.phase(at: coordinate, date: date)
        let elevation = Sun.elevation(at: coordinate, date: date)
        let times = Sun.nextRiseAndSet(at: coordinate, after: date)

        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: phase.symbol)
                        .font(.title)
                        .foregroundStyle(phase.tint)
                        .frame(width: 40)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(phase.title)
                            .font(.headline)
                        Text("Sun \(abs(elevation).formatted(.number.precision(.fractionLength(0))))° \(elevation >= 0 ? "above" : "below") the horizon")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)

                Text(phase.advice)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if let times {
                    Divider()
                    // Whichever comes next is listed first.
                    let sunrise = Label("Sunrise \(times.rise.localTime)", systemImage: "sunrise.fill")
                    let sunset = Label("Sunset \(times.set.localTime)", systemImage: "sunset.fill")
                    HStack {
                        if times.rise < times.set { sunrise } else { sunset }
                        Spacer()
                        if times.rise < times.set { sunset } else { sunrise }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                }
            }
        }
    }
}

struct StatTile: View {
    let topic: StationTopic
    let title: String
    let symbol: String
    let value: String
    let unit: String
    let caption: String
    var color: Color?

    var body: some View {
        NavigationLink(value: topic) {
            card
                .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(value) \(unit), \(caption)")
        .accessibilityAddTraits(.isButton)
    }

    private var card: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value)
                        .font(.system(.title, design: .rounded, weight: .semibold))
                        .contentTransition(.numericText())
                    Text(unit)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)

                Group {
                    if let color {
                        StatusLabel(text: caption, color: color)
                    } else {
                        Text(caption)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
        }
    }
}
