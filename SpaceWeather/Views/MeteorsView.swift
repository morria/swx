import Charts
import SwiftUI

/// Annual meteor showers: what is active now, what peaks next, and when each radiant is up
/// from the operator's grid square, for meteor scatter and for watching.
struct MeteorsView: View {
    @Environment(Station.self) private var station
    @Environment(\.isWide) private var isWide
    @Environment(\.fitsStatus) private var fitsStatus
    @State private var showingSettings = false
    /// The shower shown beside the list in a wide window, by its code.
    @State private var selection: String?

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 300)) { timeline in
                if isWide {
                    columns(at: timeline.date)
                } else {
                    list(at: timeline.date)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Meteors")
            .toolbarTitleDisplayMode(.inlineLarge)
            .navigationSubtitle(grid.map { "Radiants from \($0)" } ?? "")
            .toolbar {
                PadStatus(text: grid.map { "Radiants from \($0)" } ?? "", isShown: fitsStatus)
                SettingsButton(isPresented: $showingSettings)
            }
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

    private func rises(_ peak: MeteorPeak) -> Bool {
        origin.map { peak.maximumElevation(latitude: $0.latitude) >= 10 } ?? true
    }

    /// The list with the selected shower beside it.
    private func columns(at date: Date) -> some View {
        let peaks = MeteorCalendar.peaks(around: date)
        // Until one is chosen, the shower that is active or next to peak.
        let selected = peaks.first { $0.shower.code == selection } ?? peaks.first(where: rises) ?? peaks.first
        return GeometryReader { geometry in
            HStack(spacing: 0) {
                list(at: date, selected: selected)
                    .frame(width: min(max(geometry.size.width * 0.32, 300), 400))
                if let selected {
                    MeteorPane(peak: selected, origin: origin, grid: grid)
                        .id(selected.shower.code)
                }
            }
        }
    }

    private func row(_ peak: MeteorPeak, _ date: Date, _ selected: MeteorPeak?) -> some View {
        MeteorRow(peak: peak, date: date, origin: origin, select: isWide ? { selection = peak.shower.code } : nil)
            .listRowBackground(isWide && peak == selected ? Color.accentColor.opacity(0.18) : nil)
            .accessibilityAddTraits(isWide && peak == selected ? .isSelected : [])
    }

    private func list(at date: Date, selected: MeteorPeak? = nil) -> some View {
        let peaks = MeteorCalendar.peaks(around: date)
        let visible = peaks.filter(rises)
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
                        row(peak, date, selected)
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
                        row(peak, date, selected)
                    }
                }
            }
            if !later.isEmpty {
                Section("Later") {
                    ForEach(later) { peak in
                        row(peak, date, selected)
                    }
                }
            }
            if !hidden.isEmpty, let grid {
                Section {
                    ForEach(hidden) { peak in
                        row(peak, date, selected)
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
    /// Selects the shower in a wide window; without it the row opens a page.
    var select: (() -> Void)?

    var body: some View {
        Group {
            if let select {
                Button(action: select) {
                    content.contentShape(.rect)
                }
                .buttonStyle(.plain)
            } else {
                NavigationLink(value: peak) { content }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var content: some View {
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
        let moon = Sky.moonPhase(at: peak.peak)

        return List {
            Section {
                ForEach(peak.facts(at: date), id: \.title) { fact in
                    LabeledContent(fact.title, value: fact.value)
                        .monospacedDigit()
                }
            } footer: {
                Text(peak.shower.kindNote)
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
}

private extension MeteorShower {
    var kindNote: String {
        switch kind {
        case .daytime:
            "The radiant is close to the sun, so these meteors arrive in daylight. You can’t see them, but they can be heard and worked by radio, which makes daytime showers useful for meteor scatter."
        case .variable:
            "Usually weak, but this shower has produced outbursts. Check the IMO calendar for this year’s predictions."
        case .night:
            "ZHR is the rate one observer would see under a dark sky with the radiant overhead. Radio rates follow the same peak."
        }
    }
}

private extension MeteorPeak {
    func facts(at date: Date) -> [(title: String, value: String)] {
        func day(_ date: Date) -> String { date.formatted(.dateTime.month(.abbreviated).day()) }
        let radiant = radiant(at: peak)
        let declination = Int(radiant.declination.rounded())

        var facts = [
            ("Peak", peak.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour())),
            ("Active", "\(day(start)) – \(day(end))"),
        ]
        switch shower.kind {
        case .variable: facts.append(("ZHR", "Varies; outbursts possible"))
        case .daytime: facts.append(("ZHR", shower.zhrText.map { "≈\($0) (radio)" } ?? "Radio only"))
        case .night: facts.append(("ZHR at peak", shower.zhrText ?? "—"))
        }
        if let now = estimatedZHR(at: date) {
            facts.append(("ZHR now", "≈\(Int(now.rounded()))"))
        }
        facts.append(("Speed", "\(Int(shower.velocity)) km/s"))
        facts.append(("Radiant at peak", "RA \(Int(radiant.rightAscension.rounded()))°, Dec \(declination > 0 ? "+" : "")\(declination)°"))
        return facts
    }

    /// The next 24 hours while the shower is active; otherwise the day around the peak.
    func chartSamples(from origin: Coordinate, at date: Date) -> [Sample] {
        elevations(from: origin, start: isActive(at: date) ? date : peak.addingTimeInterval(-12 * 3600))
    }

    /// When the radiant is up, and when it is highest, within the samples.
    func visibility(_ samples: [Sample], from origin: Coordinate) -> [(title: String, value: String)] {
        let windows = MeteorPeak.windows(samples, above: 0)
        let allDay = windows.count == 1 && windows[0].lowerBound == samples.first?.date && windows[0].upperBound == samples.last?.date
        var rows = allDay ? [("Above horizon", "All 24 hours")] : windows.map { ("Above horizon", Self.span($0)) }
        if let best = samples.max(by: { $0.value < $1.value }), best.value > 0 {
            let position = radiantPosition(from: origin, at: best.date)
            rows.append(("Highest", "\(Int(best.value.rounded()))° \(Sky.compassPoint(position.azimuth)) at \(best.date.localTime)"))
        }
        return rows
    }

    private static func span(_ window: ClosedRange<Date>) -> String {
        let from = window.lowerBound, to = window.upperBound
        if Calendar.current.isDate(from, inSameDayAs: to) {
            return "\(from.localTime) – \(to.localTime)"
        }
        return "\(from.localDateTime) – \(to.localTime)"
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
        let samples = peak.chartSamples(from: origin, at: date)
        let visibility = peak.visibility(samples, from: origin)
        let now = peak.radiantPosition(from: origin, at: date)

        Section {
            if active {
                LabeledContent("Radiant now") {
                    RadiantLabel(position: now)
                }
            }
            RadiantChart(peak: peak, samples: samples, active: active)
                .frame(height: 160)
                .padding(.vertical, 8)

            if visibility.isEmpty {
                Text("The radiant stays below the horizon.")
                    .foregroundStyle(.secondary)
            }
            ForEach(visibility, id: \.value) { row in
                LabeledContent(row.title, value: row.value)
            }
        } header: {
            Text(active ? "Radiant from \(grid), Next 24 Hours" : "Radiant from \(grid) Around the Peak")
        } footer: {
            Text("No shower meteors arrive while the radiant is below the horizon. For meteor scatter, paths at roughly right angles to the radiant’s direction usually do best. Sporadic meteors add to any shower and are most numerous around dawn.")
        }
    }
}

private struct RadiantChart: View {
    let peak: MeteorPeak
    let samples: [Sample]
    let active: Bool

    var body: some View {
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
        .accessibilityLabel("Radiant elevation chart")
    }
}

/// One shower beside the list in a wide window: its facts in a grid, and the radiant's
/// height drawn as large as the space allows.
private struct MeteorPane: View {
    let peak: MeteorPeak
    let origin: Coordinate?
    let grid: String?

    private struct Fact: Identifiable {
        let id: Int
        let title: String
        let value: String
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            PadPage { size in
                content(at: timeline.date, size: size)
            }
        }
    }

    private func content(at date: Date, size: CGSize) -> some View {
        let active = peak.isActive(at: date)
        let moon = Sky.moonPhase(at: peak.peak)
        let samples = origin.map { peak.chartSamples(from: $0, at: date) } ?? []
        let visibility = origin.map { peak.visibility(samples, from: $0) } ?? []
        let facts = peak.facts(at: date) + [("Moon at peak", "\(moon.name), \(Int((moon.illumination * 100).rounded()))%")]

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(peak.shower.name)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(peak.shower.kindNote)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)

            Card { factGrid(facts, width: size.width) }

            if let origin {
                Card {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(active ? "Radiant from \(grid ?? ""), Next 24 Hours" : "Radiant from \(grid ?? "") Around the Peak")
                                .font(.headline)
                            Spacer()
                            if active {
                                RadiantLabel(position: peak.radiantPosition(from: origin, at: date))
                                    .font(.subheadline)
                            }
                        }
                        RadiantChart(peak: peak, samples: samples, active: active)
                            .frame(height: min(max(size.height - 440, 220), 520))
                        if visibility.isEmpty {
                            Text("The radiant stays below the horizon.")
                                .foregroundStyle(.secondary)
                        } else {
                            factGrid(visibility, width: size.width)
                        }
                    }
                }
                Text("No shower meteors arrive while the radiant is below the horizon. For meteor scatter, paths at roughly right angles to the radiant’s direction usually do best. Moonlight hides faint meteors from the eye but makes no difference to radio.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
    }

    private func factGrid(_ facts: [(title: String, value: String)], width: CGFloat) -> some View {
        let items = facts.enumerated().map { Fact(id: $0.offset, title: $0.element.title, value: $0.element.value) }
        return TileRows(items: items, columns: width >= 760 ? 4 : 2, spacing: 16) { fact in
            VStack(alignment: .leading, spacing: 2) {
                Text(fact.title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(fact.value)
                    .font(.body.weight(.medium))
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .accessibilityElement(children: .combine)
        }
    }
}
