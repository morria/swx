import SwiftUI

struct NowView: View {
    @Environment(Store.self) private var store
    @Environment(\.isWide) private var isWide
    @Environment(\.fitsStatus) private var fitsStatus
    @State private var showingSettings = false
    @ScaledMetric private var tileMinimum: CGFloat = 156

    var body: some View {
        NavigationStack {
            Group {
                if let snapshot = store.snapshot {
                    if isWide {
                        wideContent(snapshot)
                    } else {
                        content(snapshot)
                    }
                } else if store.lastRefreshFailed {
                    ContentUnavailableView {
                        Label("Can’t Load Space Weather", systemImage: "wifi.slash")
                    } description: {
                        Text("Check your internet connection and try again.")
                    } actions: {
                        Button("Try Again") {
                            Task { await store.refresh() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    ProgressView()
                        .controlSize(.large)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Space Weather")
            .toolbarTitleDisplayMode(.inlineLarge)
            .navigationSubtitle(subtitle)
            .toolbar {
                PadStatus(text: subtitle, isShown: fitsStatus)
                SettingsButton(isPresented: $showingSettings)
            }
            .sheet(isPresented: $showingSettings) { SettingsView() }
            .navigationDestination(for: Metric.self) { metric in
                MetricDetailView(metric: metric)
            }
        }
    }

    private var subtitle: String {
        guard let snapshot = store.snapshot else { return "" }
        return store.lastRefreshFailed
            ? "Couldn’t update · Last \(snapshot.fetched.localTime)"
            : "Updated \(snapshot.fetched.localTime)"
    }

    /// Every metric with a readable chart, sized to fill the window.
    private func wideContent(_ snapshot: Snapshot) -> some View {
        PadPage { size in
            let columns = size.width >= 1100 ? 4 : 2
            let rows: CGFloat = columns == 4 ? 3 : 6
            // What is left after the summary, headings and spacing, shared between the rows of charts.
            let chart = min(max((size.height - 262) / rows - 106, 84), 180)

            VStack(alignment: .leading, spacing: 18) {
                SummaryCard(snapshot: snapshot, isWide: true)
                PadSection(title: "Solar") {
                    wideGrid(snapshot, [.sfi, .ssn, .smoothedSSN, .xray], columns, chart)
                }
                PadSection(title: "Geomagnetic") {
                    wideGrid(snapshot, [.kp, .aIndex, .dst, .bz], columns, chart)
                }
                // The particle metrics fill half a row of four, and flares take the other half.
                let layout = columns == 4 ? AnyLayout(HStackLayout(alignment: .top, spacing: 12)) : AnyLayout(VStackLayout(spacing: 18))
                layout {
                    PadSection(title: "Particles") {
                        wideGrid(snapshot, [.wind, .protons], 2, chart)
                    }
                    PadSection(title: "Recent Flares") {
                        NavigationLink(value: Metric.xray) {
                            FlaresCard(flares: snapshot.flares)
                                .contentShape(.rect(cornerRadius: 22))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Text((fitsStatus ? "" : "\(subtitle). ") + "Data from the NOAA Space Weather Prediction Center.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .refreshable { await store.refresh() }
    }

    private func wideGrid(_ snapshot: Snapshot, _ metrics: [Metric], _ columns: Int, _ chart: CGFloat) -> some View {
        TileRows(items: metrics, columns: columns) { metric in
            NavigationLink(value: metric) {
                WideMetricTile(metric: metric, snapshot: snapshot, chartHeight: chart)
            }
            .buttonStyle(.plain)
        }
    }

    private func content(_ snapshot: Snapshot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                SummaryCard(snapshot: snapshot)

                section("Solar") {
                    grid(snapshot, [.sfi, .ssn, .smoothedSSN, .xray])
                }
                section("Geomagnetic") {
                    grid(snapshot, [.kp, .aIndex, .dst, .bz])
                }
                section("Particles") {
                    grid(snapshot, [.wind, .protons])
                }
                Text("Data from the NOAA Space Weather Prediction Center.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await store.refresh() }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func grid(_ snapshot: Snapshot, _ metrics: [Metric]) -> some View {
        // A lone tile spans the full width rather than sitting in half a row.
        let columns = metrics.count == 1
            ? [GridItem(.flexible())]
            : [GridItem(.adaptive(minimum: tileMinimum), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(metrics) { metric in
                NavigationLink(value: metric) {
                    MetricTile(metric: metric, snapshot: snapshot)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct SummaryCard: View {
    let snapshot: Snapshot
    /// Puts the scales beside the headline instead of below it.
    var isWide = false

    var body: some View {
        Card {
            let layout = isWide ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            layout {
                if let headline = snapshot.headline {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(headline.title)
                            .font(.title2.bold())
                        Text(headline.detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: isWide ? .infinity : nil, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
                if let today = snapshot.scales[0] {
                    if snapshot.headline != nil, !isWide {
                        Divider()
                    }
                    HStack(alignment: .top) {
                        scale("R", today.r, "Radio Blackouts")
                        scale("S", today.s, "Radiation Storms")
                        scale("G", today.g, "Geomagnetic Storms")
                    }
                    .frame(maxWidth: isWide ? 400 : nil)
                }
            }
        }
    }

    private func scale(_ letter: String, _ value: Int?, _ name: String) -> some View {
        VStack(spacing: 2) {
            Text(value.map { "\(letter)\($0)" } ?? "\(letter)–")
                .font(.system(.title2, design: .rounded, weight: .semibold))
                .foregroundStyle(color(value))
            Text(name)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(value.map { $0 == 0 ? "None" : "Level \($0) of 5" } ?? "Unavailable")
    }

    private func color(_ value: Int?) -> Color {
        switch value {
        case .none: .secondary
        case 0: .primary
        case 1: .yellow
        case 2: .orange
        default: .red
        }
    }
}

private struct MetricTile: View {
    let metric: Metric
    let snapshot: Snapshot

    var body: some View {
        let value = snapshot.value(metric)
        let band = value.map(metric.band)
        let series = snapshot.series(metric)

        Card {
            VStack(alignment: .leading, spacing: 6) {
                Label(metric.title, systemImage: metric.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value.map(metric.format) ?? "—")
                        .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                        .contentTransition(.numericText())
                    Text(metric.unit)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)

                StatusLabel(text: band?.label ?? "Unavailable", color: band?.level.color ?? .gray)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                if series.count > 1 {
                    MetricChart(metric: metric, samples: series)
                        .frame(height: 36)
                        .padding(.top, 4)
                        .accessibilityHidden(true)
                }
            }
        }
        .contentShape(.rect(cornerRadius: 22))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(metric.title)
        .accessibilityValue("\(value.map(metric.format) ?? "Unavailable") \(metric.unit), \(band?.label ?? "")")
        .accessibilityAddTraits(.isButton)
    }
}

/// A metric with its chart drawn large enough for axes and storm thresholds.
private struct WideMetricTile: View {
    let metric: Metric
    let snapshot: Snapshot
    let chartHeight: CGFloat

    var body: some View {
        let value = snapshot.value(metric)
        let band = value.map(metric.band)
        let series = snapshot.series(metric)

        Card(fills: true) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Label(metric.title, systemImage: metric.symbol)
                        .font(.subheadline.weight(.semibold))
                        .layoutPriority(1)
                    Spacer(minLength: 8)
                    Text(metric.chartTitle)
                        .font(.caption)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(height: 20)

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value.map(metric.format) ?? "—")
                        .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                        .contentTransition(.numericText())
                    Text(metric.unit)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    StatusLabel(text: band?.label ?? "Unavailable", color: band?.level.color ?? .gray)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)

                Group {
                    if series.count > 1 {
                        MetricChart(metric: metric, samples: series, detailed: true, labelsThreshold: metric != .bz)
                    } else {
                        Text("No recent data")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(height: chartHeight)
                .accessibilityHidden(true)
            }
        }
        .contentShape(.rect(cornerRadius: 22))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(metric.title)
        .accessibilityValue("\(value.map(metric.format) ?? "Unavailable") \(metric.unit), \(band?.label ?? "")")
        .accessibilityAddTraits(.isButton)
    }
}

/// The latest flares of class C and above, newest first, in two columns.
private struct FlaresCard: View {
    let flares: [Flare]

    var body: some View {
        let notable = flares.filter { $0.peakFlux >= 1e-6 }
        let shown = Array(notable.prefix(8))
        Card(fills: true) {
            VStack(alignment: .leading, spacing: 12) {
                Text(notable.isEmpty ? "No flares of class C or above in the last 7 days" : "\(notable.count) of class C or above in the last 7 days")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(height: 20)
                HStack(alignment: .top, spacing: 24) {
                    column(shown.prefix(4))
                    column(shown.dropFirst(4))
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func column(_ flares: ArraySlice<Flare>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(flares) { flare in
                HStack(spacing: 10) {
                    StatusLabel(text: flare.peakClass, color: Metric.xray.band(for: flare.peakFlux).level.color)
                        .fontWeight(.medium)
                        .frame(width: 64, alignment: .leading)
                    Text(flare.peak.localDateTime)
                    Spacer(minLength: 0)
                    if let end = flare.end {
                        Text("\(Int((end.timeIntervalSince(flare.begin) / 60).rounded())) min")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
