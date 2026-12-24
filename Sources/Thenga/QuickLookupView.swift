import SwiftUI

@Observable
@MainActor
final class QuickLookupState {
    var text: String { didSet { if text != oldValue { resolve() } } }
    private(set) var result: LookupResult = .empty
    var needsPermission = false
    private(set) var copied: String?
    @ObservationIgnored private var copiedTask: Task<Void, Never>?
    var openInApp: (String) -> Void = { _ in }
    var close: () -> Void = {}

    init(text: String = "") {
        self.text = text
        resolve()
    }

    /// Copies a meaning and briefly confirms it inside the popup itself.
    func copy(_ meaning: String) {
        AppModel.shared.copy(meaning)
        copiedTask?.cancel()
        withAnimation(.spring(duration: 0.3)) { copied = meaning }
        copiedTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.4))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { self.copied = nil }
        }
    }

    /// Return key: open the word shown, or pick the first suggestion.
    func submit() {
        switch result {
        case .entry(let e, _): openInApp(e.word)
        case .suggestions(_, let words), .reverse(_, let words):
            if let w = words.first { text = w.word }
        case .empty: break
        }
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
    /// Taller results scroll instead of growing past the screen.
    var maxContentHeight: CGFloat = 440
    @FocusState private var fieldFocused: Bool
    @State private var contentHeight: CGFloat = 120

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            searchBar
            Divider().opacity(0.5)
            ScrollView {
                content
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(contentHeight, maxContentHeight))
        }
        .frame(width: 380)
        .overlay(alignment: .bottom) {
            if let copied = state.copied {
                Label("Copied “\(copied)”", systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.thickMaterial, in: Capsule())
                    .padding(.horizontal, 16).padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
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
                .onSubmit { state.submit() }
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
                EntrySummary(entry: entry, matchedFrom: from, maxPerGroup: maxPerGroup,
                             copy: { state.copy($0) }, open: { state.openInApp(entry.word) })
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
    let copy: (String) -> Void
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
                            MeaningChip(text: m, compact: true) { copy(m) }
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
                            .lineLimit(1).layoutPriority(1)
                        Spacer(minLength: 12)
                        Text(w.preview).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.tail)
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
