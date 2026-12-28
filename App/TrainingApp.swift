import CloudKit
import SwiftUI
import UIKit
import UserNotifications

@main
struct TrainingApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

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

/// Gives the window a delegate that hears when a link to a group of friends is opened.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    /// The link opened the app.
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let invite = connectionOptions.cloudKitShareMetadata { open(invite) }
    }

    /// The link was opened while the app was running.
    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        open(cloudKitShareMetadata)
    }

    private func open(_ invite: CKShare.Metadata) {
        Task { @MainActor in Friends.shared.open(invite) }
    }
}
