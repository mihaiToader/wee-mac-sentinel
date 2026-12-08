import Foundation

/// User preferences, saved in UserDefaults. The secret is not here: see SecretStore.
@MainActor
final class Settings: ObservableObject {
    private let defaults = UserDefaults.standard

    /// Minutes without input before guarding starts on its own. 0 turns it off.
    @Published var idleMinutes: Int {
        didSet { defaults.set(idleMinutes, forKey: "idleMinutes") }
    }

    /// How far the pointer may drift (in points) while guarded before it
    /// counts as someone touching the Mac. Absorbs a bumped desk or mouse.
    @Published var mouseTolerance: Int {
        didSet { defaults.set(mouseTolerance, forKey: "mouseTolerance") }
    }

    @Published var shortcut: Shortcut {
        didSet { defaults.set(try? JSONEncoder().encode(shortcut), forKey: "shortcut") }
    }

    init() {
        idleMinutes = defaults.object(forKey: "idleMinutes") as? Int ?? 5
        mouseTolerance = defaults.object(forKey: "mouseTolerance") as? Int ?? 40
        shortcut = defaults.data(forKey: "shortcut")
            .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .default
    }
}
