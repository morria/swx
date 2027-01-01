import SwiftUI
import UserNotifications

@main
struct SpaceWeatherApp: App {
    @State private var store = Store()
    @State private var station = Station()
    @State private var paths = PathStore()
    @State private var alerts = AlertSettings()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            TabView {
                Tab("Bands", systemImage: "dot.radiowaves.left.and.right") {
                    BandsView()
                }
                Tab("SWX", systemImage: "gauge.with.needle.fill") {
                    NowView()
                }
                Tab("Sun", systemImage: "sun.max.fill") {
                    SunView()
                }
                Tab("Forecast", systemImage: "calendar") {
                    ForecastView()
                }
                Tab("Meteors", systemImage: "sparkles") {
                    MeteorsView()
                }
            }
            .adaptsToWindow()
            .environment(store)
            .environment(station)
            .environment(paths)
            .environment(alerts)
            .task {
                UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
                await store.refreshIfStale()
            }
            .onChange(of: store.snapshot?.fetched) { _, _ in
                guard let snapshot = store.snapshot else { return }
                Task { await SpaceWeatherAlerts.evaluate(snapshot, settings: alerts) }
            }
            .task(id: PathKey(coordinate: station.coordinate, transmitter: station.transmitter, fetched: store.snapshot?.fetched)) {
                // Recompute station predictions when the location or the solar data changes.
                guard let origin = station.coordinate else { return }
                await paths.update(origin: origin, transmitter: station.transmitter, sunspotNumber: store.snapshot?.smoothedSSN ?? 80)
            }
            .task(id: MeteorKey(enabled: alerts.meteors, coordinate: station.coordinate, active: scenePhase == .active)) {
                // Book meteor reminders for the coming weeks from the 4-character grid square.
                guard scenePhase == .active else { return }
                let grid = station.coordinate.map { String(Maidenhead.locator($0).prefix(4)) }
                await MeteorAlerts.reschedule(enabled: alerts.meteors, origin: grid.flatMap(Maidenhead.coordinate), grid: grid)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task { await store.refreshIfStale() }
                } else if phase == .background, alerts.anyEnabled {
                    SpaceWeatherAlerts.scheduleBackgroundCheck()
                }
            }
        }
        .backgroundTask(.appRefresh(SpaceWeatherAlerts.taskIdentifier)) {
            await SpaceWeatherAlerts.backgroundCheck()
        }
    }
}

private struct PathKey: Equatable {
    let coordinate: Coordinate?
    let transmitter: Transmitter
    let fetched: Date?
}

private struct MeteorKey: Equatable {
    let enabled: Bool
    let coordinate: Coordinate?
    let active: Bool
}
