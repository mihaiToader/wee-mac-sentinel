import AppKit
import Combine
import SentinelCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: Settings
    let store: SecretStore
    let hotKey: HotKey

    @State private var hasSecret = false
    @State private var secret = ""
    @State private var confirm = ""
    @State private var secretMessage: String?
    @State private var accessibility = Permissions.accessibility
    @State private var inputMonitoring = Permissions.inputMonitoring
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    private enum Field { case secret, confirm }
    @FocusState private var focus: Field?

    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section("Permissions") {
                permissionRow("Accessibility", granted: accessibility, open: Permissions.openAccessibilitySettings)
                permissionRow("Input Monitoring", granted: inputMonitoring, open: Permissions.openInputMonitoringSettings)
            }

            Section("Unlock secret") {
                Text(hasSecret
                    ? "A secret is set. While guarding, type it to stop guarding."
                    : "No secret yet. Guarding can't start until you set one.")
                    .foregroundStyle(hasSecret ? Color.secondary : Color.orange)
                SecureField("New secret", text: $secret)
                    .focused($focus, equals: .secret)
                    .onSubmit { focus = .confirm }
                SecureField("Type it again", text: $confirm)
                    .focused($focus, equals: .confirm)
                    .onSubmit(saveSecret)
                HStack {
                    Button(hasSecret ? "Change secret" : "Save secret", action: saveSecret)
                        .disabled(secret.isEmpty)
                    if let secretMessage {
                        Text(secretMessage).foregroundStyle(.secondary)
                    }
                }
                Text("At least \(SecretVerifier.minimumLength) characters: letters, numbers, spaces and symbols. Return, Tab, Delete, Escape and arrow keys can't be part of it. Pressing them while guarded locks the screen, as does any shortcut with ⌘ or ⌃.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Guarding") {
                Picker("Start guarding after", selection: $settings.idleMinutes) {
                    Text("Never").tag(0)
                    ForEach([1, 2, 3, 5, 10, 15, 30, 60], id: \.self) { Text("\($0) min with no input").tag($0) }
                }
                LabeledContent("Guard now shortcut") {
                    ShortcutRecorder(shortcut: $settings.shortcut, hotKey: hotKey)
                }
                LabeledContent("Mouse drift allowed") {
                    HStack {
                        Slider(
                            value: Binding(
                                get: { Double(settings.mouseTolerance) },
                                set: { settings.mouseTolerance = Int($0) }
                            ),
                            in: 0...200, step: 10
                        )
                        Text("\(settings.mouseTolerance) pt").monospacedDigit().frame(width: 50, alignment: .trailing)
                    }
                }
                Toggle("Open at login", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            hasSecret = store.exists
            // Wait a tick: the field can't take focus until the window is key.
            DispatchQueue.main.async { focus = .secret }
        }
        .onReceive(tick) { _ in
            accessibility = Permissions.accessibility
            inputMonitoring = Permissions.inputMonitoring
        }
    }

    private func permissionRow(_ name: String, granted: Bool, open: @escaping () -> Void) -> some View {
        LabeledContent(name) {
            if granted {
                Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button("Open System Settings", action: open)
            }
        }
    }

    private func saveSecret() {
        let normalized = SecretVerifier.normalize(secret)
        guard normalized.count >= SecretVerifier.minimumLength else {
            secretMessage = "Too short."
            return
        }
        guard !normalized.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            secretMessage = "Contains a character that can't be typed as part of it."
            return
        }
        guard secret == confirm else {
            secretMessage = "The two entries don't match."
            return
        }
        do {
            try store.save(SecretVerifier.make(secret: secret))
            hasSecret = true
            secret = ""
            confirm = ""
            secretMessage = "Saved."
            focus = nil
        } catch {
            secretMessage = "Couldn't save: \(error.localizedDescription)"
        }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "Couldn't change this: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

/// Click, then press the new shortcut. Escape cancels.
struct ShortcutRecorder: View {
    @Binding var shortcut: Shortcut
    let hotKey: HotKey

    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button(recording ? "Press a shortcut…" : shortcut.display) {
            recording ? stop() : start()
        }
        .onDisappear { if recording { stop() } }
    }

    private func start() {
        recording = true
        hotKey.unregister() // otherwise pressing the current shortcut would start guarding
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { // Escape
                stop()
                return nil
            }
            let flags = event.modifierFlags
            guard flags.contains(.command) || flags.contains(.control) || flags.contains(.option) else {
                NSSound.beep() // needs ⌘, ⌃ or ⌥ so it can't fire while typing
                return nil
            }
            shortcut = Shortcut(event: event)
            stop()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        hotKey.register(shortcut)
    }
}
