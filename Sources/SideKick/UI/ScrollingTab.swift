import SwiftUI

struct ScrollingTab: View {
    @EnvironmentObject var store: ConfigStore

    private var scroll: Binding<ScrollSettings> { $store.config.scroll }

    var body: some View {
        Form {
            Section {
                Toggle("Improve mouse wheel scrolling", isOn: scroll.enabled)
                Text("Only affects mouse wheels. Trackpads and Magic Mouse are left untouched.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Group {
                Section("Feel") {
                    Picker("Smoothness", selection: scroll.smoothness) {
                        ForEach(ScrollSettings.Smoothness.allCases) { Text($0.title).tag($0) }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Toggle("Trackpad Simulation", isOn: scroll.trackpadSimulation)
                        Text("Move between pages in Safari by scrolling horizontally, get trackpad-style momentum, and more.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .disabled(store.config.scroll.smoothness == .off)

                    Toggle("Reverse Direction", isOn: scroll.reverseDirection)

                    Picker("Speed", selection: scroll.speed) {
                        ForEach(ScrollSettings.Speed.allCases) { Text($0.title).tag($0) }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Toggle("Precision", isOn: scroll.precision)
                        Text("Scroll precisely, even without a keyboard modifier, by moving the scroll wheel **slowly**.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    ModifierPicker(title: "Scroll Horizontally", selection: scroll.horizontalModifier)
                    ModifierPicker(title: "Zoom In or Out", selection: scroll.zoomModifier)
                    ModifierPicker(title: "Scroll Swiftly", selection: scroll.swiftModifier)
                    ModifierPicker(title: "Scroll Precisely", selection: scroll.preciseModifier)
                    if let warning = duplicateWarning {
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                } header: {
                    Text("Keyboard Modifiers")
                } footer: {
                    Text("Hold the key while turning the wheel.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(!store.config.scroll.enabled)
        }
        .formStyle(.grouped)
    }

    private var duplicateWarning: String? {
        let s = store.config.scroll
        let used = [s.horizontalModifier, s.zoomModifier, s.swiftModifier, s.preciseModifier].filter { $0 != .none }
        guard Set(used).count != used.count else { return nil }
        return "Two features use the same key. Only the first one in this list will work."
    }
}

private struct ModifierPicker: View {
    let title: String
    @Binding var selection: ScrollModifier

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(ScrollModifier.allCases) { Text($0.title).tag($0) }
        }
    }
}
