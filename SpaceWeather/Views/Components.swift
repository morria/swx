import Charts
import SwiftUI

/// A colored dot paired with text, so status never relies on color alone.
struct StatusLabel: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(text)
        }
    }
}

/// The time series for a metric, drawn as bars or a line depending on the metric.
struct MetricChart: View {
    let metric: Metric
    let samples: [Sample]
    var detailed = false
    /// Names the threshold line. Small charts leave it out where the axis already says it.
    var labelsThreshold = true

    var body: some View {
        Chart {
            ForEach(samples) { sample in
                if let span = metric.barSpan {
                    RectangleMark(
                        xStart: .value("Time", sample.date.addingTimeInterval(span * 0.08)),
                        xEnd: .value("Time", sample.date.addingTimeInterval(span * 0.92)),
                        yStart: .value(metric.title, 0),
                        yEnd: .value(metric.title, max(sample.value, barFloor))
                    )
                    .foregroundStyle(metric.band(for: sample.value).level.color)
                    .cornerRadius(detailed ? 2 : 1)
                } else {
                    LineMark(
                        x: .value("Time", sample.date),
                        y: .value(metric.title, plotValue(sample.value))
                    )
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: detailed ? 2 : 1.5, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Color.accentColor)
                }
            }
            if detailed, let threshold {
                RuleMark(y: .value("Threshold", threshold.value))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(Color.secondary)
                    .annotation(position: metric == .bz ? .bottom : .top, alignment: .leading) {
                        if labelsThreshold {
                            Text(threshold.label)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
            }
            if detailed, metric == .smoothedSSN {
                RuleMark(x: .value("Now", Date()))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(Color.secondary)
            }
        }
        .metricYScale(metric, samples: samples)
        .metricYAxis(detailed ? metric : nil, samples: samples)
        .timeXAxis(detailed ? xAxis : nil, samples: samples)
        .chartLegend(.hidden)
        .accessibilityLabel("\(metric.title) chart")
    }

    private var xAxis: TimeAxis {
        switch metric {
        case .xray, .protons: .hours(2)
        case .kp, .dst: .days(2)
        case .wind, .bz: .hours(6)
        case .aIndex: .utcDays(2)
        case .sfi: .utcDays(14)
        case .ssn: .months
        default: .years
        }
    }

    /// Keeps a zero-height bar visible as a sliver.
    private var barFloor: Double { metric == .kp ? 0.12 : 0.4 }

    private var threshold: (value: Double, label: String)? {
        switch metric {
        case .kp: (5, "G1 storm")
        case .xray: (1e-5, "R1 blackout")
        case .protons: (10, "S1 storm")
        case .dst: (-50, "Storm")
        case .bz: (0, "South below")
        default: nil
        }
    }

    private func plotValue(_ value: Double) -> Double {
        switch metric {
        case .xray: max(value, 1e-8)
        case .protons: max(value, 0.1)
        default: value
        }
    }
}

/// A date axis. Times of day are shown in the device's time zone; series with one value
/// per UTC day keep UTC so their dates do not slip back a day.
struct TimeAxis {
    let component: Calendar.Component
    let count: Int
    let calendar: Calendar
    let format: Date.FormatStyle

    private static let local = Date.FormatStyle()
    private static let utc = Date.FormatStyle(timeZone: .gmt)

    static func hours(_ count: Int) -> TimeAxis {
        TimeAxis(component: .hour, count: count, calendar: .current, format: local.hour())
    }
    static func days(_ count: Int) -> TimeAxis {
        TimeAxis(component: .day, count: count, calendar: .current, format: local.month(.abbreviated).day())
    }
    static func utcDays(_ count: Int) -> TimeAxis {
        TimeAxis(component: .day, count: count, calendar: .utc, format: utc.month(.abbreviated).day())
    }
    static let months = TimeAxis(component: .month, count: 1, calendar: .utc, format: utc.month(.abbreviated))
    static let years = TimeAxis(component: .year, count: 1, calendar: .utc, format: utc.year())
}

extension View {
    /// Pass nil to hide the axis.
    @ViewBuilder
    func timeXAxis(_ axis: TimeAxis?, samples: [Sample]) -> some View {
        if let axis, let first = samples.first?.date, let last = samples.last?.date {
            chartXAxis {
                AxisMarks(values: .stride(by: axis.component, count: axis.count, calendar: axis.calendar)) { value in
                    AxisGridLine()
                    AxisTick()
                    // Skip a label that would be cut off at the trailing edge.
                    if let date = value.as(Date.self),
                       last.timeIntervalSince(date) > last.timeIntervalSince(first) * 0.12 {
                        AxisValueLabel(format: axis.format)
                    }
                }
            }
        } else {
            chartXAxis(.hidden)
        }
    }
}

private func protonCeiling(_ samples: [Sample]) -> Double {
    max(100, (samples.map(\.value).max() ?? 0) * 10)
}

private extension View {
    @ViewBuilder
    func metricYScale(_ metric: Metric, samples: [Sample]) -> some View {
        let peak = samples.map(\.value).max() ?? 0
        switch metric {
        case .kp:
            chartYScale(domain: 0...9)
        case .aIndex:
            chartYScale(domain: 0...max(30, peak * 1.1))
        case .xray:
            chartYScale(domain: 1e-8...1e-3, type: .log)
        case .protons:
            chartYScale(domain: 0.1...protonCeiling(samples), type: .log)
        default:
            chartYScale(domain: .automatic(includesZero: false))
        }
    }

    @ViewBuilder
    func metricYAxis(_ metric: Metric?, samples: [Sample]) -> some View {
        switch metric {
        case nil:
            chartYAxis(.hidden)
        case .xray:
            chartYAxis {
                AxisMarks(values: [1e-8, 1e-7, 1e-6, 1e-5, 1e-4]) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let flux = value.as(Double.self) {
                            Text(Metric.flareClass(flux).prefix(1))
                        }
                    }
                }
            }
        case .protons:
            chartYAxis {
                // Marks above the top of the scale would be drawn outside the chart.
                AxisMarks(values: [0.1, 1, 10, 100, 1000, 10000].filter { $0 <= protonCeiling(samples) }) { _ in
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
        case .kp:
            chartYAxis {
                AxisMarks(values: [0, 3, 6, 9])
            }
        default:
            self
        }
    }
}

/// A rounded card on the grouped background.
struct Card<Content: View>: View {
    /// Grow to the height of the row.
    var fills = false
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: fills ? .infinity : nil, alignment: fills ? .topLeading : .leading)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22, style: .continuous))
    }
}

extension Date {
    /// "9:26 PM", in the device's time zone and clock style.
    var localTime: String {
        formatted(date: .omitted, time: .shortened)
    }

    /// "Nov 22, 9:26 PM"
    var localDateTime: String {
        formatted(Date.FormatStyle().month(.abbreviated).day().hour().minute())
    }
}
