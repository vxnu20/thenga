import AppKit
import SwiftUI

/// Borderless floating panel that can take keyboard focus without activating the app,
/// so the user stays in whatever app they were reading.
private final class FloatingPanel: NSPanel {
    var onCancel: () -> Void = {}
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onCancel() }
}

/// Shows the selection lookup popup near the mouse pointer.
@MainActor
final class LookupPanelController {
    private var panel: FloatingPanel?
    private var state: QuickLookupState?
    private var clickMonitor: Any?
    private var anchorTop: CGPoint = .zero
    var openInApp: (String) -> Void = { _ in }

    var isVisible: Bool { panel?.isVisible == true }

    func show(text: String, needsPermission: Bool = false) {
        let state = QuickLookupState(text: text)
        state.needsPermission = needsPermission
        state.openInApp = { [weak self] word in self?.dismiss(); self?.openInApp(word) }
        state.close = { [weak self] in self?.dismiss() }
        self.state = state

        let panel = self.panel ?? makePanel()
        self.panel = panel

        let hosting = NSHostingView(rootView:
            QuickLookupView(state: state)
                .onGeometryChange(for: CGSize.self, of: { $0.size }) { [weak self] size in self?.resize(to: size) }
        )
        hosting.sizingOptions = []
        let size = hosting.fittingSize

        let container = Self.makeBackground()
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        if #available(macOS 26, *), let glass = container as? NSGlassEffectView {
            glass.contentView = hosting
        } else {
            container.addSubview(hosting)
        }
        panel.contentView = container

        // Place just below the pointer, kept on screen.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        var x = mouse.x - 40
        var top = mouse.y - 14
        x = min(max(x, visible.minX + 8), visible.maxX - size.width - 8)
        if top - size.height < visible.minY + 8 { top = min(mouse.y + size.height + 24, visible.maxY - 8) }
        anchorTop = CGPoint(x: x, y: top)
        panel.setFrame(NSRect(x: x, y: top - size.height, width: size.width, height: size.height), display: false)

        // Window fades in while the SwiftUI content springs up in a stagger.
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }
        installClickMonitor()
    }

    private func resize(to size: CGSize) {
        guard let panel, size.height > 0 else { return }
        var frame = NSRect(x: anchorTop.x, y: anchorTop.y - size.height, width: size.width, height: size.height)
        if let visible = (panel.screen ?? NSScreen.main)?.visibleFrame, frame.minY < visible.minY + 8 {
            frame.origin.y = visible.minY + 8 // grew past the bottom edge: slide up rather than clip
        }
        if panel.frame != frame { panel.setFrame(frame, display: true, animate: false) }
    }

    func dismiss() {
        guard let panel, panel.isVisible else { return }
        removeClickMonitor()
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, let panel = self.panel, panel.alphaValue == 0 else { return }
                panel.orderOut(nil)
                panel.contentView = nil // release the SwiftUI tree while idle
                self.state = nil
            }
        })
    }

    private func makePanel() -> FloatingPanel {
        let panel = FloatingPanel(contentRect: .zero,
                                  styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.onCancel = { [weak self] in self?.dismiss() }
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.dismiss() }
        }
        return panel
    }

    private static func makeBackground() -> NSView {
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = 20
            glass.wantsLayer = true
            return glass
        }
        let fx = NSVisualEffectView()
        fx.material = .popover
        fx.blendingMode = .behindWindow
        fx.state = .active
        fx.wantsLayer = true
        fx.layer?.cornerRadius = 16
        fx.layer?.masksToBounds = true
        return fx
    }

    private func installClickMonitor() {
        removeClickMonitor()
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.dismiss() }
        }
    }

    private func removeClickMonitor() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
    }
}
