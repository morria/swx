import Charts
import SwiftUI

/// Annual meteor showers: what is active now, what peaks next, and when each radiant is up
/// from the operator's grid square, for meteor scatter and for watching.
struct MeteorsView: View {
    @Environment(Station.self) private var station
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 300)) { timeline in
                list(at: timeline.date)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Meteors")
            .toolbarTitleDisplayMode(.inlineLarge)
            .navigationSubtitle(grid.map { "Radiants from \($0)" } ?? "")
            .toolbar { SettingsButton(isPresented: $showingSettings) }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .navigationDestination(for: MeteorPeak.self) { peak in
                MeteorDetailView(peak: peak, origin: origin, grid: grid)
            }
        }
    }

    /// The 4-character grid square. Radiant heights hardly change across one, and a
    /// coarse locator is all this screen needs.
    private var grid: String? {
        station.coordinate.map { String(Maidenhead.locator($0).prefix(4)) }
    }

    private var origin: Coordinate? {
        grid.flatMap(Maidenhead.coordinate)
    }

    private func list(at date: Date) -> some View {
        let peaks = MeteorCalendar.peaks(around: date)
        let visible = peaks.filter { peak in
            origin.map { peak.maximumElevation(latitude: $0.latitude) >= 10 } ?? true
        }
        let hidden = peaks.filter { !visible.contains($0) }
        let active = visible.filter { $0.isActive(at: date) }
        let soon = visible.filter { !$0.isActive(at: date) && $0.peak.timeIntervalSince(date) < 60 * 86400 }
        let later = visible.filter { !$0.isActive(at: date) && $0.peak.timeIntervalSince(date) >= 60 * 86400 }

        return List {
            if origin == nil {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Set Your Grid Square", systemImage: "square.grid.3x3")
                            .font(.headline)
                        Text("See when each radiant is above your horizon.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Enter Grid Square") { showingSettings = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 4)
                }
            }

            if !active.isEmpty {
                Section {
                    ForEach(active) { peak in
                        MeteorRow(peak: peak, date: date, origin: origin)
                    }
                } header: {
                    Text("Active Now")
                } footer: {
                    Text("ZHR now is a rough estimate from a typical activity profile.")
                }
            }
            if !soon.isEmpty {
                Section("Next 60 Days") {
                    ForEach(soon) { peak in
                        MeteorRow(peak: peak, date: date, origin: origin)
                    }
                }
            }
            if !later.isEmpty {
                Section("Later") {
                    ForEach(later) { peak in
                        MeteorRow(peak: peak, date: date, origin: origin)
                    }
                }
            }
            if !hidden.isEmpty, let grid {
                Section {
                    ForEach(hidden) { peak in
                        MeteorRow(peak: peak, date: date, origin: origin)
                    }
                } header: {
                    Text("Below Your Horizon")
                } footer: {
                    Text("These radiants never rise more than 10° above the horizon from \(grid).")
                }
            }
            Section {
            } footer: {
                Text("Peaks are predicted from the International Meteor Organization’s 2027 shower calendar by the sun’s position, and can be off by several hours. Rates vary from year to year, and outbursts are not predicted.")
            }
        }
    }
}

private struct MeteorRow: View {
    let peak: MeteorPeak
    let date: Date
    let origin: Coordinate?

    var body: some View {
        NavigationLink(value: peak) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(peak.shower.name)
                        .font(.body.weight(.medium))
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if peak.isActive(at: date), let origin {
                        RadiantLabel(position: peak.radiantPosition(from: origin, at: date))
                            .font(.subheadline)
                    }
                }
                Spacer()
                rate
            }
            .padding(.vertical, 2)
        }
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        let day = peak.peak.formatted(.dateTime.month(.abbreviated).day())
        if peak.isActive(at: date) {
            return peak.peak < date ? "Peaked \(day)" : "Peaks \(day)"
        }
        return "Peaks \(day) · \(peak.shower.code)"
    }

    @ViewBuilder
    private var rate: some View {
        VStack(alignment: .trailing, spacing: 2) {
            switch peak.shower.kind {
            case .daytime where peak.shower.zhr == nil:
                Text("Radio")
                    .font(.body.weight(.medium))
                Text("Daytime")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .variable:
                Text("Varies")
                    .font(.body.weight(.medium))
                Text("ZHR")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            default:
                if peak.isActive(at: date), let now = peak.estimatedZHR(at: date) {
                    Text("≈\(Int(now.rounded()))")
                        .font(.body.weight(.medium))
                        .monospacedDigit()
                    Text("ZHR now")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(peak.shower.zhrText ?? "—")
                        .font(.body.weight(.medium))
                        .monospacedDigit()
                    Text("ZHR")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// "Radiant 42° ENE", with a dot for above or below the horizon.
private struct RadiantLabel: View {
    let position: Sky.Horizontal

    var body: some View {
        StatusLabel(text: text, color: color)
    }

    private var text: String {
        let degrees = Int(position.elevation.rounded())
        if degrees < 0 { return "Radiant below horizon" }
        return "Radiant \(degrees)° \(Sky.compassPoint(position.azimuth))"
    }

    private var color: Color {
        switch position.elevation {
        case 20...: .green
        case 0..<20: .orange
        default: .gray
        }
    }
}

struct MeteorDetailView: View {
    let peak: MeteorPeak
    let origin: Coordinate?
    let grid: String?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            content(at: timeline.date)
        }
        .navigationTitle(peak.shower.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(at date: Date) -> some View {
        let shower = peak.shower
        let active = peak.isActive(at: date)
        let moon = Sky.moonPhase(at: peak.peak)
        let radiant = peak.radiant(at: peak.peak)

        return List {
            Section {
                row("Peak", peak.peak.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour()))
                row("Active", "\(peak.start.formatted(.dateTime.month(.abbreviated).day())) – \(peak.end.formatted(.dateTime.month(.abbreviated).day()))")
                switch shower.kind {
                case .variable:
                    row("ZHR", "Varies; outbursts possible")
                case .daytime:
                    row("ZHR", shower.zhrText.map { "≈\($0) (radio)" } ?? "Radio only")
                case .night:
                    row("ZHR at peak", shower.zhrText ?? "—")
                }
                if active, let now = peak.estimatedZHR(at: date) {
                    row("ZHR now", "≈\(Int(now.rounded()))")
                }
                row("Speed", "\(Int(shower.velocity)) km/s")
                row("Radiant at peak", "RA \(Int(radiant.rightAscension.rounded()))°, Dec \(signed(radiant.declination))")
            } footer: {
                Text(kindNote)
            }

            if let origin {
                RadiantSection(peak: peak, origin: origin, grid: grid ?? "", date: date)
            }

            Section {
                Label {
                    Text("\(moon.name), \(Int((moon.illumination * 100).rounded()))% lit")
                } icon: {
                    Image(systemName: moon.symbol)
                }
            } header: {
                Text("Moon at Peak")
            } footer: {
                Text("Moonlight hides faint meteors from the eye. It makes no difference to radio meteor scatter.")
            }
        }
    }

    private var kindNote: String {
        switch peak.shower.kind {
        case .daytime:
            "The radiant is close to the sun, so these meteors arrive in daylight. You can’t see them, but they can be heard and worked by radio, which makes daytime showers useful for meteor scatter."
        case .variable:
            "Usually weak, but this shower has produced outbursts. Check the IMO calendar for this year’s predictions."
        case .night:
            "ZHR is the rate one observer would see under a dark sky with the radiant overhead. Radio rates follow the same peak."
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        LabeledContent(title, value: value)
            .monospacedDigit()
    }

    private func signed(_ value: Double) -> String {
        let rounded = Int(value.rounded())
        return rounded > 0 ? "+\(rounded)°" : "\(rounded)°"
    }
}

/// The radiant's height over the next day from the operator's grid square.
private struct RadiantSection: View {
    let peak: MeteorPeak
    let origin: Coordinate
    let grid: String
    let date: Date

    var body: some View {
        let active = peak.isActive(at: date)
        // While the shower is active, chart the next 24 hours; otherwise the day around the peak.
        let start = active ? date : peak.peak.addingTimeInterval(-12 * 3600)
        let samples = peak.elevations(from: origin, start: start)
        let windows = MeteorPeak.windows(samples, above: 0)
        let now = peak.radiantPosition(from: origin, at: date)

        Section {
            if active {
                LabeledContent("Radiant now") {
                    RadiantLabel(position: now)
                }
            }
            Chart {
                ForEach(samples) { sample in
                    AreaMark(
                        x: .value("Time", sample.date),
                        yStart: .value("Horizon", 0),
                        yEnd: .value("Elevation", max(sample.value, 0))
                    )
                    .foregroundStyle(Color.accentColor.opacity(0.2))
                    LineMark(x: .value("Time", sample.date), y: .value("Elevation", sample.value))
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                        .foregroundStyle(Color.accentColor)
                }
                RuleMark(y: .value("Horizon", 0))
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .foregroundStyle(Color.secondary)
                if !active, (samples.first!.date...samples.last!.date).contains(peak.peak) {
                    RuleMark(x: .value("Peak", peak.peak))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(Color.secondary)
                        .annotation(position: .top, alignment: .leading) {
                            Text("Peak")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                }
            }
            .chartYScale(domain: -90...90)
            .chartYAxis {
                AxisMarks(values: [-90, -45, 0, 45, 90]) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let degrees = value.as(Double.self) { Text("\(Int(degrees))°") }
                    }
                }
            }
            .timeXAxis(.hours(6), samples: samples)
            .frame(height: 160)
            .padding(.vertical, 8)
            .accessibilityLabel("Radiant elevation chart")

            if windows.isEmpty {
                Text("The radiant stays below the horizon.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(windows, id: \.lowerBound) { window in
                    LabeledContent("Above horizon", value: span(window))
                }
            }
            if let best = samples.max(by: { $0.value < $1.value }), best.value > 0 {
                let position = peak.radiantPosition(from: origin, at: best.date)
                LabeledContent("Highest", value: "\(Int(best.value.rounded()))° \(Sky.compassPoint(position.azimuth)) at \(best.date.localTime)")
            }
        } header: {
            Text(active ? "Radiant from \(grid), Next 24 Hours" : "Radiant from \(grid) Around the Peak")
        } footer: {
            Text("No shower meteors arrive while the radiant is below the horizon. For meteor scatter, paths at roughly right angles to the radiant’s direction usually do best. Sporadic meteors add to any shower and are most numerous around dawn.")
        }
    }

    private func span(_ window: ClosedRange<Date>) -> String {
        let from = window.lowerBound, to = window.upperBound
        if Calendar.current.isDate(from, inSameDayAs: to) {
            return "\(from.localTime) – \(to.localTime)"
        }
        return "\(from.localDateTime) – \(to.localTime)"
    }
}
