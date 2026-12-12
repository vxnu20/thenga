import SwiftUI

@Observable
@MainActor
final class QuickLookupState {
    var text: String { didSet { if text != oldValue { resolve() } } }
    private(set) var result: LookupResult = .empty
    var needsPermission = false
    var openInApp: (String) -> Void = { _ in }
    var close: () -> Void = {}

    init(text: String = "") {
        self.text = text
        resolve()
    }

    private func resolve() {
        let r = ThengaDictionary.shared.resolve(text)
        withAnimation(.spring(duration: 0.35, bounce: 0.15)) { result = r }
    }
}

/// Compact lookup UI shared by the selection popup and the menu bar popover.
struct QuickLookupView: View {
    @Bindable var state: QuickLookupState
    var maxPerGroup = 8
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            searchBar
            Divider().opacity(0.5)
            content
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 380)
        .onAppear { if state.text.isEmpty { fieldFocused = true } }
        .onExitCommand { state.close() }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 22, height: 22)
            TextField("Look up a word…", text: $state.text)
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .medium))
                .focused($fieldFocused)
                .onSubmit { if case .suggestions(_, let words) = state.result, let w = words.first { state.text = w.word } }
            if !state.text.isEmpty {
                Button { state.text = ""; fieldFocused = true } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var content: some View {
        if state.needsPermission {
            PermissionCard()
        } else {
            switch state.result {
            case .empty:
                HStack(spacing: 8) {
                    Image(systemName: "character.book.closed").foregroundStyle(Color.thenga)
                    Text("Type an English or Malayalam word").foregroundStyle(.secondary)
                }
                .font(.callout)
            case .entry(let entry, let from):
                EntrySummary(entry: entry, matchedFrom: from, maxPerGroup: maxPerGroup) { state.openInApp(entry.word) }
                    .id(entry.id)
                    .transition(.blurReplace)
            case .reverse(let query, let matches):
                WordList(title: matches.isEmpty ? "No English words for “\(query)”" : "English words for “\(query)”",
                         words: matches) { state.text = $0 }
            case .suggestions(let query, let words):
                WordList(title: words.isEmpty ? "No match for “\(query)”" : "No exact match for “\(query)”. Did you mean…",
                         words: words) { state.text = $0 }
            }
        }
    }
}

private struct EntrySummary: View {
    let entry: WordEntry
    let matchedFrom: String?
    let maxPerGroup: Int
    let open: () -> Void
    @State private var speak = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.word).font(.system(size: 26, weight: .bold, design: .serif))
                    if let matchedFrom {
                        Text("from “\(matchedFrom)”").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button { speak += 1; AppModel.shared.speak(entry.word) } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .symbolEffect(.variableColor.iterative, value: speak)
                }
                .buttonStyle(.borderless)
                .help("Pronounce")
            }
            .appearStaggered(0)

            ForEach(Array(entry.groups.enumerated()), id: \.element.id) { index, group in
                VStack(alignment: .leading, spacing: 7) {
                    PosBadge(pos: group.pos)
                    FlowLayout(spacing: 6) {
                        ForEach(group.meanings.prefix(maxPerGroup), id: \.self) { m in
                            MeaningChip(text: m, compact: true) { AppModel.shared.copy(m) }
                        }
                        if group.meanings.count > maxPerGroup {
                            Text("+\(group.meanings.count - maxPerGroup)")
                                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                .padding(.vertical, 6)
                        }
                    }
                }
                .appearStaggered(index + 1)
            }

            Button(action: open) {
                Label("Open in Thenga", systemImage: "arrow.up.forward.app")
                    .font(.callout.weight(.medium))
            }
            .buttonStyle(.link)
            .appearStaggered(entry.groups.count + 1)
        }
    }
}

private struct WordList: View {
    let title: String
    let words: [WordSummary]
    let pick: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.callout).foregroundStyle(.secondary)
            ForEach(Array(words.prefix(8).enumerated()), id: \.element.id) { index, w in
                Button { pick(w.word) } label: {
                    HStack {
                        Text(w.word).font(.body.weight(.medium))
                        Spacer()
                        Text(w.preview).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .contentShape(.rect)
                    .padding(.vertical, 3)
                }
                .buttonStyle(.plain)
                .appearStaggered(index)
            }
        }
    }
}

private struct PermissionCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Allow Thenga to read selected text", systemImage: "hand.raised.fill")
                .font(.headline)
                .symbolRenderingMode(.multicolor)
            Text("Turn on Thenga in System Settings → Privacy & Security → Accessibility. Until then, type a word above.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Accessibility Settings") { SelectionReader.openAccessibilitySettings() }
                .buttonStyle(.borderedProminent)
                .tint(Color.thenga)
        }
    }
}
