import SwiftUI

struct MetricDetailView: View {
    let metric: Metric
    @Environment(Store.self) private var store
    @Environment(\.isWide) private var isWide

    var body: some View {
        let snapshot = store.snapshot
        let value = snapshot?.value(metric)
        let band = value.map(metric.band)
        let series = snapshot?.series(metric) ?? []

        DetailColumns {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(value.map(metric.format) ?? "—")
                            .font(.system(size: 56, weight: .semibold, design: .rounded))
                            .contentTransition(.numericText())
                        Text(metric.unit)
                            .font(.title3.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)

                    StatusLabel(text: band?.label ?? "Unavailable", color: band?.level.color ?? .gray)
                        .font(.headline)

                    if let date = snapshot?.date(metric) {
                        Text(metric == .smoothedSSN ? "Predicted for this month" : "Observed \(date.localDateTime)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)

                if series.count > 1 {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(metric.chartTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        MetricChart(metric: metric, samples: series, detailed: true)
                            .frame(height: isWide ? 340 : 200)
                    }
                    .padding(.vertical, 8)
                }
            }

            if let extras = extras(snapshot), !extras.isEmpty {
                Section {
                    ForEach(extras, id: \.0) { title, value in
                        LabeledContent(title, value: value)
                    }
                }
            }

            if metric == .xray, let snapshot {
                FlareSection(flares: snapshot.flares)
            }
        } secondary: {
            Section("About") {
                Text(metric.about)
            }

            Section("On the Air") {
                Text(metric.onTheAir)
            }

            Section {
                ForEach(metric.scale) { row in
                    HStack {
                        StatusLabel(text: row.label, color: row.level.color)
                        Spacer()
                        Text(row.range)
                            .foregroundStyle(.secondary)
                        Image(systemName: "checkmark")
                            .fontWeight(.semibold)
                            .foregroundStyle(.tint)
                            .opacity(row.id == band?.id ? 1 : 0)
                            .accessibilityHidden(row.id != band?.id)
                            .accessibilityLabel("Current")
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Scale")
            } footer: {
                Text("Source: NOAA Space Weather Prediction Center")
            }
        }
        .navigationTitle(metric.title)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await store.refresh() }
    }

    private func extras(_ snapshot: Snapshot?) -> [(String, String)]? {
        guard let snapshot else { return nil }
        switch metric {
        case .sfi:
            return snapshot.sfi90DayMean.map { [("90-Day Mean", "\(Metric.sfi.format($0)) sfu")] }
        case .bz:
            return snapshot.bt.map { [("Total Field (Bt)", "\($0.formatted(.number.precision(.fractionLength(0)))) nT")] }
        case .xray:
            guard let peak = snapshot.xray.map(\.value).max() else { return nil }
            return [("6-Hour Peak", Metric.flareClass(peak))]
        case .kp:
            guard let peak = snapshot.kpSeries.suffix(8).map(\.value).max() else { return nil }
            return [("24-Hour Maximum", Metric.kp.format(peak))]
        default:
            return nil
        }
    }
}

/// Flares of class C and above from the last seven days.
private struct FlareSection: View {
    let flares: [Flare]

    var body: some View {
        let notable = flares.filter { $0.peakFlux >= 1e-6 }.prefix(8)
        Section {
            if notable.isEmpty {
                Text("No flares of class C or above in the last 7 days.")
                    .foregroundStyle(.secondary)
            }
            ForEach(notable) { flare in
                HStack {
                    StatusLabel(text: flare.peakClass, color: Metric.xray.band(for: flare.peakFlux).level.color)
                        .font(.body.weight(.medium))
                        .monospacedDigit()
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(flare.peak.localDateTime)
                        if let end = flare.end {
                            Text("\(Int((end.timeIntervalSince(flare.begin) / 60).rounded())) min")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("Recent Flares")
        } footer: {
            Text("Peak class, time of peak and duration. Class C and above.")
        }
    }
}
