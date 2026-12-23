import Foundation

/// Plays macros in the background, one at a time.
/// Triggering a macro while one is playing stops it instead.
final class MacroPlayer {
    static let shared = MacroPlayer()

    private var task: Task<Void, Never>?

    /// Call on the main thread.
    func toggle(_ macro: Macro) {
        if let task {
            task.cancel()
            self.task = nil
            return
        }
        task = Task { @MainActor [weak self] in
            for _ in 0..<macro.repeatCount {
                for step in macro.steps {
                    if Task.isCancelled { return }
                    ActionPerformer.sendShortcut(keyCode: step.shortcut.keyCode, flags: step.shortcut.flags)
                    // At least 5 ms, so apps receive the keys in order.
                    try? await Task.sleep(nanoseconds: UInt64(max(step.delay, 5)) * 1_000_000)
                }
            }
            if !Task.isCancelled { self?.task = nil }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
