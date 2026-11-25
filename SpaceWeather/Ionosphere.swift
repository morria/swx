import Foundation

struct Coordinate: Equatable, Sendable {
    var latitude: Double
    var longitude: Double
}

/// A real-time picture of the ionosphere: F2-layer critical frequency and height from
/// NOAA GloTEC, plus flare and proton absorption from NOAA D-RAP.
struct Ionosphere: Sendable, Codable {
    let time: Date

    // GloTEC grid, row-major from the south-west corner.
    fileprivate let lonCount: Int
    fileprivate let latCount: Int
    fileprivate let lon0: Double
    fileprivate let lat0: Double
    fileprivate let lonStep: Double
    fileprivate let latStep: Double
    fileprivate let foF2: [Double]
    fileprivate let hmF2: [Double]

    fileprivate var absorption: AbsorptionGrid?

    /// F2 critical frequency (MHz) and peak height (km), bilinearly interpolated.
    func f2(at point: Coordinate) -> (foF2: Double, hmF2: Double) {
        var x = (point.longitude - lon0) / lonStep
        x -= (x / Double(lonCount)).rounded(.down) * Double(lonCount)
        let y = min(max((point.latitude - lat0) / latStep, 0), Double(latCount - 1))

        let x0 = Int(x) % lonCount, x1 = (x0 + 1) % lonCount
        let y0 = Int(y), y1 = min(y0 + 1, latCount - 1)
        let fx = x - x.rounded(.down), fy = y - Double(y0)

        func blend(_ grid: [Double]) -> Double {
            let south = grid[y0 * lonCount + x0] * (1 - fx) + grid[y0 * lonCount + x1] * fx
            let north = grid[y1 * lonCount + x0] * (1 - fx) + grid[y1 * lonCount + x1] * fx
            return south * (1 - fy) + north * fy
        }
        return (blend(foF2), blend(hmF2))
    }

    /// Highest frequency (MHz) suffering 1 dB of flare or proton absorption on a vertical path.
    func highestAffectedFrequency(at point: Coordinate) -> Double {
        absorption?.value(at: point) ?? 0
    }
}

extension Ionosphere {
    fileprivate init?(file: GloTECFile, time: Date, absorption: AbsorptionGrid?) {
        let points = file.features.compactMap { feature -> (lon: Double, lat: Double, nm: Double, hm: Double)? in
            guard feature.geometry.coordinates.count >= 2,
                  let nm = feature.properties.NmF2, let hm = feature.properties.hmF2 else { return nil }
            return (feature.geometry.coordinates[0], feature.geometry.coordinates[1], nm, hm)
        }
        let lons = Set(points.map(\.lon)).sorted()
        let lats = Set(points.map(\.lat)).sorted()
        guard lons.count > 1, lats.count > 1, points.count == lons.count * lats.count else { return nil }

        let lonStep = lons[1] - lons[0], latStep = lats[1] - lats[0]
        var foF2 = [Double](repeating: 0, count: points.count)
        var hmF2 = [Double](repeating: 300, count: points.count)
        for point in points {
            let x = Int(((point.lon - lons[0]) / lonStep).rounded())
            let y = Int(((point.lat - lats[0]) / latStep).rounded())
            guard x >= 0, x < lons.count, y >= 0, y < lats.count else { continue }
            // Plasma frequency: f [Hz] = 8.98 · √(electron density [m⁻³]).
            foF2[y * lons.count + x] = 8.98e-6 * max(point.nm, 0).squareRoot()
            hmF2[y * lons.count + x] = point.hm
        }
        self.init(
            time: time, lonCount: lons.count, latCount: lats.count,
            lon0: lons[0], lat0: lats[0], lonStep: lonStep, latStep: latStep,
            foF2: foF2, hmF2: hmF2, absorption: absorption
        )
    }
}

/// NOAA OVATION aurora forecast: probability (0–100) of visible aurora on a 1° grid.
struct AuroraGrid: Sendable {
    let time: Date
    /// Indexed `longitude * 181 + (latitude + 90)`, longitude 0…359 east.
    fileprivate let values: [UInt8]

    func probability(longitude: Int, latitude: Int) -> Int {
        let lon = ((longitude % 360) + 360) % 360
        let lat = min(max(latitude, -90), 90) + 90
        return Int(values[lon * 181 + lat])
    }
}

private struct AbsorptionGrid: Sendable, Codable {
    let longitudes: [Double]
    let latitudes: [Double]
    let values: [[Double]]

    func value(at point: Coordinate) -> Double {
        guard let row = nearest(latitudes, point.latitude),
              let column = nearest(longitudes, point.longitude),
              values[row].indices.contains(column) else { return 0 }
        return values[row][column]
    }

    private func nearest(_ axis: [Double], _ target: Double) -> Int? {
        axis.indices.min { abs(axis[$0] - target) < abs(axis[$1] - target) }
    }
}

extension SWPC {
    static func fetchIonosphere() async -> Ionosphere? {
        async let absorption = fetchAbsorption()

        let folder = "products/glotec/geojson_2d_urt/"
        var index = await get("products/glotec/geojson_2d_urt.json", [GloTECIndexEntry].self) ?? []
        if index.isEmpty, let listing = await getText(folder) {
            // NOAA's index is sometimes empty while the files are still there;
            // read the newest names from the folder listing instead.
            index = listing.matches(of: /href="(glotec_[^"]+\.geojson)"/).suffix(3).map {
                GloTECIndexEntry(url: folder + $0.1, time_tag: "")
            }
        }
        // The index can list the newest file a few minutes before it is published,
        // so fall back through the most recent entries.
        var loaded: (entry: GloTECIndexEntry, file: GloTECFile)?
        for entry in index.suffix(3).reversed() {
            if let file = await get(String(entry.url.drop(while: { $0 == "/" })), GloTECFile.self) {
                loaded = (entry, file)
                break
            }
        }
        guard let (latest, file) = loaded else { return nil }

        return Ionosphere(file: file, time: parseDate(file.time_tag ?? latest.time_tag) ?? Date(), absorption: await absorption)
    }

    /// The ionosphere NOAA measured at a past time, from its month-long archive.
    /// Results are kept on disk, since each download is about 2.5 MB.
    static func fetchIonosphere(at date: Date) async -> Ionosphere? {
        // Files are stamped at 5, 15, 25… minutes past the hour.
        let slot = ((date.timeIntervalSince1970 - 300) / 600).rounded(.down) * 600 + 300
        let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "ionosphere")
        try? FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)

        let format = Date.VerbatimFormatStyle(
            format: "\(year: .defaultDigits)\(month: .twoDigits)\(day: .twoDigits)T\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)00Z",
            timeZone: .gmt, calendar: .utc
        )
        for step in 0..<3 {
            let time = Date(timeIntervalSince1970: slot - Double(step) * 600)
            let name = "glotec_icao_\(time.formatted(format))"
            let stored = cache.appending(path: name + ".json")
            if let data = try? Data(contentsOf: stored), let saved = try? JSONDecoder().decode(Ionosphere.self, from: data) {
                return saved
            }
            if let file = await get("products/glotec/geojson_2d_urt/\(name).geojson", GloTECFile.self),
               let ionosphere = Ionosphere(file: file, time: time, absorption: nil) {
                try? JSONEncoder().encode(ionosphere).write(to: stored)
                return ionosphere
            }
        }
        return nil
    }

    /// Removes archived ionospheres that are too old to be reused.
    static func pruneIonosphereCache() {
        let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "ionosphere")
        let files = (try? FileManager.default.contentsOfDirectory(at: cache, includingPropertiesForKeys: [.creationDateKey])) ?? []
        for file in files {
            let created = (try? file.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            if Date().timeIntervalSince(created) > 36 * 3600 { try? FileManager.default.removeItem(at: file) }
        }
    }

    static func fetchAurora() async -> AuroraGrid? {
        guard let file = await get("json/ovation_aurora_latest.json", AuroraFile.self) else { return nil }
        var values = [UInt8](repeating: 0, count: 360 * 181)
        for point in file.coordinates where point.count >= 3 {
            let lon = Int(point[0]), lat = Int(point[1]) + 90
            guard (0..<360).contains(lon), (0...180).contains(lat) else { continue }
            values[lon * 181 + lat] = UInt8(min(max(point[2], 0), 100))
        }
        return AuroraGrid(time: parseDate(file.forecastTime) ?? Date(), values: values)
    }

    /// Parses the D-RAP table: a row of longitudes, then one "lat | values…" row per latitude.
    private static func fetchAbsorption() async -> AbsorptionGrid? {
        guard let text = await getText("text/drap_global_frequencies.txt") else { return nil }
        var longitudes: [Double] = []
        var latitudes: [Double] = []
        var values: [[Double]] = []

        for line in text.split(separator: "\n") where !line.hasPrefix("#") && !line.hasPrefix("-") {
            if let bar = line.firstIndex(of: "|") {
                guard let latitude = Double(line[..<bar].trimmingCharacters(in: .whitespaces)) else { continue }
                latitudes.append(latitude)
                values.append(line[line.index(after: bar)...].split(separator: " ").compactMap { Double($0) })
            } else if longitudes.isEmpty {
                longitudes = line.split(separator: " ").compactMap { Double($0) }
            }
        }
        guard !longitudes.isEmpty, !latitudes.isEmpty else { return nil }
        return AbsorptionGrid(longitudes: longitudes, latitudes: latitudes, values: values)
    }
}

private struct AuroraFile: Decodable {
    let forecastTime: String
    let coordinates: [[Double]]

    enum CodingKeys: String, CodingKey {
        case forecastTime = "Forecast Time"
        case coordinates
    }
}

private struct GloTECIndexEntry: Decodable {
    let url: String
    let time_tag: String
}

private struct GloTECFile: Decodable {
    struct Feature: Decodable {
        struct Geometry: Decodable { let coordinates: [Double] }
        struct Properties: Decodable {
            let NmF2: Double?
            let hmF2: Double?
        }
        let geometry: Geometry
        let properties: Properties
    }
    let time_tag: String?
    let features: [Feature]
}
