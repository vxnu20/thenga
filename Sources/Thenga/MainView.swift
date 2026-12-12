import SwiftUI

struct MainView: View {
    @Bindable var model: AppModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 360)
        } detail: {
            ZStack {
                if let entry = model.entry {
                    WordDetailView(model: model, entry: entry)
                        .id(entry.id)
                        .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .trailing)).combined(with: .scale(scale: 0.98)),
                                                removal: .opacity))
                } else {
                    WelcomeView(model: model)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .animation(.spring(duration: 0.45, bounce: 0.2), value: model.entry?.id)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                if let toast = model.toast {
                    ToastView(message: toast)
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.9)))
                }
            }
        }
        .searchable(text: $model.query, placement: .sidebar, prompt: "English or മലയാളം")
        .searchFocused($searchFocused)
        .onSubmit(of: .search) {
            if let first = model.results.first { model.open(first.word) }
        }
        .navigationTitle("")
        .frame(minWidth: 760, minHeight: 600)
        .onAppear { searchFocused = true }
    }
}

// MARK: - Sidebar

private struct Sidebar: View {
    @Bindable var model: AppModel

    var body: some View {
        List(selection: Binding(get: { model.selectedWord }, set: { if let w = $0 { model.open(w) } })) {
            if model.query.trimmingCharacters(in: .whitespaces).isEmpty {
                if !model.favourites.isEmpty {
                    Section("Favourites") {
                        ForEach(model.favourites, id: \.self) { word in
                            Label(word, systemImage: "star.fill").tag(word)
                                .symbolRenderingMode(.multicolor)
                        }
                    }
                }
                Section {
                    ForEach(model.history, id: \.self) { word in
                        Label(word, systemImage: "clock.arrow.circlepath").tag(word)
                    }
                } header: {
                    HStack {
                        Text("Recent")
                        Spacer()
                        if !model.history.isEmpty {
                            Button("Clear") { model.clearHistory() }
                                .buttonStyle(.plain).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                Section(model.isReverse ? "English words for “\(model.query)”" : "Results") {
                    ForEach(model.results) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.word).font(.body.weight(.medium))
                            Text(item.preview).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .padding(.vertical, 2)
                        .tag(item.word)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .animation(.snappy, value: model.results)
        .animation(.snappy, value: model.history)
        .overlay {
            if !model.query.isEmpty && model.results.isEmpty {
                ContentUnavailableView.search(text: model.query)
            }
        }
    }
}

// MARK: - Welcome

private struct WelcomeView: View {
    let model: AppModel
    @State private var wotd: WordEntry? = ThengaDictionary.shared.wordOfTheDay()
    @State private var spin = 0.0

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                content
                    .padding(24)
                    // Centre vertically; scroll only if the window is smaller than the content.
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var content: some View {
        VStack(spacing: 18) {
            SwayingPalm(size: 108)
            VStack(spacing: 6) {
                Text("Thenga")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                Text("English ⇄ മലയാളം  ·  \(ThengaDictionary.shared.wordCount.formatted()) words")
                    .font(.title3).foregroundStyle(.secondary)
            }

            if let wotd {
                Button { model.open(wotd.word) } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Word of the day", systemImage: "sun.max.fill")
                                .font(.caption.weight(.semibold)).textCase(.uppercase)
                                .foregroundStyle(.orange)
                            Spacer()
                            Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
                        }
                        Text(wotd.word).font(.system(size: 26, weight: .semibold, design: .serif))
                        Text(wotd.groups.flatMap(\.meanings).prefix(4).joined(separator: " · "))
                            .font(.title3).foregroundStyle(.secondary).lineLimit(2)
                    }
                    .padding(20)
                    .frame(maxWidth: 420, alignment: .leading)
                    .glassCard(cornerRadius: 20, interactive: true)
                }
                .buttonStyle(.plain)
                .transition(.blurReplace)
                .id(wotd.id)
            }

            Button {
                withAnimation(.spring(duration: 0.5)) { spin += 360; wotd = ThengaDictionary.shared.randomWord() }
            } label: {
                Label("Surprise me", systemImage: "shuffle")
                    .rotationEffect(.degrees(spin))
            }
            .controlSize(.large)
            .buttonStyle(.bordered)

            HotKeyHint(model: model).padding(.top, 4)
        }
    }
}

struct HotKeyHint: View {
    let model: AppModel
    var body: some View {
        if model.hotKey != .off {
            HStack(spacing: 6) {
                Image(systemName: "text.cursor")
                Text("Select a word anywhere and press")
                Text(model.hotKey.label)
                    .font(.callout.monospaced().weight(.semibold))
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(.quaternary, in: .rect(cornerRadius: 6))
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
    }
}
