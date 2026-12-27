import SwiftUI

@main
struct TrainingApp: App {
    init() {
        Appearance.apply()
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
