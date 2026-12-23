import SwiftUI

struct LightsTab: View {
    @EnvironmentObject var store: ConfigStore
    @ObservedObject private var lights = LightingController.shared

    private var lighting: Binding<LightingSettings> { $store.config.lighting }
    private var pointer: Binding<PointerSettings> { $store.config.pointer }

    var body: some View {
        Form {
            Section {
                Toggle("Control the mouse light", isOn: Binding(
                    get: { store.config.lighting.enabled },
                    set: { on in
                        if on { LightingController.requestAccess() }
                        store.config.lighting.enabled = on
                    }))
                statusRow
            } header: {
                Text("Lighting")
            } footer: {
                Text("Works with HyperX Pulsefire Core and Pulsefire FPS Pro. SideKick must be running: when it quits, the mouse goes back to the lighting saved in its own memory.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Effect") {
                Picker("Effect", selection: lighting.effect) {
                    ForEach(LightingSettings.Effect.allCases) { Text($0.title).tag($0) }
                }
                if store.config.lighting.effect.usesColor {
                    ColorPicker("Color", selection: color, supportsOpacity: false)
                    LabeledContent("Presets") {
                        HStack(spacing: 8) {
                            ForEach(Self.presets, id: \.name) { preset in
                                Button { store.config.lighting.color = preset.color } label: {
                                    Circle()
                                        .fill(Color(preset.color))
                                        .frame(width: 20, height: 20)
                                        .overlay(Circle().stroke(Color.primary.opacity(
                                            store.config.lighting.color == preset.color ? 0.9 : 0.2), lineWidth: 2))
                                }
                                .buttonStyle(.plain)
                                .help(preset.name)
                                .accessibilityLabel(preset.name)
                            }
                        }
                    }
                }
                if store.config.lighting.effect != .off {
                    PercentSlider(title: "Brightness", value: lighting.brightness)
                }
                if store.config.lighting.effect.usesSpeed {
                    PercentSlider(title: "Speed", value: lighting.speed)
                }
            }
            .disabled(!store.config.lighting.enabled)

            Section {
                Toggle("Use a separate pointer speed for HyperX mice", isOn: pointer.enabled)
                Group {
                    LabeledContent("Pointer speed") {
                        HStack {
                            Slider(value: pointer.speed, in: PointerSettings.speedRange)
                            Text(String(format: "%.1f", store.config.pointer.speed))
                                .monospacedDigit()
                                .frame(width: 44, alignment: .trailing)
                        }
                    }
                    .disabled(store.config.pointer.disableAcceleration)
                    Toggle("Turn off pointer acceleration", isOn: pointer.disableAcceleration)
                }
                .disabled(!store.config.pointer.enabled)
            } header: {
                Text("Pointer")
            } footer: {
                Text("The macOS tracking speed slider ends at 3.0. This doesn't change the mouse's own DPI: use the DPI button on the mouse for that. With acceleration off, only the DPI button changes the speed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder private var statusRow: some View {
        switch lights.status {
        case .disabled:
            EmptyView()
        case .active(let name):
            Label("Connected to \(name)", systemImage: "checkmark.circle.fill").foregroundColor(.green)
        case .noMouse:
            Label("No supported HyperX mouse found", systemImage: "cable.connector.slash").foregroundColor(.secondary)
        case .failed(let message):
            Label("Couldn't reach the mouse (\(message)). Trying again…", systemImage: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
        case .needsPermission:
            VStack(alignment: .leading, spacing: 6) {
                Label("Input Monitoring access needed", systemImage: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange)
                Text("macOS treats the mouse's lighting connection like a keyboard, so it needs this permission. SideKick only sends colors and doesn't read your typing. If the light doesn't change after you allow it, quit and reopen SideKick.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Open System Settings") {
                    LightingController.requestAccess()
                    LightingController.openPrivacySettings()
                }
            }
        }
    }

    private var color: Binding<Color> {
        Binding(
            get: { Color(store.config.lighting.color) },
            set: { new in
                guard let c = NSColor(new).usingColorSpace(.sRGB) else { return }
                func byte(_ v: CGFloat) -> UInt8 { UInt8((min(max(v, 0), 1) * 255).rounded()) }
                store.config.lighting.color = RGBColor(red: byte(c.redComponent),
                                                       green: byte(c.greenComponent),
                                                       blue: byte(c.blueComponent))
            })
    }

    private static let presets: [(name: String, color: RGBColor)] = [
        ("Red", RGBColor(red: 255, green: 0, blue: 0)),
        ("Orange", RGBColor(red: 255, green: 90, blue: 0)),
        ("Yellow", RGBColor(red: 255, green: 200, blue: 0)),
        ("Green", RGBColor(red: 0, green: 255, blue: 0)),
        ("Cyan", RGBColor(red: 0, green: 255, blue: 255)),
        ("Blue", RGBColor(red: 0, green: 0, blue: 255)),
        ("Purple", RGBColor(red: 150, green: 0, blue: 255)),
        ("White", RGBColor(red: 255, green: 255, blue: 255)),
    ]
}

private extension Color {
    init(_ c: RGBColor) {
        self.init(.sRGB, red: Double(c.red) / 255, green: Double(c.green) / 255, blue: Double(c.blue) / 255)
    }
}

private struct PercentSlider: View {
    let title: String
    @Binding var value: Double

    var body: some View {
        LabeledContent(title) {
            HStack {
                Slider(value: $value, in: 0...1)
                Text("\(Int((value * 100).rounded()))%")
                    .monospacedDigit()
                    .frame(width: 44, alignment: .trailing)
            }
        }
    }
}
