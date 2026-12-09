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
    /// The system relaunched the app because map downloads of the background session finished.
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        MapLibrary.shared.backgroundEventsCompletion = completionHandler
    }
}
