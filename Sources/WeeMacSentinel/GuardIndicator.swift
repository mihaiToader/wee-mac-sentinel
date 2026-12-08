import AppKit
import SwiftUI

/// A small "Guarding" pill in the top-right corner of every screen while the
/// guard is on. It ignores the mouse and never takes focus.
@MainActor
final class GuardIndicator {
    private var panels: [NSPanel] = []

    func show() {
        hide()
        for screen in NSScreen.screens {
            let panel = NSPanel(
                contentRect: .zero,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.level = .statusBar
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

            let host = NSHostingView(rootView: Pill())
            panel.contentView = host
            let size = host.fittingSize
            let visible = screen.visibleFrame // below the menu bar
            panel.setFrame(
                NSRect(x: visible.maxX - size.width - 12, y: visible.maxY - size.height - 10,
                       width: size.width, height: size.height),
                display: true
            )
            panel.orderFrontRegardless()
            panels.append(panel)
        }
    }

    func hide() {
        panels.forEach { $0.orderOut(nil) }
        panels.removeAll()
    }

    private struct Pill: View {
        var body: some View {
            Label("Guarding", systemImage: "lock.shield.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.red.opacity(0.85)))
                .padding(2)
        }
    }
}
