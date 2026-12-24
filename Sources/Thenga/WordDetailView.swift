import SwiftUI

struct WordDetailView: View {
    let model: AppModel
    let entry: WordEntry
    @State private var phrases: [String] = []
    @State private var speakBounce = 0
    @State private var starBounce = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                ForEach(Array(entry.groups.enumerated()), id: \.element.id) { index, group in
                    SenseCard(group: group, index: index) { model.copy($0) }
                }
                if !phrases.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Phrases & idioms", systemImage: "text.word.spacing")
                            .font(.caption.weight(.semibold)).textCase(.uppercase).foregroundStyle(.secondary)
                        FlowLayout(spacing: 8) {
                            ForEach(phrases, id: \.self) { p in
                                Button(p) { model.open(p) }
                                    .buttonStyle(.link)
                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(.quaternary.opacity(0.6), in: Capsule())
                            }
                        }
                    }
                    .appearStaggered(entry.groups.count + 1)
                }
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 28)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .task(id: entry.id) { phrases = ThengaDictionary.shared.phrases(startingWith: entry.word) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 14) {
                Text(entry.word)
                    .font(.system(size: 46, weight: .bold, design: .serif))
                    .textSelection(.enabled)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 12)
                HStack(spacing: 8) {
                    headerButton("speaker.wave.2.fill", help: "Pronounce") {
                        speakBounce += 1; model.speak(entry.word)
                    }
                    .symbolEffect(.variableColor.iterative, value: speakBounce)

                    headerButton(model.isFavourite(entry.word) ? "star.fill" : "star",
                                 help: "Favourite",
                                 tint: model.isFavourite(entry.word) ? .yellow : nil) {
                        starBounce += 1; model.toggleFavourite(entry.word)
                    }
                    .symbolEffect(.bounce, value: starBounce)
                    .contentTransition(.symbolEffect(.replace))

                    headerButton("doc.on.doc", help: "Copy all meanings") {
                        model.copy(model.copyText(for: entry))
                    }
                }
                .fixedSize()
            }
            // Parts of speech wrap onto new lines as whole badges when space is tight.
            FlowLayout(spacing: 14) {
                ForEach(entry.groups) { PosBadge(pos: $0.pos) }
                Text("\(entry.meaningCount) meanings")
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).fixedSize()
            }
        }
        .appearStaggered(0)
    }

    private func headerButton(_ symbol: String, help: String, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint ?? .primary)
                .frame(width: 36, height: 36)
                .glassCard(cornerRadius: 18, interactive: true)
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

private struct SenseCard: View {
    let group: SenseGroup
    let index: Int
    let copy: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                PosBadge(pos: group.pos)
                Spacer()
                Text("\(group.meanings.count)").font(.caption.monospacedDigit()).foregroundStyle(.tertiary)
            }
            FlowLayout(spacing: 8) {
                ForEach(group.meanings, id: \.self) { m in
                    MeaningChip(text: m) { copy(m) }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 18)
        .appearStaggered(index + 1)
    }
}
