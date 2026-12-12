import AppKit
import Carbon.HIToolbox

/// A system-wide hotkey using Carbon's RegisterEventHotKey.
/// It is purely event driven (no polling) and does not need Accessibility permission to register.
final class GlobalHotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let me = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let hotKey = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { hotKey.action() }
            return noErr
        }, 1, &spec, me, &handler)
    }

    func register(_ preset: HotKeyPreset) {
        unregister()
        guard let (key, mods) = preset.carbon else { return }
        let id = EventHotKeyID(signature: OSType(0x5448_4E47), id: 1) // 'THNG'
        let status = RegisterEventHotKey(key, mods, id, GetApplicationEventTarget(), 0, &ref)
        if status != noErr { NSLog("Thenga: hotkey %@ unavailable (%d)", preset.label, status) }
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }

    deinit {
        unregister()
        if let handler { RemoveEventHandler(handler) }
    }
}
