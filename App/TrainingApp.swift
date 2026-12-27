import SwiftUI
import UserNotifications

@main
struct TrainingApp: App {
    init() {
        Appearance.apply()
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                // The design is dark, whatever the iPhone is set to.
                .preferredColorScheme(.dark)
                .tint(Palette.gold)
        }
    }
}
