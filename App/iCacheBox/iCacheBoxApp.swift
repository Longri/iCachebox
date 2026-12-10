import SwiftUI
import UIKit

@main
struct iCacheBoxApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate

    init() {
        // Attached to a console on a real device (`devicectl … --console`), stdout is a pipe, and the
        // C library then buffers in blocks of a few kilobytes: short diagnostic lines sit there for
        // minutes and are lost outright if the app is killed. Line buffering sends each one at once.
        setvbuf(stdout, nil, _IOLBF, 0)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// CKSyncEngine is woken by silent pushes from the server: that is how one device learns that
    /// another has written something. The engine subscribes by itself, but the app has to register
    /// with the system, and without this call no push ever arrives - a device then only fetches when
    /// it does something itself, which looked exactly like a sync that works until two devices were
    /// watched side by side.
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        application.registerForRemoteNotifications()
        return true
    }

    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        // The token itself is Apple's business, not ours - only that there is one is worth saying.
        CloudSync.log("für stille Mitteilungen angemeldet (\(token.count) Byte Token)")
    }

    func application(_ application: UIApplication,
                     didFailToRegisterForRemoteNotificationsWithError error: Error) {
        CloudSync.log("Anmeldung für stille Mitteilungen fehlgeschlagen: \(error.localizedDescription)")
    }

    /// The system relaunched the app because map downloads of the background session finished.
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        MapLibrary.shared.backgroundEventsCompletion = completionHandler
    }
}
