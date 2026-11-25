import SwiftUI

struct NowView: View {
    @Environment(Store.self) private var store
    @State private var showingSettings = false
    @ScaledMetric private var tileMinimum: CGFloat = 156

    var body: some View {
        NavigationStack {
            Group {
                if let snapshot = store.snapshot {
                    content(snapshot)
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
            .toolbar { SettingsButton(isPresented: $showingSettings) }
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

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                if let headline = snapshot.headline {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(headline.title)
                            .font(.title2.bold())
                        Text(headline.detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let today = snapshot.scales[0] {
                    if snapshot.headline != nil {
                        Divider()
                    }
                    HStack(alignment: .top) {
                        scale("R", today.r, "Radio Blackouts")
                        scale("S", today.s, "Radiation Storms")
                        scale("G", today.g, "Geomagnetic Storms")
                    }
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
