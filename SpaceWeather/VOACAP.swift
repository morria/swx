import Foundation
import Voacap

/// Turns VOACAP runs made on the device into the app's band maps.
enum VoacapMaps {
    /// One frequency per band. VOACAP's range starts at 2 MHz, so 160 m is run there.
    static let frequencies: [Float] = Band.all.map { Float(max($0.mhz, 2.0)) }

    /// The signal-to-noise ratio a mode needs, in a 1 Hz bandwidth: the same
    /// thresholds as `SignalLevel` (in 2.5 kHz) plus 34 dB.
    static func requiredSNR(_ mode: OperatingMode) -> Float {
        switch mode {
        case .ft8: 16
        case .cw: 31
        case .ssb: 44
        }
    }

    /// Maps of circuit reliability, in percent of days, for a mode and transmitter power.
    static func maps(_ area: VoacapArea, mode: OperatingMode, powerWatts: Double) -> [BandMap] {
        let required = requiredSNR(mode)
        // Signal power, and so the signal-to-noise ratio, scales directly with transmitter power.
        let gain = Float(10 * log10(max(powerWatts, 0.001) / VoacapArea.referenceWatts))
        return Band.all.enumerated().map { index, band in
            let snr = area.snr[index], low = area.low[index], high = area.high[index]
            let values = snr.indices.map { cell -> Float in
                let reliability = VoacapArea.reliability(snr: snr[cell] + gain, low: low[cell], high: high[cell], required: required)
                return (reliability * 100).rounded()
            }
            return BandMap(band: band, snr: values, scale: .reliability)
        }
    }

    static func monthName(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(timeZone: .gmt).month(.wide))
    }
}
