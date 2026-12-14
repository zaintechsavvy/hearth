import UIKit

/// Keeps the home stream open for the short while iOS lets an app finish work after it leaves the screen, so a ring or a
/// leak in that time still becomes a notification, then closes it.
@MainActor
enum BackgroundGrace {
    private static var task = UIBackgroundTaskIdentifier.invalid

    static func begin(_ store: HomeStore) {
        end()
        task = UIApplication.shared.beginBackgroundTask(withName: "Home stream") {
            store.stop()
            end()
        }
        if task == .invalid { store.stop() }
    }

    static func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
