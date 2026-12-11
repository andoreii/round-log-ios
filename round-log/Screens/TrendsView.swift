import SwiftData
import SwiftUI

enum TrendWidget: String, Hashable, CaseIterable {
    case scoring, putting, greens, holeResults, fairways, droppedShots

    var title: String {
        switch self {
        case .scoring: "Scoring"
        case .putting: "Putting"
        case .greens: "Greens"
        case .holeResults: "Hole results"
        case .fairways: "Fairways"
        case .droppedShots: "Dropped shots"
        }
    }
}

struct TrendsView: View {
    @Environment(Router.self) private var router
    @Query(sort: \Round.date) private var allRounds: [Round]
    @Namespace private var zoom

    var body: some View {
        let data = TrendData(rounds: TrendData.scope(allRounds, router.trendsFilter))
        ScrollView {
            VStack(spacing: 12) {
                tile(.scoring) { ScoringWidget(data: data) }
                HStack(alignment: .top, spacing: 12) {
                    tile(.putting) { PuttingWidget(data: data) }
                    tile(.greens) { GreensWidget(data: data) }
                }
                .fixedSize(horizontal: false, vertical: true)
                tile(.holeResults) { HoleResultsWidget(data: data) }
                tile(.fairways) { FairwaysWidget(data: data) }
                tile(.droppedShots) { DroppedShotsWidget(data: data) }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .tabBarClearance()
        .background(Color.bg.ignoresSafeArea())
        .navigationTitle("Trends")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                FilterToolbarButton(active: router.trendsFilter.isActive) { router.sheet = .trendsFilter }
            }
        }
        .onAppear { router.trendsZoom = zoom }
    }

    private func tile<C: View>(_ w: TrendWidget, @ViewBuilder _ content: () -> C) -> some View {
        Button { router.push(.trend(w)) } label: { content() }
            .buttonStyle(PressScaleStyle(scale: 0.98))
            .modifier(ZoomSource(id: w, namespace: zoom))
            .accessibilityHint("Opens \(w.title.lowercased()) in detail")
    }
}

struct ZoomSource<ID: Hashable>: ViewModifier {
    let id: ID
    let namespace: Namespace.ID
    var radius: CGFloat = Viz.cardRadius
    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.matchedTransitionSource(id: id, in: namespace) { $0.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)) }
        } else {
            content
        }
    }
}

struct ZoomDestination<ID: Hashable>: ViewModifier {
    let id: ID
    let namespace: Namespace.ID?
    func body(content: Content) -> some View {
        if #available(iOS 18, *), let namespace {
            content.navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            content
        }
    }
}

struct ScoringWidget: View {
    let data: TrendData

    var body: some View {
        let pts = data.score
        WidgetCard(title: "Scoring", subtitle: pts.isEmpty ? "18-hole rounds" : "Average of your last \(Fmt.plural(pts.count, "full round"))") {
            if pts.isEmpty {
                EmptyNote("Finish an 18-hole round to see your scoring.")
            } else {
                let tr = Trend(points: pts, lowerIsBetter: true, unit: "", dp: 1)
                HStack(alignment: .lastTextBaseline) {
                    HeroNumber(value: String(format: "%.1f", TrendData.mean(pts)))
                    Spacer(minLength: 8)
                    DeltaLine(trend: tr)
                }
                DotMatrix(points: pts, rows: 11, tint: Viz.mint.base, animateIn: true)
                    .frame(height: 168)
                    .padding(.top, 6)
            }
        }
    }
}

struct PuttingWidget: View {
    let data: TrendData

    var body: some View {
        let pts = data.putts
        WidgetCard(title: "Putting", subtitle: "Putts per round", divider: false) {
            if pts.isEmpty {
                EmptyNote("Play a Deep round to see putting.")
            } else {
                let share = data.twoPuttShare
                HeroNumber(value: String(format: "%.1f", TrendData.mean(pts)))
                DeltaLine(trend: Trend(points: pts, lowerIsBetter: true, unit: "", dp: 1), compact: true).padding(.top, 2)
                Spacer(minLength: 16)
                TickMeter(share: share).frame(height: 24)
                Text("\(Int((share * 100).rounded()))% two putts or fewer")
                    .font(.inter(11.5)).foregroundStyle(Color.muted)
                    .lineLimit(1).minimumScaleFactor(0.85)
                    .padding(.top, 8)
            }
        }
    }
}

struct GreensWidget: View {
    let data: TrendData

    var body: some View {
        let pts = data.gir
        WidgetCard(title: "Greens", subtitle: "In regulation", divider: false) {
            if pts.isEmpty {
                EmptyNote("Play a Deep round to see greens.")
            } else {
                HeroNumber(value: "\(Int(TrendData.mean(pts).rounded()))", unit: "%")
                DeltaLine(trend: Trend(points: pts, lowerIsBetter: false, unit: "%", dp: 0), compact: true).padding(.top, 2)
                Spacer(minLength: 10)
                BubbleChart(data: data.missBubbles, label: .name).frame(height: 84)
                Text("Misses, by side").font(.inter(11.5)).foregroundStyle(Color.muted).padding(.top, 6)
            }
        }
    }
}

struct HoleResultsWidget: View {
    let data: TrendData

    var body: some View {
        let mix = data.holeMix
        WidgetCard(title: "Hole results", subtitle: "Every hole in these rounds") {
            if mix.total == 0 {
                EmptyNote("Log a round to see how your holes finish.")
            } else {
                BubbleChart(data: mix.bubbles).frame(height: 188)
                VStack(spacing: 4) {
                    ForEach(mix.rows, id: \.name) { r in
                        BubbleLegendRow(hue: r.hue, name: r.name, value: Fmt.plural(r.count, "hole"), delta: r.delta, higherIsBetter: r.higherIsBetter)
                    }
                }
                .padding(.top, 16)
            }
        }
    }
}

struct FairwaysWidget: View {
    let data: TrendData

    var body: some View {
        let pts = data.fir
        let f = FanData(shots: data.teeShots)
        WidgetCard(title: "Fairways", subtitle: "Tee shots on par 4s and 5s") {
            if pts.isEmpty {
                EmptyNote("Play a Deep round to see fairways.")
            } else {
                HStack(alignment: .lastTextBaseline) {
                    HeroNumber(value: "\(Int(TrendData.mean(pts).rounded()))", unit: "%")
                    Spacer(minLength: 8)
                    DeltaLine(trend: Trend(points: pts, lowerIsBetter: false, unit: "%", dp: 0))
                }
                SideSplit(fan: f).padding(.top, 14)
            }
        }
    }
}

struct SideSplit: View {
    let fan: FanData

    var body: some View {
        let parts: [(String, Int, VizHue)] = [("Left", fan.leftAll, Viz.indigo), ("Fairway", fan.fir, Viz.teal), ("Right", fan.rightAll, Viz.apricot)]
        let n = max(1, fan.total)
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 0) {
                ForEach(Array(parts.enumerated()), id: \.offset) { k, p in
                    HStack(spacing: 6) {
                        Circle().fill(p.2.base).frame(width: 8, height: 8)
                        (Text("\(Int((Double(p.1) / Double(n) * 100).rounded()))%").foregroundStyle(Color.ink).font(.inter(13, .medium))
                            + Text(" \(p.0)").foregroundStyle(Color.muted).font(.inter(13)))
                    }
                    .frame(maxWidth: .infinity, alignment: k == 0 ? .leading : k == 2 ? .trailing : .center)
                }
            }
            SegmentBar(parts: parts.map { (Double($0.1), $0.2.base) })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(parts.map { "\($0.0) \(Int((Double($0.1) / Double(n) * 100).rounded())) percent" }.joined(separator: ", "))
    }
}

struct DroppedShotsWidget: View {
    let data: TrendData

    var body: some View {
        let bars = Array(data.droppedBars.suffix(7))
        WidgetCard(title: "Dropped shots", subtitle: "Holes over par, last \(Fmt.plural(max(bars.count, 1), "full round"))") {
            if bars.isEmpty {
                EmptyNote("Finish an 18-hole round to see where shots go.")
            } else {
                SwatchLegend(items: TrendData.droppedKinds.map { ($0.0, $0.1.base) })
                StackedBars(bars: bars, colors: TrendData.droppedKinds.map(\.1.base), capacity: 18)
                    .frame(height: 196)
                    .padding(.top, 16)
            }
        }
    }
}

struct TrendPoint: Identifiable {
    let id: Int
    let value: Double
    let date: Date
    let tip: String
}

struct TrendData {
    let rounds: [Round]
    let score: [TrendPoint]
    let putts: [TrendPoint]
    let fir: [TrendPoint]
    let gir: [TrendPoint]
    let stats: [(Round, RoundStats)]

    static func scope(_ all: [Round], _ f: TrendsFilter) -> [Round] {
        Array(all.filter { f.course == nil || $0.course?.persistentModelID == f.course }.suffix(f.count))
    }

    static func mean(_ pts: [TrendPoint]) -> Double {
        pts.isEmpty ? 0 : pts.map(\.value).reduce(0, +) / Double(pts.count)
    }

    init(rounds: [Round]) {
        self.rounds = rounds
        let st = rounds.map { ($0, $0.stats) }
        stats = st
        func pts(_ f: (Round, RoundStats) -> (Double, String)?) -> [TrendPoint] {
            var out: [TrendPoint] = []
            for (r, s) in st { if let (v, t) = f(r, s) { out.append(TrendPoint(id: out.count, value: v, date: r.date, tip: t)) } }
            return out
        }
        score = pts { r, s in s.isFull18 && s.isComplete ? (Double(s.score), "\(s.score) · \(r.course?.name ?? "")") : nil }
        putts = pts { r, s in r.mode == .deep && s.isFull18 && s.isComplete ? s.putts.map { (Double($0), "\($0) putts") } : nil }
        fir = pts { r, s in r.mode == .deep ? s.firPct.map { ($0, "\(s.firHit) of \(s.teeHoles.count) fairways") } : nil }
        gir = pts { r, s in r.mode == .deep ? s.girPct.map { ($0, "\(s.gir) of \(s.girHoles.count) greens") } : nil }
    }

    var deep: [RoundStats] { stats.filter { $0.0.mode == .deep }.map(\.1) }
    var full: [(Round, RoundStats)] { stats.filter { $0.1.isFull18 && $0.1.isComplete } }

    var teeShots: [ShotResult] { deep.flatMap { s in s.teeHoles.compactMap { s.entry($0).tee } } }
    var approaches: [ShotResult] { deep.flatMap { s in s.playedIdx.compactMap { s.entry($0).approach } } }

    var twoPuttShare: Double {
        let p = deep.flatMap { s in s.puttHoles.compactMap { s.entry($0).putts } }
        return p.isEmpty ? 0 : Double(p.filter { $0 <= 2 }.count) / Double(p.count)
    }

    var girPct: Int {
        let n = deep.map { $0.girHoles.count }.reduce(0, +)
        return n == 0 ? 0 : Int((Double(deep.map(\.gir).reduce(0, +)) / Double(n) * 100).rounded())
    }

    static let missKinds: [(String, VizHue)] = [("Short", Viz.sky), ("Long", Viz.indigo), ("Left", Viz.butter), ("Right", Viz.peach)]

    var missCounts: [Int] {
        let m = GreensData(shots: approaches).miss
        return [m[3] + m[4] + m[5], m[7] + m[0] + m[1], m[6], m[2]]
    }

    var missBubbles: [BubbleDatum] {
        let c = missCounts
        let n = Double(max(1, c.reduce(0, +)))
        return c.enumerated().map { BubbleDatum(id: $0.offset, name: Self.missKinds[$0.offset].0, share: Double($0.element) / n, hue: Self.missKinds[$0.offset].1) }
    }

    struct Mix {
        struct Row { let name: String; let count: Int; let hue: VizHue; let delta: Double?; let higherIsBetter: Bool }
        let rows: [Row]
        let total: Int
        var bubbles: [BubbleDatum] {
            rows.enumerated().map { BubbleDatum(id: $0.offset, name: $0.element.name, share: Double($0.element.count) / Double(max(1, total)), hue: $0.element.hue) }
        }
    }

    var holeMix: Mix {
        func three(_ s: [RoundStats]) -> [Int] {
            s.reduce(into: [0, 0, 0]) { acc, st in
                let d = st.distribution
                acc[0] += d[0] + d[1]; acc[1] += d[2]; acc[2] += d[3] + d[4]
            }
        }
        func shares(_ x: [Int]) -> [Double] {
            let t = Double(max(1, x.reduce(0, +)))
            return x.map { Double($0) / t * 100 }
        }
        let all = stats.map(\.1)
        let c = three(all)
        let h = all.count / 2
        let deltas: [Double]? = h == 0 ? nil : zip(shares(three(Array(all.suffix(from: h)))), shares(three(Array(all.prefix(h))))).map { $0 - $1 }
        let names = ["Par or better", "Bogey", "Double or worse"]
        let hues = [Viz.mint, Viz.butter, Viz.peach]
        let rows = (0..<3).map { k in
            Mix.Row(name: names[k], count: c[k], hue: hues[k], delta: deltas?[k], higherIsBetter: k == 0)
        }
        return Mix(rows: rows, total: c.reduce(0, +))
    }

    var fiveWay: [ShareBreakdown.Part] {
        let tot = stats.map(\.1).reduce(into: [0, 0, 0, 0, 0]) { acc, s in for (k, v) in s.distribution.enumerated() { acc[k] += v } }
        let names = ["Birdie+", "Par", "Bogey", "Double", "Triple+"]
        let hues = [Viz.teal, Viz.mint, Viz.butter, Viz.peach, Viz.coral]
        return (0..<5).map { ShareBreakdown.Part(name: names[$0], count: tot[$0], hue: hues[$0]) }
    }

    static let droppedKinds: [(String, VizHue)] = [("Bogey", Viz.sky), ("Double", Viz.apricot), ("Triple+", Viz.coral)]

    var droppedBars: [StackedBars.Bar] {
        full.enumerated().map { k, rs in
            let d = rs.1.distribution
            return StackedBars.Bar(id: k, label: Fmt.shortDate.string(from: rs.0.date), parts: [d[2], d[3], d[4]])
        }
    }

    var byPar: [(par: Int, over: Double, holes: Int)] {
        [3, 4, 5].map { p in
            var over = 0, n = 0
            for s in stats.map(\.1) {
                for i in s.playedIdx where s.par(i) == p {
                    over += (s.entry(i).strokes ?? 0) - p
                    n += 1
                }
            }
            return (p, n == 0 ? 0 : Double(over) / Double(n), n)
        }
    }
}

struct Trend {
    let delta: Double
    let improving: Bool
    let flat: Bool
    let unit: String
    let dp: Int

    init(points: [TrendPoint], lowerIsBetter: Bool, unit: String, dp: Int) {
        let v = points.map(\.value)
        let h = v.count / 2
        let a = Array(v.prefix(h)), b = Array(v.suffix(from: h))
        func mean(_ x: [Double]) -> Double { x.isEmpty ? 0 : x.reduce(0, +) / Double(x.count) }
        let d = a.isEmpty ? 0 : mean(b) - mean(a)
        delta = d
        flat = abs(d) < (dp == 0 ? 0.5 : 0.05)
        improving = lowerIsBetter ? d < 0 : d > 0
        self.unit = unit; self.dp = dp
    }

    var color: Color { flat ? Color.label : improving ? .good : .bad }
    var amount: String { String(format: "%.\(dp)f", abs(delta)) + unit }
    var spoken: String { flat ? "No change on earlier rounds" : "\(improving ? "Improving" : "Declining") by \(amount) on earlier rounds" }
}

struct TrendPill: View {
    let trend: Trend
    var body: some View {
        HStack(spacing: 4) {
            if !trend.flat {
                Image(systemName: trend.delta > 0 ? "arrow.up.right" : "arrow.down.right").font(.system(size: 11, weight: .bold))
            }
            Text(trend.flat ? "Even" : trend.amount)
                .font(.inter(13, .medium))
        }
        .foregroundStyle(trend.flat ? Color.label : trend.improving ? Color.goodText : Color.badText)
        .padding(.horizontal, 10).frame(height: 28)
        .background(Capsule().fill(trend.flat ? Color.black.opacity(0.06) : trend.improving ? Color.goodPill : Color.badPill))
        .accessibilityLabel(trend.spoken)
    }
}

struct PinAt: ViewModifier {
    let point: CGPoint
    let anchor: UnitPoint
    func body(content: Content) -> some View {
        content.alignmentGuide(.leading) { d in d.width * anchor.x - point.x }
            .alignmentGuide(.top) { d in d.height * anchor.y - point.y }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct FanData {
    var obL = 0, left = 0, fir = 0, right = 0, obR = 0
    var bunker = 0, hazard = 0, ob = 0
    var total: Int { obL + left + fir + right + obR }
    var leftAll: Int { obL + left }
    var rightAll: Int { obR + right }

    init(shots: [ShotResult]) {
        for s in shots {
            switch s.penalty {
            case .ob: ob += 1
            case .hazard: hazard += 1
            case .bunker: bunker += 1
            case nil: break
            }
            if s.penalty == .ob {
                if s.x < 0 { obL += 1 } else { obR += 1 }
            } else if s.x < -0.3 { left += 1 } else if s.x > 0.3 { right += 1 } else { fir += 1 }
        }
    }
}

struct FairwayFan: View {
    let data: FanData

    var body: some View {
        let cx: CGFloat = 161, cy: CGFloat = 240, rmin: CGFloat = 62, rmax: CGFloat = 176
        let vals = [data.obL, data.left, data.fir, data.right, data.obR]
        let maxV = max(1, vals.max() ?? 1)
        let tot = max(1, data.total)
        let petals: [(String, Double, Double, Color, Color)] = [
            ("OUT LEFT", -66, -46, .outOfBounds, .outOfBounds),
            ("LEFT", -43, -16, Color(hex: 0xC9C9C5), .label),
            ("FAIRWAY", -13, 13, .good, .label),
            ("RIGHT", 16, 43, Color(hex: 0xC9C9C5), .label),
            ("OUT RIGHT", 46, 66, .outOfBounds, .outOfBounds)
        ]
        func pol(_ r: CGFloat, _ deg: Double) -> CGPoint {
            let a = deg * .pi / 180
            return CGPoint(x: cx + r * CGFloat(sin(a)), y: cy - r * CGFloat(cos(a)))
        }
        func radius(_ k: Int) -> CGFloat { rmin + (rmax - rmin) * CGFloat(sqrt(Double(vals[k]) / Double(maxV))) }

        return VStack(spacing: 16) {
            GeometryReader { g in
                let sx = g.size.width / 322
                ZStack(alignment: .topLeading) {
                    Canvas { ctx, _ in
                        ctx.scaleBy(x: sx, y: sx)
                        for r in [90.0, 140.0, 190.0] {
                            var p = Path()
                            p.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: .degrees(-70 - 90), endAngle: .degrees(70 - 90), clockwise: false)
                            ctx.stroke(p, with: .color(Color(hex: 0xDCDCD9)), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                        }
                        for (k, pt) in petals.enumerated() {
                            var p = Path()
                            p.move(to: CGPoint(x: cx, y: cy))
                            p.addArc(center: CGPoint(x: cx, y: cy), radius: radius(k), startAngle: .degrees(pt.1 - 90), endAngle: .degrees(pt.2 - 90), clockwise: false)
                            p.closeSubpath()
                            ctx.fill(p, with: .color(pt.3))
                        }
                        ctx.fill(Path(ellipseIn: CGRect(x: cx - 6, y: cy - 6, width: 12, height: 12)), with: .color(Color.ink))
                    }
                    ForEach(0..<5, id: \.self) { k in
                        let pt = petals[k]
                        let mid = (pt.1 + pt.2) / 2
                        let m = pol(radius(k) + 10, mid)
                        let sn = sin(mid * .pi / 180), cs = cos(mid * .pi / 180)
                        VStack(spacing: 2) {
                            Text("\(Int((Double(vals[k]) / Double(tot) * 100).rounded()))%").font(.inter(20, .semibold)).tracking(-0.6).foregroundStyle(Color.ink)
                            Text(pt.0).font(.mono(9.5)).tracking(1.2).foregroundStyle(pt.4)
                        }
                        .fixedSize()
                        .modifier(PinAt(point: CGPoint(x: m.x * sx, y: m.y * sx), anchor: UnitPoint(x: 0.5 - 0.5 * sn, y: 0.5 + 0.5 * cs)))
                    }
                }
            }
            .aspectRatio(322 / 252, contentMode: .fit)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tee shots: fairway \(pct(data.fir)), left \(pct(data.left)), right \(pct(data.right)), out left \(pct(data.obL)), out right \(pct(data.obR))")

            HStack(spacing: 0) {
                ForEach(Array([("Bunker", data.bunker, Color.bunker), ("Hazard", data.hazard, Color.hazard), ("OB", data.ob, Color.outOfBounds)].enumerated()), id: \.offset) { i, t in
                    VStack(spacing: 4) {
                        HStack(spacing: 6) {
                            Circle().fill(t.2).frame(width: 8, height: 8)
                            Text(t.0).font(.inter(12)).foregroundStyle(Color.muted)
                        }
                        Text("\(t.1)").font(.inter(18, .medium)).tracking(-0.3).foregroundStyle(Color.ink)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)
                    .overlay(alignment: .leading) { if i > 0 { Color.black.opacity(0.1).frame(width: 1) } }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func pct(_ v: Int) -> String { "\(Int((Double(v) / Double(max(1, data.total)) * 100).rounded())) percent" }
}

struct GreensData {
    struct Dot { let r: CGFloat; let deg: Double; let onGreen: Bool }
    var dots: [Dot] = []
    var miss = Array(repeating: 0, count: 8)
    var total = 0

    init(shots: [ShotResult]) {
        total = shots.count
        for s in shots {
            let px = s.x * 175, py = s.y * 165
            let d = hypot(px, py)
            var deg = atan2(px, py) * 180 / .pi
            if deg < 0 { deg += 360 }
            if s.label == "Green" {
                dots.append(Dot(r: CGFloat(d) * 56 / 68, deg: deg, onGreen: true))
            } else {
                let k = Int((deg / 45).rounded()) % 8
                miss[k] += 1
                dots.append(Dot(r: 84 + CGFloat(min(1, max(0, (d - 68) / 110))) * 30, deg: deg, onGreen: false))
            }
        }
    }

    var bias: String {
        let short = miss[3] + miss[4] + miss[5], long = miss[7] + miss[0] + miss[1]
        let left = miss[5] + miss[6] + miss[7], right = miss[1] + miss[2] + miss[3]
        return [("short", short), ("long", long), ("left", left), ("right", right)].max { $0.1 < $1.1 }?.0 ?? "short"
    }
}

struct GreensView: View {
    let data: GreensData
    let girPct: Int

    var body: some View {
        GeometryReader { g in
            let s = g.size.width / 322
            let gx: CGFloat = 161 * s, gy: CGFloat = 150 * s
            let pol = { (r: CGFloat, deg: Double) -> CGPoint in
                let a = deg * .pi / 180
                return CGPoint(x: gx + r * s * CGFloat(sin(a)), y: gy - r * s * CGFloat(cos(a)))
            }
            let mx = data.miss.max() ?? 0
            ZStack(alignment: .topLeading) {
                Circle().fill(Color.greenSurface)
                    .overlay(Circle().stroke(Color.greenRing, lineWidth: 10 * s).padding(-5 * s))
                    .frame(width: 132 * s, height: 132 * s)
                    .position(x: gx, y: gy)
                Canvas { ctx, _ in
                    for d in data.dots {
                        let p = pol(d.r, d.deg)
                        ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)),
                                 with: .color(d.onGreen ? Color(hex: 0x2E6B2A).opacity(0.5) : Color(hex: 0x3A3A38).opacity(0.45)))
                    }
                }
                VStack(spacing: 0) {
                    Text("\(girPct)%").font(.inter(22, .semibold)).tracking(-0.6).foregroundStyle(Color.greenInk)
                    Text("GIR").font(.mono(9)).tracking(1.1).foregroundStyle(Color(hex: 0x3F6130))
                }
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.75)))
                .fixedSize()
                .position(x: gx, y: gy)
                ForEach(0..<8, id: \.self) { k in
                    let p = pol(140, Double(k) * 45)
                    Text("\(data.total == 0 ? 0 : Int((Double(data.miss[k]) / Double(data.total) * 100).rounded()))%")
                        .font(.inter(14, .semibold))
                        .foregroundStyle(data.miss[k] == mx && mx > 0 ? Color.accentText : Color.inkSoft)
                        .fixedSize()
                        .position(p)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Approach accuracy. \(girPct) percent greens in regulation. Most misses \(data.bias).")
    }
}

struct TrendsFilterSheet: View {
    @Environment(Router.self) private var router
    @Query(sort: \Course.order) private var courses: [Course]

    var body: some View {
        @Bindable var router = router
        SheetChrome(title: "Filter", trailing: AnyView(
            MonoButton(title: "RESET", color: router.trendsFilter.isActive ? .ink : .faint2) { router.trendsFilter = TrendsFilter() }
        )) {
            VStack(alignment: .leading, spacing: 0) {
                MonoLabel("ROUNDS").padding(.top, -8).padding(.bottom, 10)
                GlassSegmented(options: [(5, "Last 5"), (10, "Last 10"), (20, "Last 20")], selection: $router.trendsFilter.count)
                MonoLabel("COURSE").padding(.top, 22).padding(.bottom, 4)
                CourseChecklist(courses: courses, selection: $router.trendsFilter.course)
            }
            .padding(.horizontal, 24).padding(.bottom, 20)
        }
    }
}
