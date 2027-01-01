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
                    ForEach(StatTile.all(overhead: overhead, mode: mode), id: \.topic) { $0 }
                }
            }
        }
    }
}

/// The same conditions in one strip, for a wide window.
struct StationStrip: View {
    let coordinate: Coordinate
    let overhead: Overhead?
    let width: CGFloat
    @Environment(PathStore.self) private var paths

    var body: some View {
        let singleRow = width >= 960
        let layout = singleRow ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 12))
        layout {
            NavigationLink(value: StationTopic.sun) {
                TimelineView(.periodic(from: .now, by: 60)) { timeline in
                    SunStrip(coordinate: coordinate, date: timeline.date)
                }
                .contentShape(.rect(cornerRadius: 22))
            }
            .buttonStyle(.plain)
            .frame(width: singleRow ? width * 0.34 : nil)

            HStack(spacing: 12) {
                // Shown without values until the ionosphere arrives, so the page doesn't jump.
                ForEach(StatTile.all(overhead: overhead, mode: paths.mode, fills: true), id: \.topic) { $0 }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The sun card with its rise and set times beside the title instead of below it.
private struct SunStrip: View {
    let coordinate: Coordinate
    let date: Date

    var body: some View {
        let phase = Sun.phase(at: coordinate, date: date)
        let elevation = Sun.elevation(at: coordinate, date: date)

        Card(fills: true) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: phase.symbol)
                        .font(.title2)
                        .foregroundStyle(phase.tint)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(phase.title)
                            .font(.headline)
                        Text("Sun \(abs(elevation).formatted(.number.precision(.fractionLength(0))))° \(elevation >= 0 ? "up" : "below horizon")")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    if let times = Sun.nextRiseAndSet(at: coordinate, after: date) {
                        let rise = Label(times.rise.localTime, systemImage: "sunrise.fill").accessibilityLabel("Sunrise \(times.rise.localTime)")
                        let set = Label(times.set.localTime, systemImage: "sunset.fill").accessibilityLabel("Sunset \(times.set.localTime)")
                        // Whichever comes next is listed first.
                        VStack(alignment: .trailing, spacing: 2) {
                            if times.rise < times.set { rise; set } else { set; rise }
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    }
                }
                .lineLimit(1)
                Text(phase.advice)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
        .accessibilityElement(children: .combine)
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
    var fills = false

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

    /// The four figures for the ionosphere overhead; dashes until it has loaded.
    static func all(overhead: Overhead?, mode: OperatingMode, fills: Bool = false) -> [StatTile] {
        let usable = overhead?.usable
        let flare = overhead?.flareAbsorption ?? 0
        return [
            StatTile(
                topic: .usable, title: "Usable Now", symbol: "antenna.radiowaves.left.and.right",
                value: overhead == nil ? "—" : usable.map { "\(mhz($0.lowerBound))–\(mhz($0.upperBound))" } ?? "None",
                unit: usable == nil ? "" : "MHz",
                caption: "\(mode.title) over 3,000 km", fills: fills
            ),
            StatTile(
                topic: .muf, title: "MUF", symbol: "arrow.up.to.line",
                value: overhead.map { mhz($0.muf3000) } ?? "—", unit: overhead == nil ? "" : "MHz",
                caption: "3,000 km hop", fills: fills
            ),
            StatTile(
                topic: .critical, title: "Critical Freq", symbol: "arrow.up.and.down.circle",
                value: overhead.map { mhz($0.foF2) } ?? "—", unit: overhead == nil ? "" : "MHz",
                caption: "foF2 · NVIS limit", fills: fills
            ),
            StatTile(
                topic: .flare, title: "Flare Absorption", symbol: "bolt.fill",
                value: overhead == nil ? "—" : flare > 0 ? "≤\(mhz(flare))" : "None",
                unit: flare > 0 ? "MHz" : "",
                caption: overhead == nil ? "Loading" : flare > 0 ? "Affected overhead" : "D layer is quiet",
                color: overhead == nil ? .gray : flare > 0 ? .orange : .green, fills: fills
            ),
        ]
    }

    private static func mhz(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(value < 10 ? 1 : 0)))
    }

    private var card: some View {
        Card(fills: fills) {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(fills ? 0.65 : 0.8)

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
