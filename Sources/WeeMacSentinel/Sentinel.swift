import AppKit
import SentinelCore

/// The guard. While armed, an event tap sees every key, click, scroll and
/// mouse movement before any app does. Typing the secret disarms it; anything
/// else locks the screen. The input that trips it is swallowed.
@MainActor
final class Sentinel {
    enum State { case disarmed, armed }

    enum ArmError: Error {
        case noSecret
        case noPermission
    }

    private(set) var state: State = .disarmed
    var onStateChange: (() -> Void)?

    private let settings: Settings
    private let store: SecretStore
    private var tap: CFMachPort?
    private var matcher: SecretMatcher?
    private var armedAt = Date.distantPast
    private var mouseTravel: Double = 0

    /// Right after arming, input is swallowed without tripping. This absorbs
    /// the tail end of whatever armed it (hotkey repeat, menu click, a
    /// trackpad's leftover scroll momentum).
    private static let gracePeriod: TimeInterval = 0.6

    init(settings: Settings, store: SecretStore) {
        self.settings = settings
        self.store = store
    }

    func arm() throws {
        guard state == .disarmed else { return }
        guard let verifier = try? store.load() else { throw ArmError.noSecret }
        guard let tap = ensureTap() else { throw ArmError.noPermission }
        matcher = SecretMatcher(verifier: verifier)
        mouseTravel = 0
        armedAt = Date()
        CGEvent.tapEnable(tap: tap, enable: true)
        state = .armed
        onStateChange?()
    }

    func disarm() {
        guard state == .armed else { return }
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        matcher = nil
        state = .disarmed
        onStateChange?()
    }

    private func trip() {
        disarm()
        ScreenLock.lockNow()
    }

    // MARK: Event tap

    private func ensureTap() -> CFMachPort? {
        if let tap { return tap }
        let types: [CGEventType] = [
            .keyDown, .keyUp, .flagsChanged,
            .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
            .otherMouseDown, .otherMouseUp,
            .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
            .scrollWheel,
        ]
        var mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        mask |= 1 << 14 // NX_SYSDEFINED: media, volume and brightness keys
        mask |= 1 << 29 // NSEventTypeGesture: trackpad pinch, rotate, swipe

        guard let created = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: sentinelTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return nil }

        CGEvent.tapEnable(tap: created, enable: false)
        let source = CFMachPortCreateRunLoopSource(nil, created, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        tap = created
        return created
    }

    fileprivate func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)

        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if state == .armed, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        }
        guard state == .armed else { return pass }

        let inGrace = Date().timeIntervalSince(armedAt) < Self.gracePeriod

        switch type {
        case .keyUp, .flagsChanged:
            // Harmless on their own. Passing them through keeps apps from
            // thinking a modifier is stuck down after arming with the hotkey.
            return pass

        case .mouseMoved:
            if inGrace { return pass }
            let dx = event.getDoubleValueField(.mouseEventDeltaX)
            let dy = event.getDoubleValueField(.mouseEventDeltaY)
            mouseTravel += (dx * dx + dy * dy).squareRoot()
            if mouseTravel > Double(settings.mouseTolerance) {
                trip()
                return nil
            }
            return pass

        case .keyDown:
            if inGrace { return nil }
            handleKey(event)
            return nil

        default:
            // Clicks, drags, scrolls, gestures, media keys.
            if !inGrace { trip() }
            return nil
        }
    }

    private func handleKey(_ event: CGEvent) {
        let flags = event.flags
        if flags.contains(.maskCommand) || flags.contains(.maskControl) {
            trip()
            return
        }

        var length = 0
        var chars = [UniChar](repeating: 0, count: 16)
        event.keyboardGetUnicodeString(maxStringLength: 16, actualStringLength: &length, unicodeString: &chars)
        let typed = String(utf16CodeUnits: chars, count: length)

        // Return, Tab, Delete, Escape, arrows and F-keys are never part of
        // the secret: treat them as a wrong guess.
        let isPrintable = !typed.isEmpty && !typed.unicodeScalars.contains { scalar in
            CharacterSet.controlCharacters.contains(scalar) || (0xF700...0xF8FF).contains(scalar.value)
        }
        guard isPrintable, var matcher else {
            trip()
            return
        }

        let outcome = matcher.feed(typed)
        self.matcher = matcher
        switch outcome {
        case .pending: break
        case .matched: disarm()
        case .failed: trip()
        }
    }
}

/// C callback for the event tap. The tap's run loop source is on the main run
/// loop, so this always runs on the main thread.
private func sentinelTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let refcon else { return Unmanaged.passUnretained(event) }
    let sentinel = Unmanaged<Sentinel>.fromOpaque(refcon).takeUnretainedValue()
    return MainActor.assumeIsolated { sentinel.handle(type: type, event: event) }
}
