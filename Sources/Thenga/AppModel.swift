import AppKit
import SwiftUI
import AVFoundation
import ServiceManagement

/// Global hotkey presets offered in Settings.
enum HotKeyPreset: String, CaseIterable, Identifiable {
    case ctrlOptD, ctrlOptSpace, cmdShiftE, cmdOptL, off
    var id: String { rawValue }

    var label: String {
        switch self {
        case .ctrlOptD: "⌃⌥D"
        case .ctrlOptSpace: "⌃⌥Space"
        case .cmdShiftE: "⇧⌘E"
        case .cmdOptL: "⌥⌘L"
        case .off: "Off"
        }
    }

    /// Carbon virtual key code and modifier mask.
    var carbon: (key: UInt32, mods: UInt32)? {
        let cmd: UInt32 = 1 << 8, shift: UInt32 = 1 << 9, opt: UInt32 = 1 << 11, ctrl: UInt32 = 1 << 12
        switch self {
        case .ctrlOptD: return (2, ctrl | opt)
        case .ctrlOptSpace: return (49, ctrl | opt)
        case .cmdShiftE: return (14, cmd | shift)
        case .cmdOptL: return (37, cmd | opt)
        case .off: return nil
        }
    }
}

/// App-wide state shared by the main window, menu bar popover, settings and lookup popup.
@Observable
@MainActor
final class AppModel {
    static let shared = AppModel()
    private let defaults = UserDefaults.standard
    let dictionary = ThengaDictionary.shared

    // Search / selection
    var query: String = "" { didSet { if query != oldValue { runSearch() } } }
    private(set) var results: [WordSummary] = []
    private(set) var isReverse = false
    var selectedWord: String? { didSet { loadSelection() } }
    private(set) var entry: WordEntry?
    var toast: String?

    // Persistence
    private(set) var history: [String]
    private(set) var favourites: [String]

    var hotKey: HotKeyPreset { didSet { defaults.set(hotKey.rawValue, forKey: "hotKey"); onHotKeyChange?() } }
    var hideDockWhenClosed: Bool { didSet { defaults.set(hideDockWhenClosed, forKey: "hideDock") } }
    var minimizeToMenuBar: Bool { didSet { defaults.set(minimizeToMenuBar, forKey: "minimizeToMenuBar") } }
    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do { newValue ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
            catch { showToast("Couldn’t change login item: \(error.localizedDescription)") }
        }
    }

    @ObservationIgnored var onHotKeyChange: (() -> Void)?
    @ObservationIgnored private lazy var speech = AVSpeechSynthesizer()
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    private init() {
        history = defaults.stringArray(forKey: "history") ?? []
        favourites = defaults.stringArray(forKey: "favourites") ?? []
        hotKey = HotKeyPreset(rawValue: defaults.string(forKey: "hotKey") ?? "") ?? .ctrlOptD
        hideDockWhenClosed = defaults.object(forKey: "hideDock") as? Bool ?? true
        minimizeToMenuBar = defaults.object(forKey: "minimizeToMenuBar") as? Bool ?? true
    }

    // MARK: Search

    private func runSearch() {
        let q = query.trimmingCharacters(in: .whitespaces)
        isReverse = ThengaDictionary.containsMalayalam(q)
        results = isReverse ? dictionary.reverseSearch(q) : dictionary.prefixSearch(q)
    }

    private func loadSelection() {
        guard let w = selectedWord else { entry = nil; return }
        entry = dictionary.entry(for: w)
        if let e = entry { remember(e.word) }
    }

    func open(_ word: String) {
        withAnimation(.snappy) { selectedWord = word }
    }

    // MARK: History & favourites

    private func remember(_ word: String) {
        history.removeAll { $0.caseInsensitiveCompare(word) == .orderedSame }
        history.insert(word, at: 0)
        if history.count > 40 { history.removeLast(history.count - 40) }
        defaults.set(history, forKey: "history")
    }

    func clearHistory() {
        withAnimation { history = [] }
        defaults.set(history, forKey: "history")
    }

    func isFavourite(_ word: String) -> Bool { favourites.contains(word) }

    func toggleFavourite(_ word: String) {
        withAnimation(.snappy) {
            if let i = favourites.firstIndex(of: word) { favourites.remove(at: i) } else { favourites.insert(word, at: 0) }
        }
        defaults.set(favourites, forKey: "favourites")
    }

    // MARK: Utilities

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        showToast("Copied “\(text)”")
    }

    func showToast(_ message: String) {
        toastTask?.cancel()
        withAnimation(.spring(duration: 0.35)) { toast = message }
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { self.toast = nil }
        }
    }

    func speak(_ word: String) {
        speech.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: word)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.45
        speech.speak(utterance)
    }

    func copyText(for entry: WordEntry) -> String {
        var lines = [entry.word]
        for g in entry.groups { lines.append("\(g.pos.label): \(g.meanings.joined(separator: ", "))") }
        return lines.joined(separator: "\n")
    }
}
