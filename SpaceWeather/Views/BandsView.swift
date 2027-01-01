import Charts
import SwiftUI

struct BandsView: View {
    @Environment(Store.self) private var store
    @Environment(Station.self) private var station
    @Environment(PathStore.self) private var paths

    @Environment(\.isWide) private var isWide
    @Environment(\.fitsStatus) private var fitsStatus
    @State private var showingSettings = false
    @ScaledMetric private var tileMinimum: CGFloat = 156

    var body: some View {
        NavigationStack {
            Group {
                if station.coordinate == nil {
                    estimates
                } else if isWide {
                    wideContent
                } else {
                    content
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Bands")
            .toolbarTitleDisplayMode(.inlineLarge)
            .navigationSubtitle(subtitle)
            .toolbar {
                PadStatus(text: subtitle, isShown: fitsStatus)
                SettingsButton(isPresented: $showingSettings)
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .navigationDestination(for: Band.self) { band in
                BandDetailView(band: band)
            }
            .navigationDestination(for: StationTopic.self) { topic in
                StationDetailView(topic: topic)
            }
        }
    }

    /// Shown until a grid square is set: a general estimate with no location.
    private var estimates: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Set Your Grid Square", systemImage: "square.grid.3x3")
                            .font(.headline)
                        Text("Band maps, MUF and critical frequency are predicted for your own station.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Enter Grid Square") { showingSettings = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
                if let bands = store.snapshot?.bandEstimates {
                    BandsCard(bands: bands)
                }
            }
            .frame(maxWidth: isWide ? 680 : nil)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
    }

    private var subtitle: String {
        guard let grid = station.gridSquare else { return "" }
        if let observed = paths.observed {
            return "\(grid) · Ionosphere \(observed.localTime)"
        }
        return grid
    }

    private var footnote: String {
        let map = "Each diagram is a great-circle map centered on your station with north at the top, out to 20,000 km. The shaded side is in darkness."
        if paths.layer == .voacap {
            return "\(map) Colors show how many days in \(VoacapMaps.monthName(paths.shownDate)) \(paths.mode.title) should work at that hour. VOACAP runs on this device for your grid square with \(paths.powerText), half-wave dipoles at both ends, residential noise and sunspot number \(paths.voacapSSN). It predicts the monthly median and ignores today’s conditions. 160 m is calculated at 2 MHz, the bottom of VOACAP’s range."
        }
        let live = "Predictions are for \(paths.powerText) and simple antennas, from NOAA’s real-time ionosphere; “Open” means a signal good enough for \(paths.mode.title). They are a simplified model, not a guarantee."
        if paths.offset > 0 {
            return "\(map) Later hours assume the ionosphere repeats what NOAA measured at the same time yesterday, with no flare absorption or aurora. The first forecast each day downloads about 60 MB. \(live)"
        }
        return "\(map) Pink marks NOAA’s aurora forecast. \(live)"
    }

    private func update(force: Bool) async {
        guard let origin = station.coordinate else { return }
        await paths.update(origin: origin, transmitter: station.transmitter, sunspotNumber: store.snapshot?.smoothedSSN ?? 80, force: force)
    }

    private var failure: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Label("Can’t Load Band Maps", systemImage: "wifi.slash")
                    .font(.headline)
                Text("Check your internet connection and try again.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Try Again") { Task { await update(force: true) } }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    /// One strip of conditions, one line of controls, and maps as large as the window allows.
    private var wideContent: some View {
        PadPage { size in
            // Five across leaves a tenth place, which holds the map key.
            let columns = size.width >= 1100 ? 5 : 3
            let rows = columns == 5 ? 2 : 3
            let natural = (size.width - CGFloat(columns - 1) * 12) / CGFloat(columns) - 32
            // Shrink the maps a little if that gets every band on screen at once.
            let fitted = (size.height - (columns == 5 ? 205 : 235)) / CGFloat(rows) - 138
            let side = min(natural, max(fitted, natural * 0.8))

            VStack(alignment: .leading, spacing: 12) {
                if let coordinate = station.coordinate {
                    StationStrip(coordinate: coordinate, overhead: paths.overhead, width: size.width)
                }
                MapControls(inline: true)
                if columns != 5 {
                    SignalLegend(scale: paths.layer == .voacap ? .reliability : .signal)
                        .padding(.horizontal, 4)
                }
                if paths.maps.isEmpty, paths.failed {
                    failure
                } else {
                    let shown = paths.shownMaps
                    let pending = shown.isEmpty
                    let maps = pending ? Band.all.reversed().map(BandMap.empty) : shown.reversed()
                    TileRows(items: maps.map(BandCell.map) + (columns == 5 ? [.key] : []), columns: columns) { cell in
                        switch cell {
                        case .map(let map):
                            NavigationLink(value: map.band) {
                                BandTile(map: map, pending: pending, mapSide: side)
                            }
                            .buttonStyle(.plain)
                            .disabled(pending)
                        case .key:
                            MapKey()
                        }
                    }
                }
                Text(fitsStatus ? footnote : "\(subtitle). \(footnote)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
        }
        .refreshable { await update(force: true) }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let coordinate = station.coordinate {
                    StationSection(coordinate: coordinate, overhead: paths.overhead, tileMinimum: tileMinimum)
                }

                Text("Band Maps")
                    .font(.title3.bold())
                    .padding(.top, 12)
                    .accessibilityAddTraits(.isHeader)
                MapControls()
                SignalLegend(scale: paths.layer == .voacap ? .reliability : .signal)
                    .padding(.horizontal, 4)

                if paths.maps.isEmpty, paths.failed {
                    failure
                } else {
                    if paths.maps.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Calculating paths…")
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                        .accessibilityElement(children: .combine)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: tileMinimum), spacing: 12)], spacing: 12) {
                        // Until the maps arrive, show them without signal so the layout doesn't jump.
                        let shown = paths.shownMaps
                        let pending = shown.isEmpty
                        ForEach(pending ? Band.all.reversed().map(BandMap.empty) : shown.reversed()) { map in
                            NavigationLink(value: map.band) {
                                BandTile(map: map, pending: pending)
                            }
                            .buttonStyle(.plain)
                            .disabled(pending)
                        }
                    }
                }

                Text(footnote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await update(force: true) }
    }
}

private enum BandCell: Identifiable {
    case map(BandMap), key

    var id: String {
        switch self {
        case .map(let map): map.id
        case .key: "key"
        }
    }
}

/// What the colors and marks on the maps mean.
private struct MapKey: View {
    @Environment(PathStore.self) private var paths

    var body: some View {
        Card(fills: true) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Map Key")
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                SignalLegend(scale: paths.layer == .voacap ? .reliability : .signal, vertical: true)
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    row("Your station at center, north up") { Image(systemName: "plus").foregroundStyle(.secondary) }
                    row("Ring every 5,000 km") { Circle().stroke(.secondary, lineWidth: 1) }
                    row("Sun overhead") { Circle().fill(.yellow).stroke(.primary.opacity(0.6), lineWidth: 0.75) }
                    row("Darkness and greyline") { Circle().fill(.indigo.opacity(0.16)).stroke(.indigo.opacity(0.8), lineWidth: 1) }
                    // The maps show the aurora only for the live model's present hour.
                    if paths.layer == .live, paths.offset == 0 {
                        row("Aurora forecast") { Circle().fill(.pink.opacity(0.55)) }
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ text: String, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 8) {
            mark().frame(width: 12, height: 12)
            Text(text)
        }
    }
}

private struct SignalLegend: View {
    var scale = BandMap.Scale.signal
    var vertical = false

    var body: some View {
        let layout = vertical
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 16))
        layout {
            ForEach([SignalLevel.strong, .workable, .weak], id: \.self) { level in
                StatusLabel(text: text(level), color: level.color)
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
    }

    private func text(_ level: SignalLevel) -> String {
        switch scale {
        case .signal: "\(level.label) · \(level.mode)"
        case .reliability: level == .strong ? "75%+ of days" : (level == .workable ? "50%+" : "10%+")
        }
    }
}

/// Chooses which prediction the maps show and for what hour.
private struct MapControls: View {
    /// Puts everything on one line, for a wide window.
    var inline = false
    @Environment(PathStore.self) private var paths
    @State private var playing = false

    var body: some View {
        @Bindable var paths = paths
        VStack(alignment: .leading, spacing: 10) {
            if paths.voacapAvailable, !inline { layerPicker($paths.layer) }
            HStack(spacing: 12) {
                if inline {
                    layerPicker($paths.layer)
                        .frame(width: 240)
                        .disabled(!paths.voacapAvailable)
                }
                Button(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill") {
                    playing.toggle()
                }
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(width: 32, height: 32)

                Slider(
                    value: Binding(get: { Double(paths.offset) }, set: { paths.offset = Int($0.rounded()) }),
                    in: 0...Double(PathStore.hours), step: 1
                )
                .accessibilityLabel("Hour")
                .accessibilityValue(timeText)

                Text(timeText)
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .frame(minWidth: 84, alignment: .trailing)
            }
            // Always the same height, so starting and finishing a calculation never moves the page.
            ProgressView(value: Double(progress?.done ?? 0), total: Double(progress?.total ?? 1))
                .progressViewStyle(.linear)
                .frame(height: 4)
                .opacity(progress == nil ? 0 : 1)
                .animation(.default, value: progress == nil)
                .accessibilityLabel(paths.layer == .voacap ? "Running VOACAP" : "Loading forecast hours")
                .accessibilityHidden(progress == nil)
        }
        .padding(.horizontal, 4)
        .task(id: playing) {
            guard playing else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(0.8))
                guard !Task.isCancelled else { return }
                paths.offset = (paths.offset + 1) % (PathStore.hours + 1)
            }
        }
        .onDisappear { playing = false }
    }

    private func layerPicker(_ layer: Binding<PathStore.Layer>) -> some View {
        Picker("Prediction", selection: layer) {
            ForEach(PathStore.Layer.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    private var progress: (done: Int, total: Int)? {
        switch paths.layer {
        case .live: paths.forecastProgress.map { ($0, PathStore.hours) }
        case .voacap: paths.voacapProgress.map { ($0, 24) }
        }
    }

    private var timeText: String {
        paths.offset == 0 ? "Now" : paths.shownDate.formatted(Date.FormatStyle().weekday(.abbreviated).hour())
    }
}

/// How far one band reaches at each of the next 24 hours, with the selected hour marked.
private struct HourlyReachChart: View {
    let band: Band
    @Environment(PathStore.self) private var paths

    private struct Hour: Identifiable {
        let offset: Int
        let date: Date
        let km: Double
        let level: SignalLevel
        var id: Int { offset }
    }

    private var hours: [Hour] {
        (0...PathStore.hours).compactMap { offset in
            guard let map = paths.maps(at: offset).first(where: { $0.band == band }) else { return nil }
            let minimum: SignalLevel = map.scale == .reliability ? .workable : paths.mode.level
            let reach = map.reachKm(minimum)
            // Green where it also reaches at the strongest level, yellow otherwise.
            let level: SignalLevel = reach == nil ? .closed : (map.reachKm(.strong) != nil ? .strong : minimum)
            return Hour(offset: offset, date: paths.date(at: offset), km: reach ?? 0, level: level)
        }
    }

    var body: some View {
        let hours = hours
        let selected = paths.date(at: paths.offset)
        Chart {
            ForEach(hours) { hour in
                BarMark(x: .value("Hour", hour.date, unit: .hour), y: .value("Reach", hour.km), width: .ratio(0.8))
                    .foregroundStyle(hour.level.color.opacity(hour.offset == paths.offset ? 1 : 0.55))
            }
            RuleMark(x: .value("Selected", selected.addingTimeInterval(1800)))
                .foregroundStyle(.secondary)
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        .chartXScale(domain: paths.date(at: 0)...paths.date(at: PathStore.hours).addingTimeInterval(3600))
        .chartYScale(domain: 0...BandMap.maxKm)
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour())
            }
        }
        .chartYAxis {
            AxisMarks(values: [0, 5000, 10000, 15000, 20000]) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let km = value.as(Double.self) { Text(km == 0 ? "0" : "\(Int(km / 1000))k km") }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(.rect)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                        guard let frame = proxy.plotFrame, let date: Date = proxy.value(atX: value.location.x - geometry[frame].origin.x) else { return }
                        let offset = Int((date.timeIntervalSince(paths.date(at: 0)) / 3600).rounded(.down))
                        paths.offset = min(max(offset, 0), PathStore.hours)
                    })
            }
        }
        .frame(height: 150)
        .padding(.vertical, 4)
        .accessibilityLabel("Reach over the next 24 hours")
        .accessibilityValue(hours.isEmpty ? "Not calculated yet" : "\(hours.count) hours")
    }
}

func reachText(_ map: BandMap, mode: OperatingMode) -> String {
    let best = map.best
    if map.scale == .reliability {
        if let reach = map.reachKm(.workable) {
            return "Likely to \(reach.formatted(.number.precision(.fractionLength(0)))) km"
        }
        return best.level == .closed ? "Closed" : "Under 50% of days"
    }
    // "Open" means a signal good enough for the operator's mode.
    if let reach = map.reachKm(mode.level) {
        return "Open to \(reach.formatted(.number.precision(.fractionLength(0)))) km"
    }
    return best.level == .closed ? "Closed" : "\(best.level.mode) only"
}

extension BandMap {
    /// A map with no signal anywhere, shown while the real one is calculated.
    static func empty(_ band: Band) -> BandMap {
        BandMap(band: band, snr: Array(repeating: -200, count: bearingCount * ringCount))
    }
}

private struct BandTile: View {
    let map: BandMap
    var pending = false
    /// The map's size in a wide window, where the tile also names the DX areas in reach.
    var mapSide: CGFloat?
    @Environment(PathStore.self) private var paths

    /// The DX areas with any signal and how good it is, nearest first, an order that never
    /// changes for a station.
    private var areas: [(prefix: String, level: SignalLevel)] {
        guard mapSide != nil, !pending, let origin = paths.model?.origin else { return [] }
        var found: [(prefix: String, level: SignalLevel, km: Double)] = []
        for landmark in Landmark.all {
            let (bearing, km) = PathModel.bearingAndDistance(from: origin, to: landmark.coordinate)
            guard km > 800 else { continue }
            var level = SignalLevel.closed
            if map.scale == .reliability {
                let percent = map.value(bearing: bearing, km: km)
                level = percent >= 75 ? .strong : (percent >= 50 ? .workable : (percent >= 10 ? .weak : .closed))
            } else if let model = paths.shownModel {
                level = SignalLevel(snr: model.snr(map.band, to: landmark.coordinate))
            }
            if level != .closed { found.append((landmark.prefix, level, km)) }
        }
        return found.sorted { $0.km < $1.km }.map { ($0.prefix, $0.level) }
    }

    private func areasText(_ areas: [(prefix: String, level: SignalLevel)]) -> Text {
        guard !areas.isEmpty else { return Text(pending ? " " : "No DX areas").foregroundStyle(.secondary) }
        var text = Text("")
        for area in areas {
            let dot = Text("●").font(.system(size: 8)).foregroundStyle(area.level.color)
            text = Text("\(text)\(dot)\u{2009}\(area.prefix)   ")
        }
        return text
    }

    private func spoken(_ areas: [(prefix: String, level: SignalLevel)]) -> String {
        let names = areas.map { "\($0.prefix) \($0.level.label)" }
        return ([reachText(map, mode: paths.mode)] + names).joined(separator: ", ")
    }

    var body: some View {
        let areas = areas
        Card(fills: mapSide != nil) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(map.band.name)
                        .font(.system(.title3, design: .rounded, weight: .semibold))
                    Spacer()
                    Text("\(map.band.mhz.formatted(.number.precision(.fractionLength(1)))) MHz")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                PolarDiagram(map: map)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(width: mapSide, height: mapSide)
                    .frame(maxWidth: .infinity)
                StatusLabel(text: pending ? "Calculating" : reachText(map, mode: paths.mode), color: pending ? Color(.tertiaryLabel) : map.best.level.color)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if mapSide != nil {
                    areasText(areas)
                        .font(.footnote)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
        }
        .contentShape(.rect(cornerRadius: 22))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(map.band.name)
        .accessibilityValue(pending ? "Calculating" : spoken(areas))
        .accessibilityAddTraits(pending ? [] : .isButton)
    }
}

/// An azimuthal-equidistant map of predicted signal level around the station.
struct PolarDiagram: View {
    let map: BandMap
    var showsLabels = false
    @Environment(PathStore.self) private var paths
    @Environment(Station.self) private var station

    var body: some View {
        // Geography is prepared here, on the main actor, and only drawn inside the canvas.
        let origin = paths.model?.origin ?? station.coordinate
        let date = paths.shownDate
        let sun = Sun.subsolarPoint(at: date)
        let coastline = origin.map { MapOverlay.coastline(from: $0) }
        let terminator = origin.map { MapOverlay.terminator(from: $0, sun: sun) }
        let sunPoint = origin.map { MapOverlay.point(sun, from: $0) }
        let stationInDaylight = origin.map { Sun.elevation(at: $0, date: date) >= 0 } ?? true
        // The aurora forecast is for the next hour or so only.
        let showsAurora = paths.layer == .live && paths.offset == 0
        let aurora = showsAurora ? origin.flatMap { origin in paths.aurora.map { MapOverlay.aurora(from: origin, grid: $0) } } : nil

        Canvas { context, size in
            let inset: CGFloat = showsLabels ? 16 : 1
            let radius = min(size.width, size.height) / 2 - inset
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let disc = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            let grid = GraphicsContext.Shading.color(.primary.opacity(0.14))

            context.fill(disc, with: .color(Color(.tertiarySystemFill)))

            // Unit-disc geography scaled to this canvas.
            let place = CGAffineTransform(translationX: center.x, y: center.y).scaledBy(x: radius, y: radius)

            // Night side. The terminator loops around the station, so night is inside the
            // loop when the station is in darkness and outside it otherwise.
            if let terminator {
                var night = terminator.applying(place)
                if stationInDaylight { night.addPath(disc) }
                context.fill(night, with: .color(.indigo.opacity(0.16)), style: FillStyle(eoFill: true))
            }

            // One path per level; cells overlap slightly so no seams show.
            let step = 360.0 / Double(BandMap.bearingCount)
            let ring = radius / CGFloat(BandMap.ringCount)
            for level in [SignalLevel.weak, .workable, .strong] {
                var path = Path()
                for bearing in 0..<BandMap.bearingCount {
                    let start = Angle.degrees(Double(bearing) * step - step / 2 - 90 - 0.2)
                    let end = Angle.degrees(Double(bearing) * step + step / 2 - 90 + 0.2)
                    for index in 0..<BandMap.ringCount where map.level(bearing: bearing, ring: index) == level {
                        let inner = CGFloat(index) * ring, outer = min(CGFloat(index + 1) * ring + 0.4, radius)
                        path.move(to: CGPoint(x: center.x + outer * cos(start.radians), y: center.y + outer * sin(start.radians)))
                        path.addArc(center: center, radius: outer, startAngle: start, endAngle: end, clockwise: false)
                        path.addArc(center: center, radius: inner, startAngle: end, endAngle: start, clockwise: true)
                        path.closeSubpath()
                    }
                }
                context.fill(path, with: .color(level.color.opacity(level == .strong ? 0.9 : 0.8)))
            }

            // Range rings every 5,000 km and the compass axes.
            for km in stride(from: 5000.0, to: BandMap.maxKm, by: 5000) {
                let r = radius * km / BandMap.maxKm
                context.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)), with: grid, lineWidth: 0.75)
            }
            var axes = Path()
            axes.move(to: CGPoint(x: center.x, y: center.y - radius))
            axes.addLine(to: CGPoint(x: center.x, y: center.y + radius))
            axes.move(to: CGPoint(x: center.x - radius, y: center.y))
            axes.addLine(to: CGPoint(x: center.x + radius, y: center.y))
            context.stroke(axes, with: grid, lineWidth: 0.75)

            // Aurora forecast, stronger where it is more likely.
            if let aurora {
                for (path, opacity) in zip(aurora, [0.35, 0.55, 0.8]) {
                    context.fill(path.applying(place), with: .color(.pink.opacity(opacity)))
                }
            }
            if let coastline {
                context.stroke(coastline.applying(place), with: .color(.primary.opacity(0.5)), lineWidth: showsLabels ? 0.8 : 0.5)
            }
            if let terminator {
                context.stroke(terminator.applying(place), with: .color(.indigo.opacity(0.8)), lineWidth: showsLabels ? 1.5 : 1)
            }
            if let sunPoint {
                let size: CGFloat = showsLabels ? 6 : 4
                let spot = CGRect(x: center.x + sunPoint.x * radius - size, y: center.y + sunPoint.y * radius - size, width: size * 2, height: size * 2)
                context.fill(Path(ellipseIn: spot), with: .color(.yellow))
                context.stroke(Path(ellipseIn: spot), with: .color(.primary.opacity(0.6)), lineWidth: 0.75)
            }
            context.stroke(disc, with: .color(.primary.opacity(0.25)), lineWidth: 1)

            guard showsLabels else { return }
            // Larger lettering on the large maps an iPad has room for.
            let lettering = min(max(radius / 24, 10), 15)

            for (text, x, y) in [("N", 0.0, -1.0), ("E", 1.0, 0.0), ("S", 0.0, 1.0), ("W", -1.0, 0.0)] {
                context.draw(
                    Text(text).font(.caption2.weight(.semibold)).foregroundStyle(.secondary),
                    at: CGPoint(x: center.x + (radius + 9) * x, y: center.y + (radius + 9) * y)
                )
            }
            for km in [5000.0, 10000, 15000] {
                context.draw(
                    Text("\(Int(km / 1000))k").font(.system(size: lettering - 1)).foregroundStyle(.secondary),
                    at: CGPoint(x: center.x + 3, y: center.y + radius * km / BandMap.maxKm - 2),
                    anchor: .bottomLeading
                )
            }
            if let origin {
                for landmark in Landmark.all {
                    let (bearing, km) = PathModel.bearingAndDistance(from: origin, to: landmark.coordinate)
                    guard km > 800 else { continue }
                    let angle = (bearing - 90) * .pi / 180
                    let r = radius * km / BandMap.maxKm
                    let point = CGPoint(x: center.x + r * cos(angle), y: center.y + r * sin(angle))
                    let dot = CGRect(x: point.x - 2.5, y: point.y - 2.5, width: 5, height: 5)
                    context.fill(Path(ellipseIn: dot), with: .color(.primary))
                    context.draw(
                        Text(landmark.prefix).font(.system(size: lettering, weight: .semibold)).foregroundStyle(.primary),
                        at: CGPoint(x: point.x, y: point.y - 4),
                        anchor: .bottom
                    )
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct BandDetailView: View {
    let band: Band
    @State private var zooming = false
    @Environment(\.isWide) private var isWide
    @Environment(Station.self) private var station
    @Environment(PathStore.self) private var paths

    private struct Row: Identifiable {
        let landmark: Landmark
        let bearing: Double
        let km: Double
        let level: SignalLevel
        let longLevel: SignalLevel
        let text: String
        var id: String { landmark.id }
    }

    var body: some View {
        let calculated = paths.shownMaps.first { $0.band == band }
        // Keep the diagram on screen while an hour is still being calculated.
        let map: BandMap? = calculated ?? (paths.model == nil ? nil : .empty(band))

        Group {
            if isWide {
                wide(map, calculated: calculated != nil)
            } else {
                List {
                    if let map {
                        Section {
                            VStack(alignment: .leading, spacing: 12) {
                                MapControls()
                                Text(caption(calculated: calculated != nil))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                StatusLabel(text: calculated == nil ? "Calculating" : reachText(map, mode: paths.mode), color: map.best.level.color)
                                    .font(.headline)
                                mapButton(map)
                                SignalLegend(scale: map.scale)
                            }
                            .padding(.vertical, 4)
                        } footer: {
                            Text(mapNote)
                        }
                    }

                    forecastAndPaths
                }
            }
        }
        .navigationTitle("\(band.name) · \(band.mhz.formatted(.number.precision(.fractionLength(1)))) MHz")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The map as large as the window allows, with the hours and paths in a column beside it.
    private func wide(_ map: BandMap?, calculated: Bool) -> some View {
        GeometryReader { geometry in
            let column = min(max(geometry.size.width * 0.36, 320), 440)
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    MapControls(inline: geometry.size.width - column > 560)
                    if let map {
                        HStack(alignment: .firstTextBaseline) {
                            StatusLabel(text: calculated ? reachText(map, mode: paths.mode) : "Calculating", color: map.best.level.color)
                                .font(.headline)
                            Spacer()
                            Text(caption(calculated: calculated))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        mapButton(map)
                            .frame(maxWidth: .infinity, maxHeight: geometry.size.width > geometry.size.height ? .infinity : nil)
                        SignalLegend(scale: map.scale)
                        Text(mapNote)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
                List { forecastAndPaths }
                    .frame(width: column)
            }
        }
        .background(Color(.systemGroupedBackground))
    }

    private func caption(calculated: Bool) -> String {
        guard calculated else { return "Calculating this hour…" }
        let source = paths.layer == .voacap ? "VOACAP median" : (paths.offset > 0 ? "Forecast" : "Live model")
        let time = paths.offset == 0 ? "now" : paths.shownDate.formatted(Date.FormatStyle().weekday(.abbreviated).hour())
        return "\(source) for \(time)"
    }

    private var mapNote: String {
        "Great-circle map centered on \(station.gridSquare ?? "your station"). Rings are every 5,000 km. The shaded side is in darkness, the line is the greyline, the yellow dot is where the sun is overhead, and pink is NOAA’s aurora forecast when shown. Tap the map to zoom."
    }

    private func mapButton(_ map: BandMap) -> some View {
        Button {
            zooming = true
        } label: {
            PolarDiagram(map: map, showsLabels: true)
                .aspectRatio(1, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(8)
                        .background(Color(.tertiarySystemFill), in: .circle)
                        .accessibilityHidden(true)
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(band.name) band map")
        .accessibilityHint("Opens full screen to zoom")
        .fullScreenCover(isPresented: $zooming) {
            BandMapViewer(map: map)
        }
    }

    @ViewBuilder
    private var forecastAndPaths: some View {
        Section {
            HourlyReachChart(band: band)
        } header: {
            Text("Next 24 Hours")
        } footer: {
            Text(paths.layer == .voacap
                 ? "How far \(paths.mode.title) should reach on at least half the days, hour by hour. Drag across the chart to pick an hour."
                 : "How far the band is open for \(paths.mode.title), hour by hour. Later hours appear once the forecast has loaded; move the slider to load it. Drag across the chart to pick an hour.")
        }

        let rows = rows
        if !rows.isEmpty {
            Section {
                ForEach(rows) { row in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(row.landmark.prefix) · \(row.landmark.name)")
                            Text("\(Int(row.bearing.rounded()))° · \(row.km.formatted(.number.precision(.fractionLength(0)))) km")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            if row.longLevel != .closed {
                                let bearing = Int((row.bearing + 180).truncatingRemainder(dividingBy: 360).rounded())
                                Text("Long path \(bearing)°: \(row.longLevel.label) · \(row.longLevel.mode)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }
                        Spacer()
                        StatusLabel(text: row.text, color: row.level.color)
                        .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Paths")
            } footer: {
                if paths.layer == .voacap {
                    Text("Percent of days this month that \(paths.mode.title) should work on the short path at this hour, from VOACAP for \(paths.powerText) and half-wave dipoles.")
                } else {
                    Text("Predictions for \(paths.powerText) and simple antennas, from NOAA GloTEC and D-RAP. The diagram shows the short path; a long path is listed when the model finds one open. The model covers F2-layer propagation only and ignores sporadic E, auroral absorption and antenna gain.")
                }
            }
        }
    }

    private var rows: [Row] {
        guard let origin = paths.model?.origin else { return [] }
        let map = paths.shownMaps.first { $0.band == band }
        let model = paths.shownModel
        return Landmark.all.compactMap { landmark -> Row? in
            let (bearing, km) = PathModel.bearingAndDistance(from: origin, to: landmark.coordinate)
            guard km > 800 else { return nil }
            if let map, map.scale == .reliability {
                let percent = map.value(bearing: bearing, km: km)
                let level: SignalLevel = percent >= 75 ? .strong : (percent >= 50 ? .workable : (percent >= 10 ? .weak : .closed))
                return Row(landmark: landmark, bearing: bearing, km: km, level: level, longLevel: .closed, text: "\(Int(percent.rounded()))%")
            }
            guard let model else { return nil }
            let level = SignalLevel(snr: model.snr(band, to: landmark.coordinate))
            return Row(landmark: landmark, bearing: bearing, km: km, level: level,
                       longLevel: SignalLevel(snr: model.snr(band, to: landmark.coordinate, longPath: true)),
                       text: level == .closed ? level.label : "\(level.label) · \(level.mode)")
        }
        .sorted { $0.km < $1.km }
    }
}
