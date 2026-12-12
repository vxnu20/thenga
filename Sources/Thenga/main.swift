import AppKit

// `Thenga --lookup <text>` prints a lookup result and exits (handy for scripting and testing).
if let i = CommandLine.arguments.firstIndex(of: "--lookup"), i + 1 < CommandLine.arguments.count {
    let text = CommandLine.arguments[(i + 1)...].joined(separator: " ")
    switch ThengaDictionary.shared.resolve(text) {
    case .empty: print("(empty)")
    case .entry(let e, let from):
        print(e.word + (from.map { "  (from \($0))" } ?? ""))
        for g in e.groups { print("  \(g.pos.label): \(g.meanings.joined(separator: ", "))") }
    case .reverse(_, let m), .suggestions(_, let m):
        print("Suggestions:"); m.prefix(10).forEach { print("  \($0.word) — \($0.preview)") }
    }
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
