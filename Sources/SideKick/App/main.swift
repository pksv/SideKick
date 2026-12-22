import AppKit

extension Notification.Name {
    static let sideKickShowSettings = Notification.Name("app.sidekick.mouse.showSettings")
}

// Only one copy of SideKick should run. Opening it again just shows the settings window.
let myPID = ProcessInfo.processInfo.processIdentifier
if let bundleID = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
       .contains(where: { $0.processIdentifier != myPID }) {
    DistributedNotificationCenter.default().postNotificationName(
        .sideKickShowSettings, object: nil, userInfo: nil, deliverImmediately: true)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu bar only, no Dock icon
app.run()
