import AppKit
import InputMethodKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var server: IMKServer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = RimeCoordinator.shared
        let info = Bundle.main.infoDictionary
        guard let connection = info?["InputMethodConnectionName"] as? String else {
            QingyuLog.debug("missing InputMethodConnectionName")
            NSApp.terminate(nil)
            return
        }
        server = IMKServer(name: connection, bundleIdentifier: Bundle.main.bundleIdentifier)
        QingyuLog.debug("IMKServer started connection=\(connection) bundle=\(Bundle.main.bundleIdentifier ?? "nil")")
    }

    func applicationWillTerminate(_ notification: Notification) {
        QingyuLog.debug("application terminating")
    }
}

let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.prohibited)
application.run()

