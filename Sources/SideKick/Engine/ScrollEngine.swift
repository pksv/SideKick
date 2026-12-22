import AppKit
import QuartzCore

/// Mouse-wheel enhancements: smooth scrolling, trackpad simulation, reverse direction,
/// speed/acceleration, precision, and modifier-key features (horizontal, zoom, swift, precise).
///
/// Only classic mouse wheels are touched. Trackpads and Magic Mouse already send
/// "continuous" events and are passed through unchanged.
final class ScrollEngine {
    static let shared = ScrollEngine()

    private var store: ConfigStore { .shared }

    private enum Feature { case horizontal, zoom, swift, precise }

    // MARK: Acceleration state
    private var lastTickTime: CFTimeInterval = 0
    private var lastDirection = 0
    private var tickRate: Double = 0

    // MARK: Animation state
    private enum Phase { case idle, scrolling, momentum }
    private var phase: Phase = .idle
    private var firstEventInPhase = false
    private var remainingX: Double = 0
    private var remainingY: Double = 0
    private var carryX: Double = 0
    private var carryY: Double = 0
    private var postFlags: CGEventFlags = []
    private var useTrackpadPhases = false
    private var timeConstant: Double = 0.1
    private var lastInputTime: CFTimeInterval = 0
    private var lastFrameTime: CFTimeInterval = 0
    private var timer: Timer?

    /// Time without new wheel input after which the "finger lifts" and momentum begins.
    private let liftDelay: CFTimeInterval = 0.07

    // MARK: Entry point (called from the event tap on the main thread)

    /// Returns true if the original event should be swallowed.
    func handle(_ event: CGEvent) -> Bool {
        let s = store.config.scroll
        guard store.config.enabled, s.enabled else { return false }
        // Trackpad / Magic Mouse: leave alone.
        guard event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 else { return false }

        var ty = Self.tick(event, vertical: true)
        var tx = Self.tick(event, vertical: false)
        guard ty != 0 || tx != 0 else { return false }

        if s.reverseDirection {
            ty = -ty
            tx = -tx
        }

        let flags = event.flags
        let feature = activeFeature(flags: flags, settings: s)
        var cleanFlags = flags
        if let f = feature, let m = modifier(for: f, settings: s).flag {
            cleanFlags.remove(m) // so apps don't re-interpret the held key
        }

        if feature == .zoom {
            let direction = ty != 0 ? ty : tx
            ActionPerformer.sendShortcut(keyCode: direction > 0 ? 24 : 27, flags: .maskCommand) // ⌘= / ⌘-
            return true
        }
        if feature == .horizontal, tx == 0 {
            tx = ty
            ty = 0
        }

        let perTick = distancePerTick(direction: ty != 0 ? (ty > 0 ? 1 : -1) : (tx > 0 ? 2 : -2),
                                      feature: feature, settings: s)
        let dx = tx * perTick
        let dy = ty * perTick

        if s.smoothness == .off {
            postFlags = cleanFlags
            post(x: dx.rounded(), y: dy.rounded(), scrollPhase: 0, momentumPhase: 0)
        } else {
            animate(dx: dx, dy: dy, flags: cleanFlags, settings: s)
        }
        return true
    }

    // MARK: Helpers

    /// −1, 0 or +1 for one wheel event on the given axis.
    private static func tick(_ event: CGEvent, vertical: Bool) -> Double {
        let lines = event.getIntegerValueField(vertical ? .scrollWheelEventDeltaAxis1 : .scrollWheelEventDeltaAxis2)
        if lines != 0 { return lines > 0 ? 1 : -1 }
        let fixed = event.getDoubleValueField(vertical ? .scrollWheelEventFixedPtDeltaAxis1 : .scrollWheelEventFixedPtDeltaAxis2)
        if fixed != 0 { return fixed > 0 ? 1 : -1 }
        return 0
    }

    private func modifier(for feature: Feature, settings s: ScrollSettings) -> ScrollModifier {
        switch feature {
        case .horizontal: return s.horizontalModifier
        case .zoom: return s.zoomModifier
        case .swift: return s.swiftModifier
        case .precise: return s.preciseModifier
        }
    }

    private func activeFeature(flags: CGEventFlags, settings s: ScrollSettings) -> Feature? {
        for feature in [Feature.zoom, .horizontal, .swift, .precise] {
            if let flag = modifier(for: feature, settings: s).flag, flags.contains(flag) {
                return feature
            }
        }
        return nil
    }

    private func distancePerTick(direction: Int, feature: Feature?, settings s: ScrollSettings) -> Double {
        let now = CACurrentMediaTime()
        let dt = now - lastTickTime
        if direction != lastDirection || dt > 0.3 {
            tickRate = 0
        } else {
            let instant = 1 / max(dt, 0.004)
            tickRate = tickRate == 0 ? instant : tickRate * 0.6 + instant * 0.4
        }
        lastTickTime = now
        lastDirection = direction

        if feature == .precise { return 8 }
        if s.precision, feature != .swift, tickRate < 4 { return 14 } // slow wheel → precise

        let (base, cap): (Double, Double)
        switch s.speed {
        case .low: (base, cap) = (28, 4)
        case .medium: (base, cap) = (44, 7)
        case .high: (base, cap) = (64, 10)
        }
        let accel = min(cap, 1 + max(0, tickRate - 5) * 0.12)
        var distance = base * accel
        if feature == .swift { distance *= 3.5 }
        return distance
    }

    // MARK: Smooth animation

    private func animate(dx: Double, dy: Double, flags: CGEventFlags, settings s: ScrollSettings) {
        let now = CACurrentMediaTime()

        if phase == .momentum {
            // New input interrupts the glide, like touching the trackpad again.
            post(x: 0, y: 0, scrollPhase: 0, momentumPhase: 3)
            phase = .idle
        }
        // Changing direction cancels what's left of the old movement.
        if remainingY * dy < 0 { remainingY = 0 }
        if remainingX * dx < 0 { remainingX = 0 }
        remainingX += dx
        remainingY += dy

        postFlags = flags
        useTrackpadPhases = s.trackpadSimulation
        timeConstant = s.smoothness == .high ? 0.13 : 0.07
        lastInputTime = now

        if phase == .idle {
            phase = .scrolling
            firstEventInPhase = true
        }
        if timer == nil {
            lastFrameTime = now - 1.0 / 120
            let t = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in self?.frame() }
            RunLoop.main.add(t, forMode: .common)
            timer = t
            frame()
        }
    }

    private func frame() {
        let now = CACurrentMediaTime()
        let dt = min(now - lastFrameTime, 0.05)
        lastFrameTime = now

        let k = 1 - exp(-dt / timeConstant)
        var stepX = remainingX * k
        var stepY = remainingY * k
        let finished = abs(remainingX - stepX) < 0.5 && abs(remainingY - stepY) < 0.5
        if finished {
            stepX = remainingX
            stepY = remainingY
        }
        remainingX -= stepX
        remainingY -= stepY

        carryX += stepX
        carryY += stepY
        let ix = finished ? carryX.rounded() : carryX.rounded(.towardZero)
        let iy = finished ? carryY.rounded() : carryY.rounded(.towardZero)
        carryX -= ix
        carryY -= iy

        guard useTrackpadPhases else {
            if ix != 0 || iy != 0 { post(x: ix, y: iy, scrollPhase: 0, momentumPhase: 0) }
            if finished { stopAnimation() }
            return
        }

        switch phase {
        case .scrolling:
            if now - lastInputTime > liftDelay {
                // "Finger lifted": end the scroll gesture, then glide as momentum.
                if ix != 0 || iy != 0 { post(x: ix, y: iy, scrollPhase: 2, momentumPhase: 0) }
                post(x: 0, y: 0, scrollPhase: 4, momentumPhase: 0)
                if finished {
                    stopAnimation()
                } else {
                    phase = .momentum
                    firstEventInPhase = true
                }
            } else if firstEventInPhase || ix != 0 || iy != 0 {
                post(x: ix, y: iy, scrollPhase: firstEventInPhase ? 1 : 2, momentumPhase: 0)
                firstEventInPhase = false
            }
        case .momentum:
            if ix != 0 || iy != 0 || firstEventInPhase {
                post(x: ix, y: iy, scrollPhase: 0, momentumPhase: firstEventInPhase ? 1 : 2)
                firstEventInPhase = false
            }
            if finished {
                post(x: 0, y: 0, scrollPhase: 0, momentumPhase: 3)
                stopAnimation()
            }
        case .idle:
            stopAnimation()
        }
    }

    private func stopAnimation() {
        timer?.invalidate()
        timer = nil
        phase = .idle
        remainingX = 0
        remainingY = 0
        carryX = 0
        carryY = 0
    }

    // MARK: Posting

    private func post(x: Double, y: Double, scrollPhase: Int64, momentumPhase: Int64) {
        guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                                  wheel1: Int32(clamping: Int(y)), wheel2: Int32(clamping: Int(x)), wheel3: 0)
        else { return }
        event.flags = postFlags
        event.setIntegerValueField(.eventSourceUserData, value: MouseMonitor.syntheticMarker)
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        if scrollPhase != 0 { event.setIntegerValueField(.scrollWheelEventScrollPhase, value: scrollPhase) }
        if momentumPhase != 0 { event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: momentumPhase) }
        event.post(tap: .cgSessionEventTap)
    }
}
