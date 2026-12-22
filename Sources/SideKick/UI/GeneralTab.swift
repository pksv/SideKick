import SwiftUI

struct GeneralTab: View {
    @EnvironmentObject var store: ConfigStore
    @EnvironmentObject var state: AppState

    var body: some View {
        Form {
            Section("Status") {
                Toggle("Enable SideKick", isOn: $store.config.enabled)
                    .disabled(!state.isTrusted)

                if state.isTrusted {
                    Label("Accessibility access granted", systemImage: "checkmark.circle.fill")
                        .foregroundColor(.green)
                } else {
                    HStack {
                        Label("Accessibility access needed", systemImage: "exclamationmark.triangle.fill")
                            .foregroundColor(.orange)
                        Spacer()
                        Button("Open System Settings") { Accessibility.openSettings() }
                    }
                }
            }

            Section("Startup") {
                Toggle("Start SideKick automatically when I log in",
                       isOn: Binding(get: { state.loginEnabled }, set: { state.setLogin($0) }))
                if state.loginNeedsApproval {
                    HStack {
                        Text("macOS wants you to allow SideKick in Login Items.")
                            .foregroundColor(.orange)
                        Spacer()
                        Button("Open Login Items") { LoginItem.openSettings() }
                    }
                }
                if let error = state.loginError {
                    Text(error).font(.caption).foregroundColor(.red)
                }
            }

            Section("Timing") {
                LabeledContent("Hold fires after") {
                    HStack {
                        Slider(value: $store.config.holdDelay, in: 0.2...1.0, step: 0.05)
                        Text(String(format: "%.2f s", store.config.holdDelay))
                            .monospacedDigit()
                            .frame(width: 52, alignment: .trailing)
                    }
                }
                LabeledContent("Double click speed") {
                    HStack {
                        Slider(value: $store.config.doubleClickInterval, in: 0.15...0.6, step: 0.05)
                        Text(String(format: "%.2f s", store.config.doubleClickInterval))
                            .monospacedDigit()
                            .frame(width: 52, alignment: .trailing)
                    }
                }
                Text("Single clicks on a button that also has a Double Click action wait this long before firing.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Button Tester") {
                LabeledContent("Last button pressed") {
                    if let b = state.lastButton {
                        Text("\(ButtonNames.name(b))   (#\(b))").monospacedDigit()
                    } else {
                        Text("Press a side or middle button…").foregroundStyle(.secondary)
                    }
                }
            }

            Section("Settings File") {
                Text(store.fileURL.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                if let err = store.lastSaveError {
                    Text("Couldn't save: \(err)").font(.caption).foregroundColor(.red)
                }
                HStack {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([store.fileURL])
                    }
                    Button("Export…") { Panels.exportConfig(store) }
                    Button("Import…") { Panels.importConfig(store) }
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct AboutTab: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("SideKick").font(.largeTitle.bold())
            Text("Version \(version)").foregroundStyle(.secondary)
            Text("Program your mouse's side and middle buttons and get smooth scrolling.\nYour setup is saved automatically and SideKick starts when you log in.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            Divider().frame(width: 380).padding(.vertical, 6)

            Text("About the Developer").font(.headline)
            Text("Hi! I'm a data engineer, and I build open source apps and tools.\nIf SideKick makes your mouse better, I'd love to hear from you.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                if let url = Developer.xURL {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Label("@\(Developer.xHandle) on X", systemImage: "at")
                    }
                }
                if let url = Developer.buyMeACoffeeURL {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Label("Buy Me a Coffee", systemImage: "cup.and.saucer.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }
            }
            .padding(.top, 4)

            VStack(spacing: 4) {
                Button {
                    if let url = Developer.feedbackURL(appVersion: version) { NSWorkspace.shared.open(url) }
                } label: {
                    Label("Report a Bug or Suggest a Feature", systemImage: "envelope")
                }
                Text(Developer.feedbackEmail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .padding(.top, 4)

            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}
