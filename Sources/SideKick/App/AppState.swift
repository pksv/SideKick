import AppKit
import ServiceManagement

/// Live status shown in the UI: permission, engine, login item, button tester.
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published private(set) var isTrusted = Accessibility.isTrusted
    @Published private(set) var isRunning = false
    @Published private(set) var loginEnabled = false
    @Published private(set) var loginNeedsApproval = false
    @Published var loginError: String?
    @Published var lastButton: Int?

    private var timer: Timer?

    func startup() {
        MouseMonitor.shared.onButtonPressed = { [weak self] button in
            self?.lastButton = button
        }

        let store = ConfigStore.shared
        if !store.config.didSetUpLoginItem {
            // First launch: turn on "start at login" by default.
            setLogin(true)
            store.config.didSetUpLoginItem = true
        }

        if !Accessibility.isTrusted {
            Accessibility.requestAccess()
        }

        refresh()
        // Keep checking, so the app starts working the moment permission is granted.
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func refresh() {
        let trusted = Accessibility.isTrusted
        if trusted {
            MouseMonitor.shared.start()
        } else if MouseMonitor.shared.isRunning {
            MouseMonitor.shared.stop()
        }
        update(\.isTrusted, trusted)
        update(\.isRunning, MouseMonitor.shared.isRunning)
        refreshLogin()
    }

    func setLogin(_ enabled: Bool) {
        do {
            try LoginItem.set(enabled)
            loginError = nil
        } catch {
            loginError = "Couldn't change the login setting: \(error.localizedDescription)"
        }
        refreshLogin()
    }

    private func refreshLogin() {
        let status = LoginItem.status
        update(\.loginEnabled, status == .enabled || status == .requiresApproval)
        update(\.loginNeedsApproval, status == .requiresApproval)
    }

    /// Only publish when the value actually changes (avoids needless UI refreshes).
    private func update<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<AppState, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }
}
