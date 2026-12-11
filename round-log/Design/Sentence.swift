import SwiftUI

enum SentencePiece {
    case text(String)
    case token(String, set: Bool = true, label: String? = nil, action: () -> Void)
    case add(String, label: String, action: () -> Void)
    case view(AnyView, glue: Bool = false)
    case lineBreak
}

struct SentenceView: View {
    let pieces: [SentencePiece]
    var size: CGFloat = 29
    var lineHeight: CGFloat = 1.55
    var tracking: CGFloat = -0.6

    var body: some View {
        SentenceFlow(fontSize: size, lineHeight: size * lineHeight, space: size * 0.26) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                item.view
                    .layoutValue(key: GapBefore.self, value: item.gap)
                    .layoutValue(key: BreakBefore.self, value: item.breakBefore)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private struct Item {
        var view: AnyView
        var gap: Bool
        var breakBefore: Bool
    }

    private var items: [Item] {
        var out: [Item] = []
        var pendingSpace = false
        var pendingBreak = false
        func push(_ v: AnyView, glue: Bool = false) {
            out.append(Item(view: v, gap: pendingSpace && !glue, breakBefore: pendingBreak))
            pendingSpace = false; pendingBreak = false
        }
        for piece in pieces {
            switch piece {
            case .text(let s):
                var word = ""
                for ch in s {
                    if ch == " " {
                        if !word.isEmpty { push(AnyView(plain(word))); word = "" }
                        pendingSpace = true
                    } else { word.append(ch) }
                }
                if !word.isEmpty { push(AnyView(plain(word))) }
            case let .token(text, set, label, action):
                push(AnyView(SentenceToken(text: text, set: set, size: size, tracking: tracking, action: action)
                    .accessibilityLabel(label ?? text)))
            case let .add(text, label, action):
                push(AnyView(Button(action: action) {
                    Text(text).font(.inter(size, .light)).tracking(tracking).foregroundStyle(Color(hex: 0xA3A39F))
                }.buttonStyle(.plain).accessibilityLabel(label)))
            case let .view(v, glue):
                push(v, glue: glue)
            case .lineBreak:
                pendingBreak = true; pendingSpace = false
            }
        }
        return out
    }

    private func plain(_ s: String) -> some View {
        Text(s).font(.inter(size, .light)).tracking(tracking).foregroundStyle(Color.inkSoft).fixedSize()
    }
}

struct SentenceToken: View {
    let text: String
    var set = true
    var size: CGFloat = 29
    var tracking: CGFloat = -0.6
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button {
            action(); Haptics.tick()
        } label: {
            Text(text)
                .font(.inter(size, .medium)).tracking(tracking)
                .foregroundStyle(set ? Color.ink : Color(hex: 0x9A9A96))
                .contentTransition(.interpolate)
                .animation(.easeOut(duration: 0.22), value: text)
                .animation(.easeOut(duration: 0.22), value: set)
                .padding(.horizontal, 2)
                .overlay(alignment: .bottom) { Underline(set: set).offset(y: size * 0.02) }
                .fixedSize()
                .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(PressScaleStyle(scale: 0.96))
        .disabled(disabled)
    }
}

struct Underline: View {
    var set = true
    var body: some View {
        if set {
            Rectangle().fill(Color.accent).frame(height: 2)
        } else {
            GeometryReader { g in
                Path { p in p.move(to: CGPoint(x: 0, y: 1)); p.addLine(to: CGPoint(x: g.size.width, y: 1)) }
                    .stroke(Color.black.opacity(0.2), style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
            }
            .frame(height: 2)
        }
    }
}

struct InlineField: View {
    @Binding var text: String
    let placeholder: String
    var size: CGFloat = 26
    var weight: Font.Weight = .medium
    var tracking: CGFloat = -0.5
    var secure = false
    var reveal = false
    var keyboard: UIKeyboardType = .default
    var contentType: UITextContentType? = nil
    var capitalization: TextInputAutocapitalization = .words
    var onCommit: () -> Void = {}
    @FocusState private var focused: Bool

    var body: some View {
        let ghost = text.isEmpty ? placeholder : (secure && !reveal ? String(repeating: "●", count: text.count) + " " : text)
        Text(ghost)
            .font(.inter(size, weight)).tracking(tracking)
            .lineLimit(1)
            .padding(.horizontal, 2)
            .padding(.trailing, 1)
            .opacity(0)
            .overlay(alignment: .leading) {
                Group {
                    if secure && !reveal {
                        SecureField("", text: $text, prompt: prompt)
                    } else {
                        TextField("", text: $text, prompt: prompt)
                    }
                }
                .font(.inter(size, weight)).tracking(tracking)
                .foregroundStyle(Color.ink)
                .tint(Color.accent)
                .keyboardType(keyboard)
                .textContentType(contentType)
                .textInputAutocapitalization(capitalization)
                .autocorrectionDisabled()
                .focused($focused)
                .onSubmit(onCommit)
                .padding(.horizontal, 2)
            }
            .overlay(alignment: .bottom) { Rectangle().fill(Color.accent).frame(height: 2).offset(y: size * 0.02) }
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            .accessibilityLabel(placeholder)
    }

    private var prompt: Text {
        Text(placeholder).foregroundStyle(Color(hex: 0xBDBDB9))
    }
}

private struct GapBefore: LayoutValueKey { static let defaultValue = false }
private struct BreakBefore: LayoutValueKey { static let defaultValue = false }

struct SentenceFlow: Layout {
    var fontSize: CGFloat
    var lineHeight: CGFloat
    var space: CGFloat

    struct Cache { var sizes: [CGSize] = [] }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    private func measure(_ subviews: Subviews, maxWidth: CGFloat) -> [CGSize] {
        subviews.map { s in
            let ideal = s.sizeThatFits(.unspecified)
            if ideal.width > maxWidth { return s.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil)) }
            return ideal
        }
    }

    private func positions(_ subviews: Subviews, sizes: [CGSize], maxWidth: CGFloat) -> ([CGPoint], CGSize) {
        var pts: [CGPoint] = []
        var x: CGFloat = 0, line = 0, widest: CGFloat = 0
        for (i, s) in subviews.enumerated() {
            let w = sizes[i].width
            let gap = s[GapBefore.self] ? space : 0
            if i > 0 && (s[BreakBefore.self] || x + gap + w > maxWidth + 0.5) {
                line += 1; x = 0
            } else if i > 0 {
                x += gap
            }
            pts.append(CGPoint(x: x, y: CGFloat(line) * lineHeight))
            x += w
            widest = max(widest, x)
        }
        let h = subviews.isEmpty ? 0 : CGFloat(line + 1) * lineHeight
        return (pts, CGSize(width: widest, height: h))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let maxW = proposal.width ?? .infinity
        let sizes = measure(subviews, maxWidth: maxW)
        let (_, size) = positions(subviews, sizes: sizes, maxWidth: maxW)
        return CGSize(width: proposal.width ?? size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let sizes = measure(subviews, maxWidth: bounds.width)
        let (pts, _) = positions(subviews, sizes: sizes, maxWidth: bounds.width)
        let baseline = (lineHeight + fontSize * 0.72) / 2
        for (i, s) in subviews.enumerated() {
            let d = s.dimensions(in: ProposedViewSize(sizes[i]))
            let y = bounds.minY + pts[i].y + baseline - d[VerticalAlignment.firstTextBaseline]
            s.place(at: CGPoint(x: bounds.minX + pts[i].x, y: y), proposal: ProposedViewSize(sizes[i]))
        }
    }
}
