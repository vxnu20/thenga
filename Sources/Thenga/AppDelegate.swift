import AppKit
import SwiftUI

/// Main window whose minimise button can send it to the menu bar instead of the Dock.
private final class MainWindow: NSWindow {
    var onMiniaturizeToTray: (() -> Bool)?
    override func miniaturize(_ sender: Any?) {
        if onMiniaturizeToTray?() == true { return }
        super.miniaturize(sender)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let model = AppModel.shared
    private var statusItem: NSStatusItem!
    private var window: MainWindow?
    private var settingsWindow: NSWindow?
    private var popover: NSPopover?
    private let lookupPanel = LookupPanelController()
    private var hotKey: GlobalHotKey?

    // MARK: Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = buildMainMenu()
        setUpStatusItem()

        hotKey = GlobalHotKey { [weak self] in self?.lookUpSelection() }
        hotKey?.register(model.hotKey)
        model.onHotKeyChange = { [weak self] in
            guard let self else { return }
            self.hotKey?.register(self.model.hotKey)
        }

        lookupPanel.openInApp = { [weak self] word in self?.showMainWindow(word: word) }
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()

        // Launched as a login item → stay quietly in the menu bar.
        let launchedAtLogin = (NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?
            .enumCodeValue == keyAELaunchedAsLogInItem)
        if launchedAtLogin {
            NSApp.setActivationPolicy(.accessory)
        } else {
            showMainWindow()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showMainWindow() }
        return true
    }

    // MARK: Main window

    func showMainWindow(word: String? = nil) {
        popover?.performClose(nil)
        NSApp.setActivationPolicy(.regular)

        if window == nil {
            let w = MainWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 620),
                               styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                               backing: .buffered, defer: false)
            w.title = "Thenga"
            w.titlebarAppearsTransparent = true
            w.toolbarStyle = .unified
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.setFrameAutosaveName("ThengaMain")
            if !w.setFrameUsingName("ThengaMain") { w.center() }
            w.onMiniaturizeToTray = { [weak self] in
                guard let self, self.model.minimizeToMenuBar else { return false }
                self.sendToMenuBar()
                return true
            }
            window = w
        }
        guard let window else { return }
        // The SwiftUI tree is built only while the window is visible.
        if window.contentViewController == nil {
            window.contentViewController = NSHostingController(rootView: MainView(model: model))
        }
        if let word { model.query = ""; model.open(word) }

        let wasHidden = !window.isVisible
        if wasHidden { window.alphaValue = 0 }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        if wasHidden {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                window.animator().alphaValue = 1
            }
        }
    }

    /// Hide the window with a fade + shrink towards the menu bar and drop the Dock icon.
    private func sendToMenuBar() {
        guard let window else { return }
        let start = window.frame
        var target = start.insetBy(dx: start.width * 0.06, dy: start.height * 0.06)
        if let button = statusItem.button, let bw = button.window {
            let r = bw.convertToScreen(button.convert(button.bounds, to: nil))
            target.origin.y += (r.minY - start.maxY) * 0.15
            target.origin.x += (r.midX - start.midX) * 0.15
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            window.animator().alphaValue = 0
            window.animator().setFrame(target, display: true)
        }, completionHandler: {
            Task { @MainActor in
                window.orderOut(nil)
                window.setFrame(start, display: false)
                window.alphaValue = 1
                self.windowDidHide()
            }
        })
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard sender === window else { return true }
        sendToMenuBar()
        return false
    }

    private func windowDidHide() {
        window?.contentViewController = nil // free the SwiftUI view tree while in the background
        if model.hideDockWhenClosed && settingsWindow?.isVisible != true {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    // MARK: Settings

    @objc func showSettings() {
        popover?.performClose(nil)
        NSApp.setActivationPolicy(.regular)
        if settingsWindow == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
            w.title = "Thenga Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            settingsWindow = w
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowWillClose(_ notification: Notification) {
        guard let w = notification.object as? NSWindow, w === settingsWindow else { return }
        settingsWindow = nil
        if window?.isVisible != true && model.hideDockWhenClosed {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    // MARK: Status item (menu bar)

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }
        let image = Bundle.main.image(forResource: "MenuBarIcon") ?? NSImage(systemSymbolName: "character.book.closed", accessibilityDescription: nil)
        image?.isTemplate = true
        image?.size = NSSize(width: 18, height: 18)
        button.image = image
        button.toolTip = "Thenga"
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showStatusMenu()
        } else {
            togglePopover(sender)
        }
    }

    private func togglePopover(_ button: NSStatusBarButton) {
        if let popover, popover.isShown { popover.performClose(nil); return }
        let state = QuickLookupState()
        state.openInApp = { [weak self] w in self?.showMainWindow(word: w) }
        state.close = { [weak self] in self?.popover?.performClose(nil) }

        let controller = NSHostingController(rootView: QuickLookupView(state: state))
        controller.sizingOptions = .preferredContentSize
        let p = NSPopover()
        p.behavior = .transient
        p.animates = true
        p.contentViewController = controller
        popover = p
        p.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        p.contentViewController?.view.window?.makeKey()
        NSApp.activate()
        NotificationCenter.default.addObserver(forName: NSPopover.didCloseNotification, object: p, queue: .main) { [weak self] _ in
            Task { @MainActor in
                if self?.popover === p { self?.popover = nil } // release the view tree
            }
        }
    }

    private func showStatusMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Open Thenga", action: #selector(openMainWindow), keyEquivalent: "").target = self
        let lookup = menu.addItem(withTitle: "Look Up Selection", action: #selector(lookUpSelectionAction), keyEquivalent: "")
        lookup.target = self
        if model.hotKey != .off { lookup.toolTip = model.hotKey.label }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Thenga", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil // restore left-click behaviour
    }

    @objc private func openMainWindow() { showMainWindow() }
    @objc private func lookUpSelectionAction() {
        // Give the menu time to close and focus to return to the previous app.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.lookUpSelection() }
    }

    // MARK: Selection lookup

    func lookUpSelection() {
        if lookupPanel.isVisible { lookupPanel.dismiss(); return }
        guard SelectionReader.isTrusted else {
            SelectionReader.requestPermission()
            lookupPanel.show(text: "", needsPermission: true)
            return
        }
        SelectionReader.read { [weak self] text in
            self?.lookupPanel.show(text: text ?? "")
        }
    }

    /// Services menu: "Look Up in Thenga" (works without Accessibility permission).
    @objc func lookUpWord(_ pboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let text = pboard.string(forType: .string) ?? ""
        lookupPanel.show(text: text)
    }

    // MARK: Main menu

    private func buildMainMenu() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Thenga", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        let services = NSMenu()
        appMenu.addItem(withTitle: "Services", action: nil, keyEquivalent: "").submenu = services
        NSApp.servicesMenu = services
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Thenga", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Thenga", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = appMenu

        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Find", action: #selector(NSResponder.performTextFinderAction(_:)), keyEquivalent: "f").tag = 1
        main.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit

        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        main.addItem(withTitle: "Window", action: nil, keyEquivalent: "").submenu = windowMenu
        NSApp.windowsMenu = windowMenu

        return main
    }
}
