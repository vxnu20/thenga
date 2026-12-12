import AppKit
import ApplicationServices

/// Reads the text currently selected in the frontmost app.
///
/// 1. Accessibility API (`kAXSelectedTextAttribute`) — instant and doesn't touch the clipboard.
/// 2. Fallback for apps that don't expose it (browsers, Electron…): simulate ⌘C, read the
///    pasteboard, then restore its previous contents.
/// Both paths need the Accessibility permission.
enum SelectionReader {
    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    static func read(completion: @escaping (String?) -> Void) {
        guard isTrusted else { completion(nil); return }
        if let text = viaAccessibility(), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            completion(text)
            return
        }
        viaCopy(completion: completion)
    }

    private static func viaAccessibility() -> String? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.25)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        var selected: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focused as! AXUIElement, kAXSelectedTextAttribute as CFString, &selected) == .success
        else { return nil }
        return selected as? String
    }

    private static func viaCopy(completion: @escaping (String?) -> Void) {
        let pb = NSPasteboard.general
        // Snapshot the clipboard so the user's copied content survives.
        let saved: [[(NSPasteboard.PasteboardType, Data)]] = (pb.pasteboardItems ?? []).map { item in
            item.types.compactMap { t in item.data(forType: t).map { (t, $0) } }
        }
        let before = pb.changeCount

        let src = CGEventSource(stateID: .combinedSessionState)
        let cKey: CGKeyCode = 8
        let down = CGEvent(keyboardEventSource: src, virtualKey: cKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: cKey, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)

        var attempts = 0
        func poll() {
            attempts += 1
            if pb.changeCount != before {
                let text = pb.string(forType: .string)
                restore(saved, to: pb)
                completion(text)
            } else if attempts < 15 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.02, execute: poll)
            } else {
                completion(nil) // nothing was selected; clipboard untouched
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: poll)
    }

    private static func restore(_ saved: [[(NSPasteboard.PasteboardType, Data)]], to pb: NSPasteboard) {
        pb.clearContents()
        guard !saved.isEmpty else { return }
        let items = saved.map { pairs -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in pairs { item.setData(data, forType: type) }
            return item
        }
        pb.writeObjects(items)
    }
}
