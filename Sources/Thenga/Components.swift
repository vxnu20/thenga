import SwiftUI

extension Color {
    /// Thenga's palm green, taken from the app icon.
    static let thenga = Color(red: 0.30, green: 0.58, blue: 0.27)
    static let husk = Color(red: 0.52, green: 0.33, blue: 0.20)
}

extension View {
    /// Liquid Glass on macOS 26+, a material card on earlier systems.
    @ViewBuilder
    func glassCard(cornerRadius: CGFloat = 16, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(.regular.tint(tint).interactive(interactive), in: .rect(cornerRadius: cornerRadius))
        } else {
            self.background(.regularMaterial, in: .rect(cornerRadius: cornerRadius))
                .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(.white.opacity(0.08)))
        }
    }
}

/// Wraps children onto multiple lines, like text.
/// A child wider than the available width is offered that width, so long text wraps inside it.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(proposal.width ?? .infinity, subviews)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(bounds.width, subviews) {
            var x = bounds.minX
            for (index, size) in zip(row.indices, row.sizes) {
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row {
        var indices: [Int] = []; var sizes: [CGSize] = []
        var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0
    }

    private func size(of view: LayoutSubview, maxWidth: CGFloat) -> CGSize {
        let ideal = view.sizeThatFits(.unspecified)
        guard maxWidth.isFinite, ideal.width > maxWidth else { return ideal }
        return view.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
    }

    private func arrange(_ maxWidth: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for (i, view) in subviews.enumerated() {
            let size = size(of: view, maxWidth: maxWidth)
            if !rows[rows.count - 1].indices.isEmpty, rows[rows.count - 1].width + spacing + size.width > maxWidth {
                let last = rows[rows.count - 1]
                rows.append(Row(y: last.y + last.height + spacing))
            }
            var row = rows[rows.count - 1]
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(i)
            row.sizes.append(size)
            rows[rows.count - 1] = row
        }
        return rows
    }
}

/// A Malayalam meaning; click to copy.
struct MeaningChip: View {
    let text: String
    var compact = false
    var action: () -> Void
    @State private var hovering = false
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: compact ? 14 : 17, style: .continuous) }

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: compact ? 14 : 16, weight: .medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, compact ? 10 : 13)
                .padding(.vertical, compact ? 5 : 7)
                .background(shape.fill(Color.thenga.opacity(hovering ? 0.22 : 0.11)))
                .overlay(shape.strokeBorder(Color.thenga.opacity(hovering ? 0.45 : 0.18)))
                .scaleEffect(hovering ? 1.03 : 1)
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.spring(duration: 0.25, bounce: 0.4)) { hovering = h } }
        .help("Click to copy")
    }
}

/// Small capsule label for a part of speech.
struct PosBadge: View {
    let pos: PartOfSpeech
    var body: some View {
        Label(pos.label, systemImage: pos.symbol)
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            .foregroundStyle(Color.thenga)
            .lineLimit(1)
            .fixedSize() // never break a label mid-word; FlowLayout wraps whole badges instead
    }
}

struct ToastView: View {
    let message: String
    var body: some View {
        Label(message, systemImage: "checkmark.circle.fill")
            .font(.callout.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassCard(cornerRadius: 20)
            .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
    }
}

/// The app icon, swaying like a palm in the breeze when it appears and on hover.
/// The animation is finite on purpose: a forever-repeating animation keeps the CPU busy while idle.
struct SwayingPalm: View {
    var size: CGFloat = 120
    @State private var angle = 0.0
    private static let icon: NSImage = {
        let src = NSApp.applicationIconImage ?? NSImage()
        return NSImage(size: NSSize(width: 256, height: 256), flipped: false) { rect in
            src.draw(in: rect); return true
        }
    }()

    var body: some View {
        Image(nsImage: Self.icon)
            .resizable()
            .frame(width: size, height: size)
            .rotationEffect(.degrees(angle), anchor: .bottom)
            .shadow(color: Color.thenga.opacity(0.25), radius: 14, y: 8)
            .onAppear { gust() }
            .onHover { if $0 { gust() } }
    }

    private func gust() {
        angle = 5
        withAnimation(.spring(response: 0.9, dampingFraction: 0.25)) { angle = 0 }
    }
}

/// Staggered fade-and-rise used when meanings appear.
struct AppearModifier: ViewModifier {
    let index: Int
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 12)
            .blur(radius: shown ? 0 : 4)
            .onAppear {
                withAnimation(.spring(duration: 0.5, bounce: 0.25).delay(Double(min(index, 12)) * 0.045)) { shown = true }
            }
    }
}

extension View {
    func appearStaggered(_ index: Int) -> some View { modifier(AppearModifier(index: index)) }
}
