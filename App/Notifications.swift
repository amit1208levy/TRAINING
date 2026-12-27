import Foundation
import TrainingCore
import UserNotifications

/// The notifications on the iPhone. When to send them is decided in Core
/// (`Alerts.swift`); this only asks iOS to show them. Nothing leaves the phone.
@MainActor
enum Notifier {
    /// Every notification of the app starts with this, so only its own are replaced.
    private static let prefix = "training."

    /// Where each switch in the settings is saved. All are on until turned off.
    nonisolated static func key(_ kind: AlertKind) -> String { "alert.\(kind.rawValue)" }

    static var settings: AlertSettings {
        var settings = AlertSettings()
        for kind in AlertKind.allCases {
            settings[kind] = UserDefaults.standard.object(forKey: key(kind)) as? Bool ?? true
        }
        return settings
    }

    /// iOS asks the question itself, only the first time.
    static func askPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    /// Whether notifications were turned off for the app in the iPhone's settings.
    static func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// Replaces the evening notifications with the ones that fit the workouts counted now.
    static func schedule(for ledger: Ledger, now: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: old)
        for alert in ledger.scheduledAlerts(now: now, settings: settings) {
            let (title, body) = texts(for: alert)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, alert.date.timeIntervalSince(now)), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: prefix + alert.id, content: content(title, body), trigger: trigger))
        }
    }

    /// Right away, after a payment that took more than was left.
    static func overspent(balance: Agorot) {
        guard settings[.overspend] else { return }
        let body = balance < 0 ? "היתרה עכשיו \(shekels(balance))." : "לא נשאר כסף להוציא השבוע."
        let request = UNNotificationRequest(
            identifier: prefix + "overspend-\(UUID().uuidString)", content: content("הוצאת יותר מהתקציב", body), trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    private static func texts(for alert: ScheduledAlert) -> (String, String) {
        switch alert.kind {
        case .goalsOutOfReach:
            ("היעד השבוע כבר לא יושלם", "\(missing(alert)), ונשארו בשבוע פחות ימים. אימון נוסף עדיין מזכה בכסף.")
        case .reminder:
            ("תזכורת לאימונים", "\(missing(alert)) כדי להשלים את היעד השבוע.")
        case .overspend:
            ("הוצאת יותר מהתקציב", "")
        }
    }

    /// "חסר עוד אימון אחד", "חסרים עוד 3 אימונים"
    private static func missing(_ alert: ScheduledAlert) -> String {
        (alert.missing == 1 ? "חסר " : "חסרים ") + workoutsLeft(alert.missing)
    }

    private static func content(_ title: String, _ body: String) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        return content
    }
}

/// Shows the notifications also while the app is open, for example the one
/// for a payment typed in on the expenses screen.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
