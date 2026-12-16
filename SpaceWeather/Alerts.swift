import BackgroundTasks
import Foundation
import Observation
import UserNotifications

/// Which conditions the operator wants to hear about, kept in UserDefaults.
@MainActor
@Observable
final class AlertSettings {
    var geomagnetic: Bool { didSet { save() } }
    /// Lowest NOAA G level that alerts, 1–5.
    var geomagneticLevel: Int { didSet { save() } }
    var blackout: Bool { didSet { save() } }
    /// Lowest NOAA R level that alerts, 1–5.
    var blackoutLevel: Int { didSet { save() } }
    var radiation: Bool { didSet { save() } }
    /// Lowest NOAA S level that alerts, 1–5.
    var radiationLevel: Int { didSet { save() } }
    var goodConditions: Bool { didSet { save() } }
    /// Solar flux at or above which quiet conditions count as exceptional.
    var goodFlux: Int { didSet { save() } }
    /// Reminders before notable meteor showers and as each peak nears.
    var meteors: Bool { didSet { save() } }

    /// Whether iOS has been told not to show this app's notifications.
    private(set) var notificationsDenied = false

    static let fluxChoices = [120, 150, 180, 200]
    private let defaults = UserDefaults.standard

    init() {
        let defaults = UserDefaults.standard
        geomagnetic = defaults.bool(forKey: "alert.geomagnetic")
        geomagneticLevel = defaults.object(forKey: "alert.geomagnetic.level") as? Int ?? 3
        blackout = defaults.bool(forKey: "alert.blackout")
        blackoutLevel = defaults.object(forKey: "alert.blackout.level") as? Int ?? 3
        radiation = defaults.bool(forKey: "alert.radiation")
        radiationLevel = defaults.object(forKey: "alert.radiation.level") as? Int ?? 2
        goodConditions = defaults.bool(forKey: "alert.good")
        goodFlux = defaults.object(forKey: "alert.good.flux") as? Int ?? 150
        meteors = defaults.bool(forKey: "alert.meteors")
    }

    /// Whether any space-weather alert is on; these need background checks.
    var anyEnabled: Bool { geomagnetic || blackout || radiation || goodConditions }
    /// Whether any notification at all is on, including meteor reminders.
    var anyNotifications: Bool { anyEnabled || meteors }

    private func save() {
        defaults.set(geomagnetic, forKey: "alert.geomagnetic")
        defaults.set(geomagneticLevel, forKey: "alert.geomagnetic.level")
        defaults.set(blackout, forKey: "alert.blackout")
        defaults.set(blackoutLevel, forKey: "alert.blackout.level")
        defaults.set(radiation, forKey: "alert.radiation")
        defaults.set(radiationLevel, forKey: "alert.radiation.level")
        defaults.set(goodConditions, forKey: "alert.good")
        defaults.set(goodFlux, forKey: "alert.good.flux")
        defaults.set(meteors, forKey: "alert.meteors")
        if anyNotifications { Task { await requestPermission() } }
    }

    /// Ask iOS for permission the first time an alert is switched on.
    func requestPermission() async {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        let status = await center.notificationSettings().authorizationStatus
        notificationsDenied = !granted && status == .denied
        if granted && anyEnabled { SpaceWeatherAlerts.scheduleBackgroundCheck() }
    }

    /// Send a sample alert and say, in words for the settings screen, what happened.
    func sendTest() async -> String {
        await requestPermission()
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .denied:
            return "Notifications are off for SWX. Turn them on in Settings › Notifications › SWX."
        case .notDetermined:
            return "iOS has not asked about notifications yet. Switch an alert off and on again."
        default:
            break
        }
        let sent = await SpaceWeatherAlerts.post(SpaceWeatherAlert(kind: .good, level: 1, title: "Test Alert", body: "This is how SWX alerts will appear."))
        guard sent else { return "iOS refused the test alert." }
        if settings.alertSetting != .enabled && settings.notificationCenterSetting != .enabled && settings.lockScreenSetting != .enabled {
            return "Sent, but banners, Lock Screen and Notification Center are all off for SWX in Settings."
        }
        if settings.alertSetting != .enabled {
            return "Sent. Banners are off for SWX, so look in Notification Center."
        }
        return "Sent. If no banner appeared, a Focus such as Do Not Disturb may be silencing it; check Notification Center."
    }

    func refreshPermission() async {
        notificationsDenied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }
}

/// One thing worth telling the operator about.
struct SpaceWeatherAlert: Equatable {
    enum Kind: String { case geomagnetic, blackout, radiation, good }
    let kind: Kind
    /// NOAA scale level, or 1 for good conditions.
    let level: Int
    let title: String
    let body: String
}

enum SpaceWeatherAlerts {
    static let taskIdentifier = "com.w2asm.space-weather.refresh"

    // MARK: Reading the data

    /// NOAA G level for a planetary K index.
    static func gLevel(kp: Double) -> Int { kp >= 9 ? 5 : (kp >= 8 ? 4 : (kp >= 7 ? 3 : (kp >= 6 ? 2 : (kp >= 5 ? 1 : 0)))) }
    /// NOAA R level for a GOES long-channel X-ray flux in W/m².
    static func rLevel(flux: Double) -> Int { flux >= 2e-3 ? 5 : (flux >= 1e-3 ? 4 : (flux >= 1e-4 ? 3 : (flux >= 5e-5 ? 2 : (flux >= 1e-5 ? 1 : 0)))) }
    /// NOAA S level for the ≥10 MeV proton flux in pfu.
    static func sLevel(pfu: Double) -> Int { pfu >= 1e5 ? 5 : (pfu >= 1e4 ? 4 : (pfu >= 1e3 ? 3 : (pfu >= 1e2 ? 2 : (pfu >= 10 ? 1 : 0)))) }

    private static let gNames = ["", "Minor", "Moderate", "Strong", "Severe", "Extreme"]

    /// The current level of each condition, whether or not it is high enough to alert.
    struct Conditions: Equatable {
        var g = 0, r = 0, s = 0
        var kp: Double?
        var flux: Double?
        var quiet = false
    }

    static func conditions(_ snapshot: Snapshot) -> Conditions {
        var result = Conditions()
        let recent = Date().addingTimeInterval(-4 * 3600)
        // The latest measurements, so an alert follows the event rather than NOAA's daily summary.
        if let kp = snapshot.kpSeries.last, kp.date > recent {
            result.kp = kp.value
            result.g = gLevel(kp: kp.value)
        }
        if let xray = snapshot.xray.last, xray.date > recent { result.r = rLevel(flux: xray.value) }
        if let protons = snapshot.protons.last, protons.date > recent { result.s = sLevel(pfu: protons.value) }
        result.flux = snapshot.sfiSeries.last?.value
        // Quiet: K below 3 now and through the last three readings, no flare or proton event.
        let lastK = snapshot.kpSeries.suffix(3).map(\.value)
        result.quiet = !lastK.isEmpty && lastK.allSatisfy { $0 < 3 } && result.r == 0 && result.s == 0
        return result
    }

    /// The alerts the settings ask for, given the conditions.
    static func alerts(for conditions: Conditions, geomagnetic: Int?, blackout: Int?, radiation: Int?, goodFlux: Int?) -> [SpaceWeatherAlert] {
        var alerts: [SpaceWeatherAlert] = []
        if let geomagnetic, conditions.g >= geomagnetic {
            let kp = conditions.kp.map { " (Kp \($0.formatted(.number.precision(.fractionLength(0...1)))))" } ?? ""
            alerts.append(SpaceWeatherAlert(
                kind: .geomagnetic, level: conditions.g,
                title: "G\(conditions.g) \(gNames[conditions.g]) Geomagnetic Storm",
                body: "A geomagnetic storm is in progress\(kp). Expect weak or absent signals on polar and high-latitude paths, lower MUFs, and possible aurora on VHF."))
        }
        if let blackout, conditions.r >= blackout {
            alerts.append(SpaceWeatherAlert(
                kind: .blackout, level: conditions.r,
                title: "R\(conditions.r) Radio Blackout",
                body: "A solar flare is absorbing HF on the sunlit side of Earth. The lower bands fade first; higher bands recover soonest, usually within an hour."))
        }
        if let radiation, conditions.s >= radiation {
            alerts.append(SpaceWeatherAlert(
                kind: .radiation, level: conditions.s,
                title: "S\(conditions.s) Solar Radiation Storm",
                body: "Energetic protons are causing polar cap absorption. Paths over the poles may be closed for a day or more."))
        }
        if let goodFlux, let flux = conditions.flux, flux >= Double(goodFlux), conditions.quiet {
            alerts.append(SpaceWeatherAlert(
                kind: .good, level: 1,
                title: "Excellent HF Conditions",
                body: "Solar flux is \(Int(flux.rounded())) and the geomagnetic field is quiet. Expect the high bands, 15 m through 10 m, to be open wide in daylight."))
        }
        return alerts
    }

    // MARK: Notifying

    /// Evaluate a fresh snapshot and notify about anything new. Each kind
    /// alerts once when it starts and again only if it gets worse; good
    /// conditions alert at most once a day.
    @MainActor
    static func evaluate(_ snapshot: Snapshot, settings: AlertSettings) async {
        guard settings.anyEnabled else { return }
        let defaults = UserDefaults.standard
        let now = conditions(snapshot)
        let wanted = alerts(for: now,
                            geomagnetic: settings.geomagnetic ? settings.geomagneticLevel : nil,
                            blackout: settings.blackout ? settings.blackoutLevel : nil,
                            radiation: settings.radiation ? settings.radiationLevel : nil,
                            goodFlux: settings.goodConditions ? settings.goodFlux : nil)
        for kind in [SpaceWeatherAlert.Kind.geomagnetic, .blackout, .radiation, .good] {
            let levelKey = "alert.last.\(kind.rawValue).level", dateKey = "alert.last.\(kind.rawValue).date"
            guard let alert = wanted.first(where: { $0.kind == kind }) else {
                // The condition has ended; the next one alerts afresh.
                if kind != .good { defaults.set(0, forKey: levelKey) }
                continue
            }
            let lastLevel = defaults.integer(forKey: levelKey)
            let lastDate = defaults.object(forKey: dateKey) as? Date ?? .distantPast
            let due = kind == .good ? Date().timeIntervalSince(lastDate) > 20 * 3600 : alert.level > lastLevel
            guard due else { continue }
            if await post(alert) {
                defaults.set(alert.level, forKey: levelKey)
                defaults.set(Date(), forKey: dateKey)
            }
        }
    }

    @discardableResult
    static func post(_ alert: SpaceWeatherAlert) async -> Bool {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral else { return false }
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.body
        content.sound = .default
        content.threadIdentifier = alert.kind.rawValue
        if alert.kind != .good && alert.level >= 4 { content.interruptionLevel = .timeSensitive }
        let request = UNNotificationRequest(identifier: "\(alert.kind.rawValue)-\(Int(Date().timeIntervalSince1970))", content: content, trigger: nil)
        return (try? await center.add(request)) != nil
    }

    // MARK: Background checks

    /// Ask iOS to wake the app later to check conditions. iOS chooses when.
    static func scheduleBackgroundCheck() {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date().addingTimeInterval(30 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// The work of one background wake: fetch, evaluate, and book the next one.
    @MainActor
    static func backgroundCheck() async {
        let settings = AlertSettings()
        guard settings.anyEnabled else { return }
        scheduleBackgroundCheck()
        let snapshot = await SWPC.fetch(previous: nil)
        guard !snapshot.isEmpty else { return }
        await evaluate(snapshot, settings: settings)
    }
}

/// Meteor shower reminders are local notifications booked ahead of time, since every
/// peak is computed on the device.
enum MeteorAlerts {
    private static let prefix = "meteor-"

    /// Replace any booked reminders with ones for the coming weeks. Call whenever the app
    /// becomes active, the setting changes or the location changes.
    static func reschedule(enabled: Bool, origin: Coordinate?, grid: String?) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard enabled else { return }
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral else { return }

        // iOS keeps at most 64 pending notifications per app; a few weeks needs far fewer.
        for reminder in MeteorCalendar.reminders(from: Date(), origin: origin, grid: grid).prefix(24) {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default
            content.threadIdentifier = "meteors"
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: reminder.identifier, content: content, trigger: trigger))
        }
    }
}

/// Lets alerts appear while the app is open.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
