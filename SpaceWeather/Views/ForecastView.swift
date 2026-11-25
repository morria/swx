import Charts
import SwiftUI

struct ForecastView: View {
    @Environment(Store.self) private var store

    var body: some View {
        NavigationStack {
            Group {
                if let snapshot = store.snapshot {
                    list(snapshot)
                } else if store.lastRefreshFailed {
                    ContentUnavailableView {
                        Label("Can’t Load Forecast", systemImage: "wifi.slash")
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
            .navigationTitle("Forecast")
            .toolbarTitleDisplayMode(.inlineLarge)
        }
    }

    private func list(_ snapshot: Snapshot) -> some View {
        let predictedKp = snapshot.kpForecast.filter(\.predicted)
        let days = outlookDays(snapshot)
        let flux = snapshot.outlook.compactMap { day in day.f107.map { Sample(date: day.date, value: $0) } }
        let ap = snapshot.outlook.compactMap { day in day.ap.map { Sample(date: day.date, value: $0) } }

        return List {
            if !days.isEmpty {
                Section {
                    ForEach(days) { day in
                        DayRow(day: day)
                    }
                } header: {
                    Text("Next 3 Days")
                } footer: {
                    Text("Chance of R1–R2 and R3 or greater radio blackouts, chance of an S1 or greater radiation storm, and the highest predicted Kp. NOAA issues these for UTC days.")
                }
            }

            if !predictedKp.isEmpty {
                Section("Predicted K Index") {
                    Chart {
                        ForEach(predictedKp) { entry in
                            RectangleMark(
                                xStart: .value("Time", entry.date.addingTimeInterval(900)),
                                xEnd: .value("Time", entry.date.addingTimeInterval(3 * 3600 - 900)),
                                yStart: .value("Kp", 0),
                                yEnd: .value("Kp", max(entry.kp, 0.12))
                            )
                            .foregroundStyle(Metric.kp.band(for: entry.kp).level.color)
                            .cornerRadius(2)
                        }
                        RuleMark(y: .value("Storm", 5))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .foregroundStyle(Color.secondary)
                            .annotation(position: .top, alignment: .leading) {
                                Text("G1 storm")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                    }
                    .chartYScale(domain: 0...9)
                    .chartXScale(domain: predictedKp[0].date...predictedKp[predictedKp.count - 1].date.addingTimeInterval(3 * 3600))
                    .chartYAxis { AxisMarks(values: [0, 3, 6, 9]) }
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day, calendar: .current)) { value in
                            AxisGridLine()
                            AxisTick()
                            // Skip a label that would be cut off at the trailing edge.
                            if let date = value.as(Date.self), let last = predictedKp.last?.date,
                               last.timeIntervalSince(date) > 9 * 3600 {
                                AxisValueLabel(format: Date.FormatStyle().weekday(.abbreviated))
                            }
                        }
                    }
                    .frame(height: 160)
                    .padding(.vertical, 8)
                    .accessibilityLabel("Predicted K index chart")
                }
            }

            if flux.count > 1 {
                Section {
                    outlookChart(title: "Solar Flux", unit: "sfu", samples: flux, metric: .sfi)
                    if ap.count > 1 {
                        outlookChart(title: "A Index", unit: "", samples: ap, metric: .aIndex)
                    }
                } header: {
                    Text("45-Day Outlook")
                } footer: {
                    Text("Use these daily values as inputs when planning ahead for a contest or DXpedition.")
                }
            }

            if snapshot.cycle.count > 1 {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        chartHeader("Smoothed Sunspot Number", range: snapshot.cycle)
                        MetricChart(metric: .smoothedSSN, samples: snapshot.cycle, detailed: true)
                            .frame(height: 160)
                    }
                    .padding(.vertical, 8)
                } header: {
                    Text("Solar Cycle")
                } footer: {
                    Text("Source: NOAA Space Weather Prediction Center")
                }
            }
        }
        .refreshable { await store.refresh() }
    }

    private func outlookChart(title: String, unit: String, samples: [Sample], metric: Metric) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            chartHeader(title, range: samples, unit: unit)
            Chart(samples) { sample in
                if metric == .aIndex {
                    RectangleMark(
                        xStart: .value("Day", sample.date.addingTimeInterval(7000)),
                        xEnd: .value("Day", sample.date.addingTimeInterval(86400 - 7000)),
                        yStart: .value(title, 0),
                        yEnd: .value(title, sample.value)
                    )
                    .foregroundStyle(metric.band(for: sample.value).level.color)
                    .cornerRadius(1)
                } else {
                    LineMark(x: .value("Day", sample.date), y: .value(title, sample.value))
                        .interpolationMethod(.monotone)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .chartYScale(domain: .automatic(includesZero: metric == .aIndex))
            .timeXAxis(.utcDays(14), samples: samples)
            .frame(height: 140)
            .accessibilityLabel("\(title) outlook chart")
        }
        .padding(.vertical, 8)
    }

    private func chartHeader(_ title: String, range samples: [Sample], unit: String = "") -> some View {
        let values = samples.map(\.value)
        let low = (values.min() ?? 0).formatted(.number.precision(.fractionLength(0)))
        let high = (values.max() ?? 0).formatted(.number.precision(.fractionLength(0)))
        return HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Spacer()
            Text("\(low)–\(high) \(unit)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private func outlookDays(_ snapshot: Snapshot) -> [ForecastDay] {
        (1...3).compactMap { offset in
            guard let scale = snapshot.scales[offset], let date = scale.date else { return nil }
            // Today's maximum includes the hours already observed.
            let kp = snapshot.kpForecast
                .filter { Calendar.utc.isDate($0.date, inSameDayAs: date) }
                .map(\.kp)
                .max()
            return ForecastDay(date: date, isToday: offset == 1, scale: scale, maxKp: kp)
        }
    }
}

private struct ForecastDay: Identifiable {
    let date: Date
    let isToday: Bool
    let scale: ScaleDay
    let maxKp: Double?
    var id: Date { date }
}

private struct DayRow: View {
    let day: ForecastDay

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(day.isToday ? "Today" : day.date.formatted(Date.FormatStyle(timeZone: .gmt).weekday(.wide)))
                    .font(.headline)
                Text(day.date.formatted(Date.FormatStyle(timeZone: .gmt).month(.abbreviated).day()))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            stat("R1–R2", percent(day.scale.rMinorProbability))
            stat("R3+", percent(day.scale.rMajorProbability))
            stat("S1+", percent(day.scale.sProbability))
            stat("Kp", day.maxKp.map(Metric.kp.format) ?? "—",
                 color: day.maxKp.map { Metric.kp.band(for: $0).level.color })
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func percent(_ value: Int?) -> String {
        value.map { "\($0)%" } ?? "—"
    }

    private func stat(_ title: String, _ value: String, color: Color? = nil) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 4) {
                if let color {
                    Circle()
                        .fill(color)
                        .frame(width: 7, height: 7)
                        .accessibilityHidden(true)
                }
                Text(value)
                    .font(.body.weight(.medium))
                    .monospacedDigit()
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(minWidth: 50)
    }
}
