import SwiftUI

enum Viz {
    static let cardRadius: CGFloat = 12
    static let dotIdle = Color(hex: 0xE2E2DF)
    static let track = Color(hex: 0xF1F1EF)
    static let unit = Color(hex: 0x8A8A86)

    static let mint = VizHue(base: Color(hex: 0x2FB36E), ink: Color(hex: 0x1C5236))
    static let teal = VizHue(base: Color(hex: 0x1FB3A6), ink: Color(hex: 0x11544E))
    static let sky = VizHue(base: Color(hex: 0x5DBBE6), ink: Color(hex: 0x1B5574))
    static let indigo = VizHue(base: Color(hex: 0x6F7CF0), ink: Color(hex: 0x2E3790))
    static let butter = VizHue(base: Color(hex: 0xF4BE3A), ink: Color(hex: 0x6B4F0B))
    static let apricot = VizHue(base: Color(hex: 0xFDB45C), ink: Color(hex: 0x7A4A0C))
    static let peach = VizHue(base: Color(hex: 0xF4874B), ink: Color(hex: 0x83360F))
    static let coral = VizHue(base: Color(hex: 0xF25F6D), ink: Color(hex: 0x8A2230))
}

struct VizHue {
    let base: Color
    let ink: Color
}

extension View {
    func cardSurface() -> some View {
        background(RoundedRectangle(cornerRadius: Viz.cardRadius, style: .continuous).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: Viz.cardRadius, style: .continuous).strokeBorder(Color.black.opacity(0.08), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: Viz.cardRadius, style: .continuous))
    }
}

struct WidgetCard<Content: View>: View {
    let title: String
    var subtitle: String?
    var divider = true
    var opens = true
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.inter(15.5, .semibold)).tracking(-0.2).foregroundStyle(Color.ink)
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle {
                        Text(subtitle).font(.inter(12)).foregroundStyle(Color.muted).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                if opens {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.label)
                        .padding(.top, 3)
                        .accessibilityHidden(true)
                }
            }
            if divider {
                Hairline().padding(.top, 12).padding(.bottom, 14)
            } else {
                Color.clear.frame(height: 12)
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
    }
}

struct HeroNumber: View {
    let value: String
    var unit: String?
    var size: CGFloat = 30

    var body: some View {
        (Text(value).foregroundStyle(Color.ink) + Text(unit ?? "").foregroundStyle(Viz.unit))
            .font(.inter(size, .medium))
            .tracking(-size * 0.035)
            .contentTransition(.numericText())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

struct DeltaLine: View {
    let trend: Trend
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            if trend.flat {
                Text(compact ? "Even" : "No change").font(.inter(12, .medium)).foregroundStyle(Color.label)
            } else {
                Image(systemName: trend.delta > 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                    .font(.system(size: 7))
                Text(trend.amount).font(.inter(12, .medium))
            }
            if !compact {
                Text("vs earlier rounds").font(.inter(12)).foregroundStyle(Color.muted)
            }
        }
        .foregroundStyle(trend.flat ? Color.label : trend.improving ? Color.goodText : Color.badText)
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(trend.spoken)
    }
}

struct EmptyNote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.inter(14)).foregroundStyle(Color.muted)
            .frame(maxWidth: .infinity, minHeight: 70, alignment: .topLeading)
    }
}

struct DotMatrix: View {
    let points: [TrendPoint]
    var rows = 11
    var tint: Color = Viz.mint.base
    var interactive = false
    var animateIn = false

    @State private var selected: Int?
    @State private var progress: Double = 1
    @State private var prepared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let tipRoom: CGFloat = 34
    private let dateRoom: CGFloat = 22

    private var sel: Int { min(selected ?? points.count - 1, points.count - 1) }

    private var heights: [Int] {
        let v = points.map(\.value)
        guard let lo = v.min(), let hi = v.max(), hi > lo else { return v.map { _ in Int(Double(rows) * 0.6) } }
        return v.map { 3 + Int((($0 - lo) / (hi - lo) * Double(rows - 3)).rounded()) }
    }

    var body: some View {
        GeometryReader { g in
            let n = max(1, points.count)
            let pitchX = g.size.width / CGFloat(n)
            let gridH = g.size.height - tipRoom - dateRoom
            let pitchY = gridH / CGFloat(rows)
            let sub = max(1, Int((pitchX / pitchY).rounded()))
            let dot = max(3, min(pitchX / CGFloat(sub), pitchY) * 0.64)
            let hs = heights
            let x = pitchX * (CGFloat(sel) + 0.5)
            let frac = n < 2 ? 0.5 : Double(sel) / Double(n - 1)
            let top = tipRoom + gridH - CGFloat(hs[sel]) * pitchY

            ZStack(alignment: .topLeading) {
                DotGrid(heights: hs, rows: rows, selected: sel, tint: tint, dot: dot, pitchX: pitchX, pitchY: pitchY, sub: sub, progress: progress)
                    .frame(width: g.size.width, height: gridH)
                    .offset(y: tipRoom)

                tooltip(points[sel])
                    .modifier(PinAt(point: CGPoint(x: x, y: top - 6), anchor: UnitPoint(x: frac, y: 1)))
                    .opacity(progress >= 1 ? 1 : 0)
                    .animation(.easeOut(duration: 0.2), value: progress >= 1)

                Text(Fmt.shortDate.string(from: points[sel].date))
                    .font(.inter(11.5, .medium))
                    .foregroundStyle(Color.inkSoft)
                    .fixedSize()
                    .modifier(PinAt(point: CGPoint(x: x, y: tipRoom + gridH + 7), anchor: UnitPoint(x: frac, y: 0)))
            }
            .contentShape(Rectangle())
            .gesture(scrub(pitchX: pitchX), including: interactive ? .all : .none)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Round by round")
        .accessibilityValue(points.map { "\(Fmt.shortDate.string(from: $0.date)): \($0.tip)" }.joined(separator: ", "))
        .onAppear {
            guard animateIn, !prepared else { return }
            prepared = true
            if reduceMotion { return }
            progress = 0
            withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.9).delay(0.08)) { progress = 1 }
        }
        .onChange(of: points.count) { _, _ in selected = nil }
    }

    private func scrub(pitchX: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                let i = max(0, min(points.count - 1, Int(v.location.x / pitchX)))
                if i != selected {
                    selected = i
                    Haptics.tick()
                }
            }
    }

    private func tooltip(_ p: TrendPoint) -> some View {
        Text(p.tip)
            .font(.inter(11.5, .medium))
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white)
                    .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
            )
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.black.opacity(0.08), lineWidth: 1))
            .fixedSize()
    }
}

private struct DotGrid: View, Animatable {
    let heights: [Int]
    let rows: Int
    let selected: Int
    let tint: Color
    let dot: CGFloat
    let pitchX: CGFloat
    let pitchY: CGFloat
    let sub: Int
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let n = heights.count
            for (i, h) in heights.enumerated() {
                let start = Double(i) / Double(max(1, n)) * 0.55
                let t = min(max((progress - start) / 0.45, 0), 1)
                let lit = Int((Double(h) * t).rounded(.up))
                let subPitch = pitchX / CGFloat(sub)
                for c in 0..<sub {
                    let x = pitchX * CGFloat(i) + subPitch * (CGFloat(c) + 0.5) - dot / 2
                    for r in 0..<lit {
                        let y = size.height - CGFloat(r + 1) * pitchY + (pitchY - dot) / 2
                        let rect = CGRect(x: x, y: y, width: dot, height: dot)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: dot * 0.28), with: .color(i == selected ? tint : Viz.dotIdle))
                    }
                }
            }
        }
    }
}

struct TickMeter: View {
    let share: Double
    var tint: Color = Viz.mint.base

    var body: some View {
        Canvas { ctx, size in
            let w: CGFloat = 3, gap: CGFloat = 2.6
            let n = max(1, Int((size.width + gap) / (w + gap)))
            let lit = Int((Double(n) * min(max(share, 0), 1)).rounded())
            let x0 = (size.width - (CGFloat(n) * (w + gap) - gap)) / 2
            for i in 0..<n {
                let rect = CGRect(x: x0 + CGFloat(i) * (w + gap), y: 0, width: w, height: size.height)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 1.2), with: .color(i < lit ? tint : Viz.dotIdle))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int((share * 100).rounded())) percent")
    }
}

struct SegmentBar: View {
    let parts: [(Double, Color)]
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { g in
            let total = max(0.0001, parts.map(\.0).reduce(0, +))
            HStack(spacing: 0) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                    if p.0 > 0 { p.1.frame(width: g.size.width * CGFloat(p.0 / total)) }
                }
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 2.5, style: .continuous))
        .background(RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(Viz.track))
    }
}

struct ShareBreakdown: View {
    struct Part { let name: String; let count: Int; let hue: VizHue }
    let parts: [Part]

    var body: some View {
        let n = max(1, parts.map(\.count).reduce(0, +))
        VStack(alignment: .leading, spacing: 14) {
            SegmentBar(parts: parts.map { (Double($0.count), $0.hue.base) })
            HStack(alignment: .top, spacing: 4) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(Int((Double(p.count) / Double(n) * 100).rounded()))%")
                            .font(.inter(17, .medium)).tracking(-0.3).foregroundStyle(Color.ink)
                        HStack(spacing: 5) {
                            Circle().fill(p.hue.base).frame(width: 7, height: 7)
                            Text(p.name).font(.inter(11.5)).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(parts.map { "\($0.name) \(Int((Double($0.count) / Double(n) * 100).rounded())) percent" }.joined(separator: ", "))
    }
}

struct SwatchLegend: View {
    let items: [(String, Color)]
    var body: some View {
        HStack(spacing: 14) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(it.1).frame(width: 10, height: 10)
                    Text(it.0).font(.inter(12)).foregroundStyle(Color.muted)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct StackedBars: View {
    struct Bar: Identifiable {
        let id: Int
        let label: String
        let parts: [Int]
    }

    let bars: [Bar]
    let colors: [Color]
    let capacity: Int
    var barWidth: CGFloat = 30

    var body: some View {
        GeometryReader { g in
            let h = g.size.height - 24
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(bars) { b in
                    VStack(spacing: 8) {
                        ZStack(alignment: .bottom) {
                            Viz.track
                            VStack(spacing: 0) {
                                ForEach(Array(b.parts.enumerated().reversed()), id: \.offset) { k, v in
                                    if v > 0 {
                                        colors[k % colors.count].frame(height: h * CGFloat(v) / CGFloat(max(1, capacity)))
                                    }
                                }
                            }
                        }
                        .frame(width: barWidth, height: h)
                        .clipShape(RoundedRectangle(cornerRadius: min(7, barWidth / 4), style: .continuous))
                        Text(b.label)
                            .font(.inter(11))
                            .foregroundStyle(Color.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(height: 16)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(b.label)
                    .accessibilityValue(b.parts.map(String.init).joined(separator: ", "))
                }
            }
        }
    }
}

struct BubbleDatum: Identifiable {
    let id: Int
    let name: String
    let share: Double
    let hue: VizHue
}

struct BubbleChart: View {
    enum Label { case percent, name }

    let data: [BubbleDatum]
    var label: Label = .percent

    var body: some View {
        GeometryReader { g in
            let layout = BubbleLayout.fit(data.map(\.share), in: g.size)
            ZStack(alignment: .topLeading) {
                ForEach(data) { d in
                    let c = layout[d.id]
                    Circle()
                        .fill(d.hue.base.opacity(0.26))
                        .frame(width: c.r * 2, height: c.r * 2)
                        .position(c.center)
                }
                ForEach(data) { d in
                    let c = layout[d.id]
                    if c.r >= (label == .percent ? 15 : 21) {
                        Text(text(d))
                            .font(.inter(label == .percent ? min(34, max(12, c.r * 0.36)) : min(13, max(10.5, c.r * 0.3)), label == .percent ? .regular : .medium))
                            .tracking(label == .percent ? -0.6 : 0)
                            .foregroundStyle(d.hue.ink)
                            .fixedSize()
                            .position(c.center)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(data.map { "\($0.name) \(Int(($0.share * 100).rounded())) percent" }.joined(separator: ", "))
    }

    private func text(_ d: BubbleDatum) -> String {
        label == .percent ? "\(Int((d.share * 100).rounded()))%" : d.name
    }
}

enum BubbleLayout {
    struct Circ { var center: CGPoint; var r: CGFloat }

    static func fit(_ shares: [Double], in size: CGSize) -> [Circ] {
        let n = shares.count
        guard n > 0, size.width > 0, size.height > 0 else { return [] }
        let maxS = max(shares.max() ?? 1, 0.0001)
        let r = shares.map { CGFloat(max(0.34, sqrt(max($0, 0) / maxS))) }
        let order = r.indices.sorted { r[$0] > r[$1] }
        var c = [CGPoint](repeating: .zero, count: n)
        var placed = [order[0]]
        let preferred: [Double] = [205, 145, 320, 40, 260, 90]

        for (k, i) in order.dropFirst().enumerated() {
            var best = CGPoint.zero, bestScore = Double.infinity
            for j in placed {
                for step in 0..<36 {
                    let a = Double(step) * 10
                    let d = r[j] + r[i] - 0.28 * r[i]
                    let p = CGPoint(x: c[j].x + d * CGFloat(cos(a * .pi / 180)), y: c[j].y - d * CGFloat(sin(a * .pi / 180)))
                    var score = 0.0
                    for m in placed {
                        let ideal = Double(r[m] + r[i] - 0.28 * r[i])
                        let dist = Double(hypot(p.x - c[m].x, p.y - c[m].y))
                        if dist < ideal - 0.001 { score += (ideal - dist) * 12 }
                    }
                    score += Double(hypot(p.x, p.y)) * 0.35
                    let pref = preferred[min(k, preferred.count - 1)]
                    var diff = abs(a - pref).truncatingRemainder(dividingBy: 360)
                    if diff > 180 { diff = 360 - diff }
                    score += diff * 0.004
                    if score < bestScore { bestScore = score; best = p }
                }
            }
            c[i] = best
            placed.append(i)
        }

        let minX = (0..<n).map { c[$0].x - r[$0] }.min()!, maxX = (0..<n).map { c[$0].x + r[$0] }.max()!
        let minY = (0..<n).map { c[$0].y - r[$0] }.min()!, maxY = (0..<n).map { c[$0].y + r[$0] }.max()!
        let s = min(size.width / (maxX - minX), size.height / (maxY - minY)) * 0.98
        let ox = (size.width - (maxX - minX) * s) / 2 - minX * s
        let oy = (size.height - (maxY - minY) * s) / 2 - minY * s
        return (0..<n).map { Circ(center: CGPoint(x: c[$0].x * s + ox, y: c[$0].y * s + oy), r: r[$0] * s) }
    }
}

struct BubbleLegendRow: View {
    let hue: VizHue
    let name: String
    let value: String
    let delta: Double?
    let higherIsBetter: Bool

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(hue.base).frame(width: 8, height: 8)
            Text(name).font(.inter(14.5)).foregroundStyle(Color.inkSoft)
            Spacer(minLength: 8)
            Text(value).font(.inter(14.5)).foregroundStyle(Color.muted).monospacedDigit()
            if let delta {
                Circle().fill(Color.faint).frame(width: 3, height: 3)
                let flat = abs(delta) < 0.5
                let good = higherIsBetter ? delta > 0 : delta < 0
                HStack(spacing: 4) {
                    if !flat {
                        Image(systemName: delta > 0 ? "arrow.up.right" : "arrow.down.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(good ? Color.goodText : Color.badText)
                    }
                    Text(flat ? "Even" : String(format: "%+.0f%%", delta).replacingOccurrences(of: "-", with: "\u{2212}"))
                        .font(.inter(14.5)).foregroundStyle(Color.inkSoft).monospacedDigit()
                }
                .frame(minWidth: 58, alignment: .trailing)
            }
        }
        .frame(minHeight: 30)
        .accessibilityElement(children: .combine)
    }
}
