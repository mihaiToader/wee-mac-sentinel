import AppKit
import Combine
import SentinelCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = Settings()
    private let store = SecretStore.standard
    private lazy var sentinel = Sentinel(settings: settings, store: store)
    private let hotKey = HotKey()
    private let indicator = GuardIndicator()

    private var statusItem: NSStatusItem!
    private var idleTimer: Timer?
    private var screenLocked = false
    private var settingsWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateIcon()

        sentinel.onStateChange = { [weak self] in self?.guardStateChanged() }
        hotKey.action = { [weak self] in self?.guardNow() }
        settings.$shortcut
            .sink { [weak self] in self?.hotKey.register($0) }
            .store(in: &cancellables)

        idleTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIdle() }
        }

        let center = DistributedNotificationCenter.default()
        center.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.screenLocked = true
                self?.sentinel.disarm()
            }
        }
        center.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenLocked = false }
        }

        if !Permissions.allGranted { Permissions.requestAll() }
        if !Permissions.allGranted || !store.exists { showSettings() }
    }

    // MARK: Guarding

    @objc private func guardNow() {
        do {
            try sentinel.arm()
        } catch Sentinel.ArmError.noSecret {
            showSettings()
        } catch {
            Permissions.requestAll()
            showSettings()
        }
    }

    private func checkIdle() {
        guard sentinel.state == .disarmed, !screenLocked, settings.idleMinutes > 0,
              store.exists, Permissions.accessibility else { return }
        let anyInput = CGEventType(rawValue: ~0)!
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        if idle >= Double(settings.idleMinutes * 60) {
            try? sentinel.arm()
        }
    }

    // MARK: Menu bar

    private func guardStateChanged() {
        updateIcon()
        if sentinel.state == .armed {
            settingsWindow?.close() // don't leave the secret fields up while away
            indicator.show()
        } else {
            indicator.hide()
        }
    }

    private func updateIcon() {
        let armed = sentinel.state == .armed
        let image = NSImage(
            systemSymbolName: armed ? "lock.shield.fill" : "shield",
            accessibilityDescription: armed ? "Wee Mac Sentinel: guarding" : "Wee Mac Sentinel: not guarding"
        )
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.contentTintColor = armed ? .systemRed : nil
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let armed = sentinel.state == .armed
        menu.addItem(info(armed ? "Guarding: type your secret to stop" : "Not guarding"))

        if !store.exists { menu.addItem(info("⚠︎ No unlock secret set")) }
        if !Permissions.allGranted { menu.addItem(info("⚠︎ Permissions missing")) }
        if Permissions.secureInputActive {
            menu.addItem(info("⚠︎ Secure Keyboard Entry is on: keys can't be watched"))
        }

        menu.addItem(.separator())
        let guardItem = NSMenuItem(title: "Guard Now  \(settings.shortcut.display)", action: #selector(guardNow), keyEquivalent: "")
        guardItem.target = self
        guardItem.isEnabled = !armed
        menu.addItem(guardItem)
        menu.addItem(info(settings.idleMinutes > 0
            ? "Guards automatically after \(settings.idleMinutes) min idle"
            : "Automatic guarding is off"))

        menu.addItem(.separator())
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(NSMenuItem(title: "Quit Wee Mac Sentinel", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func info(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    // MARK: Settings window

    @objc private func showSettings() {
        if settingsWindow?.isVisible != true {
            // Fresh view each time it opens: cleared fields, secret field focused.
            let view = SettingsView(settings: settings, store: store, hotKey: hotKey)
            let window = settingsWindow ?? NSWindow(contentViewController: NSHostingController(rootView: view))
            window.contentViewController = NSHostingController(rootView: view)
            window.title = "Wee Mac Sentinel"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
