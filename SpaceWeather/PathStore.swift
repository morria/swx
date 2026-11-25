import Foundation
import Voacap
import Observation

/// Fetches the ionosphere and computes the per-band polar maps for the station.
@MainActor
@Observable
final class PathStore {
    private(set) var maps: [BandMap] = []
    private(set) var model: PathModel?
    private(set) var overhead: Overhead?
    private(set) var aurora: AuroraGrid?
    private(set) var isLoading = false
    private(set) var failed = false

    private var ionosphere: Ionosphere?
    private var fetched: Date?

    // MARK: What the maps show

    enum Layer: String, CaseIterable, Identifiable {
        case live, voacap
        var id: String { rawValue }
        var title: String { self == .live ? "Live Model" : "VOACAP" }
    }

    /// One hour of the forecast from the live model.
    struct Frame: Sendable {
        let model: PathModel
        let maps: [BandMap]
    }

    var layer = Layer.live {
        didSet { loadShown() }
    }
    /// Hours ahead of now, 0…24.
    var offset = 0 {
        didSet { loadShown() }
    }

    /// Start whatever calculation the selected layer and hour still need.
    private func loadShown() {
        switch layer {
        case .live: if offset > 0 { loadForecast() }
        case .voacap: loadVoacap()
        }
    }
    static let hours = 24

    private(set) var forecast: [Int: Frame] = [:]
    /// Hours finished so far while a forecast loads.
    private(set) var forecastProgress: Int?
    private var forecastTask: Task<Void, Never>?
    private var forecastBase = Date.distantPast

    // MARK: VOACAP

    /// What a set of VOACAP runs depends on. Mode and power are applied afterwards.
    private struct VoacapKey: Equatable {
        var latitude: Double
        var longitude: Double
        var month: Int
        var ssn: Int
    }

    /// VOACAP runs by UT hour of day.
    private(set) var voacapAreas: [Int: VoacapArea] = [:]
    /// Hours finished so far while VOACAP runs.
    private(set) var voacapProgress: Int?
    private var voacapKey: VoacapKey?
    private var voacapTask: Task<Void, Never>?
    private var voacapGeneration = 0
    @ObservationIgnored private var voacapCache: (mode: OperatingMode, watts: Double, maps: [Int: [BandMap]])?

    /// VOACAP runs on the device for wherever the station is.
    var voacapAvailable: Bool { model != nil && VoacapCoefficients.bundled != nil }
    /// The sunspot number the VOACAP runs use.
    var voacapSSN: Int { voacapKey?.ssn ?? Int((model?.sunspotNumber ?? 80).rounded()) }

    private var shownHour: Int { Calendar.utc.component(.hour, from: shownDate) }

    /// Runs VOACAP for each hour of the day, starting with the hour on screen.
    func loadVoacap() {
        guard layer == .voacap, let model, let coefficients = VoacapCoefficients.bundled else { return }
        let key = VoacapKey(latitude: model.origin.latitude, longitude: model.origin.longitude,
                            month: Calendar.utc.component(.month, from: model.date),
                            ssn: min(max(Int(model.sunspotNumber.rounded()), 0), 300))
        if key != voacapKey {
            voacapTask?.cancel()
            voacapTask = nil
            voacapAreas = [:]
            voacapCache = nil
            voacapKey = key
        }
        guard voacapTask == nil, voacapAreas.count < 24 else { return }
        voacapGeneration += 1
        let generation = voacapGeneration
        voacapProgress = voacapAreas.count
        voacapTask = Task {
            while voacapAreas.count < 24 {
                // The hour on screen first, then the hours that follow it.
                let first = shownHour
                guard let hour = (0..<24).map({ (first + $0) % 24 }).first(where: { voacapAreas[$0] == nil }) else { break }
                let request = VoacapArea.Request(latitude: key.latitude, longitude: key.longitude,
                                                 month: key.month, ssn: key.ssn, hour: hour)
                let area = await VoacapArea.compute(request, frequencies: VoacapMaps.frequencies,
                                                    bearings: BandMap.bearingCount, rings: BandMap.ringCount,
                                                    ringKm: BandMap.ringKm, coefficients: coefficients)
                // A newer run has taken over if the station or month changed meanwhile.
                guard !Task.isCancelled, generation == voacapGeneration, let area else { return }
                voacapAreas[hour] = area
                voacapCache?.maps[hour] = nil
                voacapProgress = voacapAreas.count
            }
            voacapProgress = nil
            voacapTask = nil
        }
    }

    /// The time the selected maps are for.
    var shownDate: Date { date(at: offset) }

    /// The time the maps `offset` hours ahead are for.
    func date(at offset: Int) -> Date {
        let now = model?.date ?? Date()
        return offset == 0 ? now : (layer == .live && !forecast.isEmpty ? forecastBase : now).addingTimeInterval(Double(offset) * 3600)
    }

    var shownModel: PathModel? {
        layer == .live ? (offset == 0 ? model : forecast[offset]?.model) : nil
    }

    var shownMaps: [BandMap] { maps(at: offset) }

    /// The selected layer's maps `offset` hours ahead; empty until that hour is calculated.
    func maps(at offset: Int) -> [BandMap] {
        switch layer {
        case .live:
            return offset == 0 ? maps : forecast[offset]?.maps ?? []
        case .voacap:
            let hour = Calendar.utc.component(.hour, from: date(at: offset))
            guard let area = voacapAreas[hour] else { return [] }
            let watts = model?.transmitter.powerWatts ?? 100
            if voacapCache?.mode != mode || voacapCache?.watts != watts { voacapCache = (mode, watts, [:]) }
            if let cached = voacapCache?.maps[hour] { return cached }
            let maps = VoacapMaps.maps(area, mode: mode, powerWatts: watts)
            voacapCache?.maps[hour] = maps
            return maps
        }
    }

    /// Computes the next 24 hours from the ionosphere NOAA measured at the same times yesterday.
    func loadForecast() {
        guard forecastTask == nil, forecast.count < Self.hours, let base = model else { return }
        if forecast.isEmpty { forecastBase = base.date }
        forecastProgress = forecast.count
        forecastTask = Task {
            SWPC.pruneIonosphereCache()
            let start = forecastBase
            let pending = (1...Self.hours).filter { forecast[$0] == nil }
            // Four downloads at a time.
            for first in stride(from: 0, to: pending.count, by: 4) {
                let batch = Array(pending[first..<min(first + 4, pending.count)])
                let frames = await withTaskGroup(of: (Int, Frame?).self, returning: [(Int, Frame?)].self) { group in
                    for hour in batch {
                        group.addTask {
                            let date = start.addingTimeInterval(Double(hour) * 3600)
                            guard let ionosphere = await SWPC.fetchIonosphere(at: date.addingTimeInterval(-86400)) else { return (hour, nil) }
                            let model = PathModel(origin: base.origin, ionosphere: ionosphere, sunspotNumber: base.sunspotNumber, date: date, transmitter: base.transmitter)
                            return (hour, Frame(model: model, maps: model.maps()))
                        }
                    }
                    var frames: [(Int, Frame?)] = []
                    for await frame in group { frames.append(frame) }
                    return frames
                }
                // Discard results for a station or transmitter that has since changed.
                guard !Task.isCancelled, model?.origin == base.origin, model?.transmitter == base.transmitter else { return }
                for (hour, frame) in frames {
                    if let frame { forecast[hour] = frame }
                }
                forecastProgress = forecast.count
            }
            forecastProgress = nil
            forecastTask = nil
        }
    }

    private var request: (origin: Coordinate, transmitter: Transmitter, sunspotNumber: Double)?

    /// The mode the current maps were computed for.
    var mode: OperatingMode { model?.transmitter.mode ?? .cw }
    var powerText: String { (model?.transmitter ?? Transmitter()).powerText }
    private var forceFetch = false

    func update(origin: Coordinate, transmitter: Transmitter, sunspotNumber: Double, force: Bool = false) async {
        // A request that arrives mid-update is picked up when the current one finishes.
        request = (origin, transmitter, sunspotNumber)
        forceFetch = forceFetch || force
        // The work runs in its own task so that a cancelled caller (a view task whose
        // identity changed) cannot cancel the download part-way through.
        if worker == nil {
            worker = Task {
                await run()
                worker = nil
            }
        }
        await worker?.value
    }

    private var worker: Task<Void, Never>?

    private func run() async {
        isLoading = true
        defer { isLoading = false }

        while let (origin, transmitter, sunspotNumber) = request {
            request = nil

            // GloTEC updates every ten minutes.
            if forceFetch || ionosphere == nil || Date().timeIntervalSince(fetched ?? .distantPast) > 600 {
                forceFetch = false
                async let aurora = SWPC.fetchAurora()
                if let fresh = await SWPC.fetchIonosphere() {
                    ionosphere = fresh
                    fetched = Date()
                }
                if let fresh = await aurora {
                    self.aurora = fresh
                }
            }
            guard let ionosphere else {
                failed = true
                continue
            }

            let model = PathModel(origin: origin, ionosphere: ionosphere, sunspotNumber: sunspotNumber, date: Date(), transmitter: transmitter)
            let maps = await Task.detached(priority: .userInitiated) { model.maps() }.value
            // A new station or transmitter makes the forecast hours stale.
            if self.model?.origin != origin || self.model?.transmitter != transmitter
                || model.date.timeIntervalSince(forecastBase) > 1800 {
                forecastTask?.cancel()
                forecastTask = nil
                forecastProgress = nil
                forecast = [:]
                voacapCache = nil
            }
            self.model = model
            overhead = model.overhead()
            self.maps = maps
            failed = false
            voacapCache = nil
            loadShown()
        }
    }

    var observed: Date? { ionosphere?.time }
}
