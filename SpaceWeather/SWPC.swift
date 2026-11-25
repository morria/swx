import Foundation

/// Client for the public NOAA Space Weather Prediction Center data service.
enum SWPC {
    private static let base = URL(string: "https://services.swpc.noaa.gov/")!

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 20
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    static func fetch(previous: Snapshot? = nil) async -> Snapshot {
        async let kp = get("products/noaa-planetary-k-index.json", [KpRow].self)
        async let kpForecast = get("products/noaa-planetary-k-index-forecast.json", [KpForecastRow].self)
        async let flux = get("json/f107_cm_flux.json", [FluxRow].self)
        async let ssn = get("json/solar-cycle/swpc_observed_ssn.json", [SSNRow].self)
        async let cycle = get("json/solar-cycle/predicted-solar-cycle.json", [CycleRow].self)
        async let xray = get("json/goes/primary/xrays-6-hour.json", [GOESRow].self)
        async let protons = get("json/goes/primary/integral-protons-6-hour.json", [GOESRow].self)
        async let wind = get("products/summary/solar-wind-speed.json", [WindRow].self)
        async let mag = get("products/summary/solar-wind-mag-field.json", [MagRow].self)
        async let scales = get("products/noaa-scales.json", [String: ScaleRow].self)
        async let outlook = get("json/45-day-forecast.json", OutlookFile.self)
        async let dst = get("products/kyoto-dst.json", [DstRow].self)
        async let flares = get("json/goes/primary/xray-flares-7-day.json", [FlareRow].self)

        // The week-long solar wind file is over a megabyte, so it is fetched at most every
        // 30 minutes; in between, the small one-hour file tops up what is already held.
        let windIsFresh = previous?.windPointsFetched.map { Date().timeIntervalSince($0) < 1800 } ?? false
        async let windRows = windPoints(windIsFresh
            ? "products/geospace/propagated-solar-wind-1-hour.json"
            : "products/geospace/propagated-solar-wind.json")

        var snapshot = Snapshot()

        if let rows = await kp {
            let parsed = rows.compactMap { row -> (date: Date, kp: Double, a: Double?)? in
                guard let date = parseDate(row.time_tag), let kp = row.Kp else { return nil }
                return (date, kp, row.a_running)
            }.sorted { $0.date < $1.date }
            snapshot.kpSeries = parsed.map { Sample(date: $0.date, value: $0.kp) }

            let recentA = parsed.suffix(8).compactMap(\.a)
            if !recentA.isEmpty {
                snapshot.aIndex = (recentA.reduce(0, +) / Double(recentA.count)).rounded()
            }
            let byDay = Dictionary(grouping: parsed) { Calendar.utc.startOfDay(for: $0.date) }
            snapshot.aDaily = byDay.compactMap { day, entries in
                let values = entries.compactMap(\.a)
                guard !values.isEmpty else { return nil }
                return Sample(date: day, value: (values.reduce(0, +) / Double(values.count)).rounded())
            }.sorted { $0.date < $1.date }
        }

        if let rows = await kpForecast {
            snapshot.kpForecast = rows.compactMap { row in
                guard let date = parseDate(row.time_tag), let kp = row.kp else { return nil }
                return KpForecast(date: date, kp: kp, predicted: row.observed == "predicted")
            }.sorted { $0.date < $1.date }
        }

        if let rows = await flux {
            let noon = rows.filter { $0.reporting_schedule == "Noon" }
            snapshot.sfiSeries = samples(noon) { ($0.time_tag, $0.flux) }
            snapshot.sfi90DayMean = noon
                .compactMap { row in parseDate(row.time_tag).flatMap { date in row.ninety_day_mean.map { (date, $0) } } }
                .max { $0.0 < $1.0 }?.1
        }

        if let rows = await ssn {
            snapshot.ssnSeries = samples(rows.suffix(90)) { ($0.Obsdate, $0.swpc_ssn) }
        }

        if let rows = await cycle {
            snapshot.cycle = samples(rows) { ($0.timeTag, $0.predicted_ssn) }
            let month = Calendar.utc.dateComponents([.year, .month], from: snapshot.fetched)
            let current = snapshot.cycle.last {
                Calendar.utc.dateComponents([.year, .month], from: $0.date) == month
            } ?? snapshot.cycle.first
            snapshot.smoothedSSN = current?.value
            snapshot.smoothedSSNDate = current?.date
        }

        if let rows = await xray {
            snapshot.xray = samples(rows.filter { $0.energy == "0.1-0.8nm" }) { ($0.time_tag, $0.flux) }
        }

        if let rows = await protons {
            snapshot.protons = samples(rows.filter { $0.energy == ">=10 MeV" }) { ($0.time_tag, $0.flux) }
        }

        if let row = await wind?.first {
            snapshot.windSpeed = row.proton_speed
            snapshot.windDate = parseDate(row.time_tag)
        }

        if let row = await mag?.first {
            snapshot.bt = row.bt
            snapshot.bz = row.bz_gsm
            snapshot.magDate = parseDate(row.time_tag)
        }

        if let table = await scales {
            for (key, row) in table {
                guard let offset = Int(key) else { continue }
                snapshot.scales[offset] = ScaleDay(
                    date: row.DateStamp.flatMap(parseDate),
                    r: row.R?.Scale.flatMap(Int.init),
                    s: row.S?.Scale.flatMap(Int.init),
                    g: row.G?.Scale.flatMap(Int.init),
                    rMinorProbability: row.R?.MinorProb.flatMap(Int.init),
                    rMajorProbability: row.R?.MajorProb.flatMap(Int.init),
                    sProbability: row.S?.Prob.flatMap(Int.init)
                )
            }
        }

        if let rows = await dst {
            snapshot.dstSeries = samples(rows) { ($0.time_tag, $0.dst) }
        }

        if let rows = await flares {
            snapshot.flares = rows.compactMap { row in
                guard let begin = row.begin_time.flatMap(parseDate), let peak = row.max_time.flatMap(parseDate),
                      let peakClass = row.max_class, let flux = row.max_xrlong else { return nil }
                return Flare(begin: begin, peak: peak, end: row.end_time.flatMap(parseDate), peakClass: peakClass, peakFlux: flux)
            }.sorted { $0.begin > $1.begin }
        }

        do {
            let fresh = await windRows
            var points = windIsFresh ? (previous?.windPoints ?? []) : []
            let last = points.last?.date ?? .distantPast
            points += fresh.filter { $0.date > last }
            if points.isEmpty { points = previous?.windPoints ?? [] }
            let cutoff = snapshot.fetched.addingTimeInterval(-24 * 3600)
            points.removeAll { $0.date < cutoff }
            snapshot.windPoints = points
            snapshot.windPointsFetched = windIsFresh || fresh.isEmpty ? previous?.windPointsFetched : snapshot.fetched
            snapshot.windSeries = fiveMinuteMeans(points.compactMap { point in point.speed.map { (point.date, $0) } })
            snapshot.bzSeries = fiveMinuteMeans(points.compactMap { point in point.bz.map { (point.date, $0) } })
        }

        if let file = await outlook {
            var days: [Date: OutlookDay] = [:]
            for entry in file.data {
                guard let date = parseDate(entry.time), let value = entry.value else { continue }
                var day = days[date] ?? OutlookDay(date: date)
                switch entry.metric {
                case "ap": day.ap = value
                case "f107": day.f107 = value
                default: break
                }
                days[date] = day
            }
            snapshot.outlook = days.values.sorted { $0.date < $1.date }
        }

        return snapshot
    }

    /// The propagated solar wind files are arrays of rows under a header row.
    private static func windPoints(_ path: String) async -> [WindPoint] {
        guard let url = URL(string: path, relativeTo: base),
              let (data, _) = try? await session.data(from: url),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[Any]],
              let header = rows.first as? [String],
              let speed = header.firstIndex(of: "speed"), let bz = header.firstIndex(of: "bz"),
              let time = header.firstIndex(of: "propagated_time_tag") else { return [] }
        return rows.dropFirst().compactMap { row in
            guard row.count > max(speed, bz, time), let tag = row[time] as? String, let date = parseDate(tag) else { return nil }
            return WindPoint(date: date, speed: (row[speed] as? NSNumber)?.doubleValue, bz: (row[bz] as? NSNumber)?.doubleValue)
        }.sorted { $0.date < $1.date }
    }

    private static func fiveMinuteMeans(_ values: [(Date, Double)]) -> [Sample] {
        let buckets = Dictionary(grouping: values) { ($0.0.timeIntervalSinceReferenceDate / 300).rounded(.down) }
        return buckets.map { key, entries in
            Sample(date: Date(timeIntervalSinceReferenceDate: key * 300 + 150),
                   value: entries.map(\.1).reduce(0, +) / Double(entries.count))
        }.sorted { $0.date < $1.date }
    }

    static func getText(_ path: String) async -> String? {
        guard let url = URL(string: path, relativeTo: base),
              let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func get<T: Decodable>(_ path: String, _ type: T.Type) async -> T? {
        guard let url = URL(string: path, relativeTo: base) else { return nil }
        do {
            let (data, response) = try await session.data(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return try JSONDecoder().decode(type, from: data)
        } catch {
            return nil
        }
    }

    private static func samples<Row>(
        _ rows: some Sequence<Row>,
        _ extract: (Row) -> (String, Double?)
    ) -> [Sample] {
        rows.compactMap { row in
            let (time, value) = extract(row)
            guard let date = parseDate(time), let value, value.isFinite else { return nil }
            return Sample(date: date, value: value)
        }.sorted { $0.date < $1.date }
    }

    /// SWPC mixes "2026-11", "2026-11-22", "2026-11-22T12:00:00" and "…Z"; all are UTC.
    static func parseDate(_ string: String) -> Date? {
        let parts = string.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard parts.count >= 2 else { return nil }
        var components = DateComponents()
        components.year = parts[0]
        components.month = parts[1]
        components.day = parts.count > 2 ? parts[2] : 1
        components.hour = parts.count > 3 ? parts[3] : 0
        components.minute = parts.count > 4 ? parts[4] : 0
        components.second = parts.count > 5 ? parts[5] : 0
        return Calendar.utc.date(from: components)
    }
}

// MARK: - Wire formats

private struct DstRow: Decodable {
    let time_tag: String
    let dst: Double?
}

private struct FlareRow: Decodable {
    let begin_time: String?
    let max_time: String?
    let end_time: String?
    let max_class: String?
    let max_xrlong: Double?
}

private struct KpRow: Decodable {
    let time_tag: String
    let Kp: Double?
    let a_running: Double?
}

private struct KpForecastRow: Decodable {
    let time_tag: String
    let kp: Double?
    let observed: String?
}

private struct FluxRow: Decodable {
    let time_tag: String
    let flux: Double?
    let reporting_schedule: String?
    let ninety_day_mean: Double?
}

private struct SSNRow: Decodable {
    let Obsdate: String
    let swpc_ssn: Double?
}

private struct CycleRow: Decodable {
    let timeTag: String
    let predicted_ssn: Double?

    enum CodingKeys: String, CodingKey {
        case timeTag = "time-tag"
        case predicted_ssn
    }
}

private struct GOESRow: Decodable {
    let time_tag: String
    let flux: Double?
    let energy: String?
}

private struct WindRow: Decodable {
    let time_tag: String
    let proton_speed: Double?
}

private struct MagRow: Decodable {
    let time_tag: String
    let bt: Double?
    let bz_gsm: Double?
}

private struct ScaleRow: Decodable {
    struct Entry: Decodable {
        let Scale: String?
        let MinorProb: String?
        let MajorProb: String?
        let Prob: String?
    }
    let DateStamp: String?
    let R: Entry?
    let S: Entry?
    let G: Entry?
}

private struct OutlookFile: Decodable {
    struct Entry: Decodable {
        let time: String
        let metric: String
        let value: Double?
    }
    let data: [Entry]
}
