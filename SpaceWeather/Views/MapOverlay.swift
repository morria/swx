import SwiftUI

/// Geography for the polar diagrams, projected onto a unit disc: the station is at the
/// centre, north is up, and the rim is the antipode 20,000 km away.
@MainActor
enum MapOverlay {
    /// Natural Earth 1:110m coastlines (public domain), as polylines.
    private static let coastline: [[Coordinate]] = {
        guard let url = Bundle.main.url(forResource: "coastline", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let lines = try? JSONDecoder().decode([[Double]].self, from: data) else { return [] }
        return lines.map { flat in
            stride(from: 0, to: flat.count - 1, by: 2).map { Coordinate(latitude: flat[$0 + 1], longitude: flat[$0]) }
        }
    }()

    private static var cached: (origin: Coordinate, path: Path)?

    static func point(_ coordinate: Coordinate, from origin: Coordinate) -> CGPoint {
        let (bearing, km) = PathModel.bearingAndDistance(from: origin, to: coordinate)
        let radius = min(km / BandMap.maxKm, 1)
        let angle = bearing * .pi / 180
        return CGPoint(x: radius * sin(angle), y: -radius * cos(angle))
    }

    static func coastline(from origin: Coordinate) -> Path {
        if let cached, cached.origin == origin { return cached.path }
        var path = Path()
        for line in coastline {
            var previous: CGPoint?
            for coordinate in line {
                let point = point(coordinate, from: origin)
                // Near the antipode a coastline can leap across the disc; lift the pen there.
                if let previous, hypot(point.x - previous.x, point.y - previous.y) < 0.2 {
                    path.addLine(to: point)
                } else {
                    path.move(to: point)
                }
                previous = point
            }
        }
        cached = (origin, path)
        return path
    }

    private static var cachedAurora: (origin: Coordinate, time: Date, paths: [Path])?

    /// The aurora forecast as three paths: at least 10%, 30% and 50% likely.
    static func aurora(from origin: Coordinate, grid: AuroraGrid) -> [Path] {
        if let cachedAurora, cachedAurora.origin == origin, cachedAurora.time == grid.time {
            return cachedAurora.paths
        }
        let thresholds = [10, 30, 50]
        var paths = [Path](repeating: Path(), count: thresholds.count)
        let step = 2
        for longitude in stride(from: 0, to: 360, by: step) {
            for latitude in stride(from: -90, to: 90, by: step) where abs(latitude) >= 40 {
                let value = max(
                    grid.probability(longitude: longitude, latitude: latitude),
                    grid.probability(longitude: longitude + 1, latitude: latitude + 1)
                )
                guard value >= thresholds[0] else { continue }
                let corners = [(0, 0), (step, 0), (step, step), (0, step)].map { dLon, dLat in
                    point(Coordinate(latitude: Double(latitude + dLat),
                                     longitude: Double(longitude + dLon > 180 ? longitude + dLon - 360 : longitude + dLon)),
                          from: origin)
                }
                // Skip cells torn apart by the antipode.
                guard zip(corners, corners.dropFirst()).allSatisfy({ hypot($0.x - $1.x, $0.y - $1.y) < 0.2 }) else { continue }
                var cell = Path()
                cell.addLines(corners)
                cell.closeSubpath()
                let level = thresholds.lastIndex { value >= $0 } ?? 0
                paths[level].addPath(cell)
            }
        }
        cachedAurora = (origin, grid.time, paths)
        return paths
    }

    /// The day/night terminator: every point a quarter of the way round the world from the sun.
    /// It always forms a closed loop around the station.
    static func terminator(from origin: Coordinate, sun: Coordinate) -> Path {
        func project(_ bearing: Double) -> CGPoint {
            point(PathModel.destination(from: sun, bearing: bearing, km: 10007.5), from: origin)
        }
        var points: [CGPoint] = []
        // Where the terminator passes near the station's antipode it sweeps round the rim
        // of the map very quickly, so subdivide until neighbouring points are close together.
        func add(from start: Double, _ startPoint: CGPoint, to end: Double, _ endPoint: CGPoint, depth: Int) {
            if depth < 12, hypot(endPoint.x - startPoint.x, endPoint.y - startPoint.y) > 0.02 {
                let middle = (start + end) / 2, middlePoint = project(middle)
                add(from: start, startPoint, to: middle, middlePoint, depth: depth + 1)
                add(from: middle, middlePoint, to: end, endPoint, depth: depth + 1)
            } else {
                points.append(endPoint)
            }
        }
        let step = 5.0
        var previous = project(0)
        points.append(previous)
        for bearing in stride(from: step, through: 360, by: step) {
            let next = project(bearing)
            add(from: bearing - step, previous, to: bearing, next, depth: 0)
            previous = next
        }

        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}
