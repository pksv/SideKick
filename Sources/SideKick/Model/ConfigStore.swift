import AppKit
import Combine

/// Owns the configuration and keeps it saved in
/// ~/Library/Application Support/SideKick/config.json
/// Every change is written to disk immediately, so nothing is lost on restart.
final class ConfigStore: ObservableObject {
    static let shared = ConfigStore()

    @Published var config: Config {
        didSet { save() }
    }
    @Published private(set) var lastSaveError: String?

    let folderURL: URL
    let fileURL: URL
    private(set) var isFirstLaunch = false

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folderURL = base.appendingPathComponent("SideKick", isDirectory: true)
        fileURL = folderURL.appendingPathComponent("config.json")
        try? FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)

        if let data = try? Data(contentsOf: fileURL),
           let loaded = try? JSONDecoder().decode(Config.self, from: data) {
            config = loaded
        } else {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                // Keep an unreadable file instead of silently overwriting it.
                let stamp = Int(Date().timeIntervalSince1970)
                let backup = folderURL.appendingPathComponent("config-unreadable-\(stamp).json")
                try? FileManager.default.moveItem(at: fileURL, to: backup)
            } else {
                isFirstLaunch = true
            }
            config = .defaults
            save()
        }
    }

    // MARK: Saving

    private static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    func save() {
        do {
            try Self.encoder().encode(config).write(to: fileURL, options: .atomic)
            if lastSaveError != nil { lastSaveError = nil }
        } catch {
            lastSaveError = error.localizedDescription
            NSLog("SideKick: failed to save config: \(error)")
        }
    }

    func export(to url: URL) throws {
        try Self.encoder().encode(config).write(to: url, options: .atomic)
    }

    func importConfig(from url: URL) throws {
        var imported = try JSONDecoder().decode(Config.self, from: Data(contentsOf: url))
        imported.didSetUpLoginItem = config.didSetUpLoginItem
        config = imported
    }

    // MARK: Profiles
    // A profile ID of nil means "All Apps" (the default mappings).

    func profile(_ id: UUID?) -> AppProfile? {
        guard let id else { return nil }
        return config.profiles.first { $0.id == id }
    }

    /// The profile that applies while the app with this bundle ID is frontmost.
    func activeProfile(for bundleID: String?) -> AppProfile? {
        guard let bundleID else { return nil }
        return config.profiles.first { $0.bundleID == bundleID }
    }

    @discardableResult
    func addProfile(bundleID: String, name: String) -> UUID {
        if let existing = activeProfile(for: bundleID) { return existing.id }
        let profile = AppProfile(bundleID: bundleID, name: name)
        config.profiles.append(profile)
        return profile.id
    }

    func removeProfile(_ id: UUID) {
        config.profiles.removeAll { $0.id == id }
    }

    // MARK: Queries

    private func allMappings(in profileID: UUID?) -> [Mapping] {
        profileID == nil ? config.mappings : (profile(profileID)?.mappings ?? [])
    }

    func buttons(in profileID: UUID?) -> [Int] {
        Array(Set(allMappings(in: profileID).map(\.button))).sorted()
    }

    func mappings(for button: Int, in profileID: UUID?) -> [Mapping] {
        allMappings(in: profileID)
            .filter { $0.button == button }
            .sorted { $0.trigger.sortOrder < $1.trigger.sortOrder }
    }

    /// All Apps buttons that this app profile doesn't override.
    func inheritedButtons(for profileID: UUID) -> [Int] {
        let own = Set(buttons(in: profileID))
        return buttons(in: nil).filter { !own.contains($0) }
    }

    /// What each trigger of a button does right now, for the given frontmost app.
    /// If the app's profile lists this button, its settings win; otherwise All Apps is used.
    func resolvedActions(button: Int, bundleID: String?) -> [Trigger: Action] {
        var source = config.mappings
        if let profile = activeProfile(for: bundleID), profile.mappings.contains(where: { $0.button == button }) {
            source = profile.mappings
        }
        var result: [Trigger: Action] = [:]
        for m in source where m.button == button && result[m.trigger] == nil {
            result[m.trigger] = m.action
        }
        return result
    }

    // MARK: Editing

    private func editMappings(in profileID: UUID?, _ body: (inout [Mapping]) -> Void) {
        var c = config
        if let profileID {
            guard let i = c.profiles.firstIndex(where: { $0.id == profileID }) else { return }
            body(&c.profiles[i].mappings)
        } else {
            body(&c.mappings)
        }
        config = c
    }

    /// Adds a button to a profile. In an app profile it starts as a copy of the
    /// All Apps settings for that button. Returns false if it was already listed.
    @discardableResult
    func addButton(_ button: Int, to profileID: UUID?) -> Bool {
        guard button >= 2, mappings(for: button, in: profileID).isEmpty else { return false }
        var new = [Mapping]()
        if profileID != nil {
            new = mappings(for: button, in: nil).map { Mapping(button: $0.button, trigger: $0.trigger, action: $0.action) }
        }
        if new.isEmpty {
            new = [Mapping(button: button, trigger: .click, action: .passthrough)]
        }
        editMappings(in: profileID) { $0.append(contentsOf: new) }
        return true
    }

    func addTrigger(_ trigger: Trigger, to button: Int, in profileID: UUID?) {
        guard !mappings(for: button, in: profileID).contains(where: { $0.trigger == trigger }) else { return }
        editMappings(in: profileID) { $0.append(Mapping(button: button, trigger: trigger, action: .doNothing)) }
    }

    func removeButton(_ button: Int, from profileID: UUID?) {
        editMappings(in: profileID) { $0.removeAll { $0.button == button } }
    }

    /// Mapping IDs are unique across all profiles, so these search everywhere.
    func setAction(_ action: Action, for id: UUID) {
        var c = config
        if let i = c.mappings.firstIndex(where: { $0.id == id }) {
            c.mappings[i].action = action
        } else {
            for p in c.profiles.indices {
                if let i = c.profiles[p].mappings.firstIndex(where: { $0.id == id }) {
                    c.profiles[p].mappings[i].action = action
                }
            }
        }
        config = c
    }

    func removeMapping(_ id: UUID) {
        var c = config
        c.mappings.removeAll { $0.id == id }
        for p in c.profiles.indices {
            c.profiles[p].mappings.removeAll { $0.id == id }
        }
        config = c
    }

    func restoreDefaults() {
        config.mappings = Config.defaults.mappings
    }
}
