import Foundation

// MARK: - Lighting

struct RGBColor: Codable, Hashable {
    var red: UInt8
    var green: UInt8
    var blue: UInt8

    static let black = RGBColor(red: 0, green: 0, blue: 0)

    func scaled(by factor: Double) -> RGBColor {
        let f = min(max(factor, 0), 1)
        func s(_ v: UInt8) -> UInt8 { UInt8((Double(v) * f).rounded()) }
        return RGBColor(red: s(red), green: s(green), blue: s(blue))
    }

    /// Fully saturated color for a hue from 0 to 1.
    static func hue(_ hue: Double) -> RGBColor {
        let h = (hue - hue.rounded(.down)) * 6
        func channel(_ offset: Double) -> UInt8 {
            let k = (offset + h).truncatingRemainder(dividingBy: 6)
            return UInt8(((1 - max(0, min(k, 4 - k, 1))) * 255).rounded())
        }
        return RGBColor(red: channel(5), green: channel(3), blue: channel(1))
    }
}

struct LightingSettings: Equatable {
    enum Effect: String, Codable, CaseIterable, Identifiable {
        case solid, breathing, colorCycle, clickFade, off

        var id: String { rawValue }

        var title: String {
            switch self {
            case .solid: return "Solid"
            case .breathing: return "Breathing"
            case .colorCycle: return "Color Cycle"
            case .clickFade: return "Fade on Click"
            case .off: return "Lights Off"
            }
        }

        var usesColor: Bool { self == .solid || self == .breathing || self == .clickFade }
        var usesSpeed: Bool { self == .breathing || self == .colorCycle || self == .clickFade }
    }

    /// When off, SideKick never talks to the mouse and it shows its own saved lighting.
    var enabled = false
    var effect: Effect = .solid
    var color = RGBColor(red: 255, green: 0, blue: 0)
    /// 0…1
    var brightness: Double = 1
    /// 0 (slow) … 1 (fast)
    var speed: Double = 0.5

    /// The color to show `time` seconds into the effect.
    /// `sinceClick` is the time since the last mouse click, or nil if there was none.
    func color(at time: TimeInterval, sinceClick: TimeInterval?) -> RGBColor {
        switch effect {
        case .off:
            return .black
        case .solid:
            return color.scaled(by: brightness)
        case .breathing:
            let period = 8 - 7 * speed // 8 s … 1 s
            return color.scaled(by: brightness * (1 - cos(2 * .pi * time / period)) / 2)
        case .colorCycle:
            let period = 20 - 18 * speed // 20 s … 2 s
            return RGBColor.hue(time / period).scaled(by: brightness)
        case .clickFade:
            guard let sinceClick else { return .black }
            let duration = 2 - 1.7 * speed // 2 s … 0.3 s
            return color.scaled(by: brightness * (1 - max(0, sinceClick) / duration))
        }
    }
}

extension LightingSettings: Codable {
    private enum CodingKeys: String, CodingKey { case enabled, effect, color, brightness, speed }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = LightingSettings()
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? d.enabled
        effect = (try? c.decodeIfPresent(Effect.self, forKey: .effect)) ?? d.effect
        color = (try? c.decodeIfPresent(RGBColor.self, forKey: .color)) ?? d.color
        brightness = min(max((try? c.decodeIfPresent(Double.self, forKey: .brightness)) ?? d.brightness, 0), 1)
        speed = min(max((try? c.decodeIfPresent(Double.self, forKey: .speed)) ?? d.speed, 0), 1)
    }
}

// MARK: - Pointer speed

struct PointerSettings: Equatable {
    static let speedRange = 0.0...6.0

    /// When off, the mouse follows System Settings › Mouse.
    var enabled = false
    /// Same scale as the macOS tracking speed, whose slider ends at 3.
    var speed: Double = 1
    var disableAcceleration = false

    /// Value for the HIDMouseAcceleration property (16.16 fixed point; negative = no acceleration).
    var hidValue: Int { disableAcceleration ? -65536 : Int(speed * 65536) }
}

extension PointerSettings: Codable {
    private enum CodingKeys: String, CodingKey { case enabled, speed, disableAcceleration }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PointerSettings()
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? d.enabled
        let s = (try? c.decodeIfPresent(Double.self, forKey: .speed)) ?? d.speed
        speed = min(max(s, Self.speedRange.lowerBound), Self.speedRange.upperBound)
        disableAcceleration = (try? c.decodeIfPresent(Bool.self, forKey: .disableAcceleration)) ?? d.disableAcceleration
    }
}

// MARK: - Macros

struct MacroStep: Codable, Hashable, Identifiable {
    var id = UUID()
    var shortcut: KeyShortcut
    /// Milliseconds to wait after this step.
    var delay: Int = 50
}

struct Macro: Codable, Hashable {
    static let delayRange = 0...10_000
    static let repeatRange = 1...100

    var steps: [MacroStep] = []
    var repeatCount = 1

    var title: String {
        let keys = steps.map(\.shortcut.displayString).joined(separator: " ")
        return "Macro: \(keys)" + (repeatCount > 1 ? " ×\(repeatCount)" : "")
    }
}

extension Macro {
    private enum CodingKeys: String, CodingKey { case steps, repeatCount }

    /// Limits values from edited or imported settings files, like the other settings above.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        steps = try c.decode([MacroStep].self, forKey: .steps).map {
            var step = $0
            step.delay = min(max(step.delay, Self.delayRange.lowerBound), Self.delayRange.upperBound)
            return step
        }
        let count = try c.decodeIfPresent(Int.self, forKey: .repeatCount) ?? 1
        repeatCount = min(max(count, Self.repeatRange.lowerBound), Self.repeatRange.upperBound)
    }
}
