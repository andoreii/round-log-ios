import SwiftData
import SwiftUI

struct TrendDetailView: View {
    let widget: TrendWidget
    @Environment(Router.self) private var router
    @Query(sort: \Round.date) private var allRounds: [Round]

    var body: some View {
        let data = TrendData(rounds: TrendData.scope(allRounds, router.trendsFilter))
        ScrollView {
            VStack(spacing: 12) {
                sections(data)
                RoundList(widget: widget, data: data)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .tabBarClearance()
        .background(Color.bg.ignoresSafeArea())
        .navigationTitle(widget.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                FilterToolbarButton(active: router.trendsFilter.isActive) { router.sheet = .trendsFilter }
            }
        }
        .modifier(ZoomDestination(id: widget, namespace: router.trendsZoom))
    }

    @ViewBuilder private func sections(_ d: TrendData) -> some View {
        switch widget {
        case .scoring:
            MetricCard(title: "Average score", points: d.score, lowerIsBetter: true, isPct: false,
                       empty: "Finish an 18-hole round to see your scoring.")
            WidgetCard(title: "How holes finish", subtitle: "Every hole in these rounds", opens: false) {
                ShareBreakdown(parts: d.fiveWay)
            }
            WidgetCard(title: "By par", subtitle: "Average strokes over par per hole", opens: false) {
                ParBars(rows: d.byPar)
            }

        case .putting:
            MetricCard(title: "Putts per round", points: d.putts, lowerIsBetter: true, isPct: false,
                       empty: "Play an 18-hole Deep round to see putting.")
            WidgetCard(title: "Putts per hole", subtitle: "Every putted hole in Deep rounds", opens: false) {
                ShareBreakdown(parts: d.puttParts)
                Hairline().padding(.vertical, 16)
                HStack(alignment: .firstTextBaseline) {
                    HeroNumber(value: "\(Int((d.twoPuttShare * 100).rounded()))", unit: "%", size: 24)
                    Text("two putts or fewer").font(.inter(13)).foregroundStyle(Color.muted)
                }
                TickMeter(share: d.twoPuttShare).frame(height: 26).padding(.top, 10)
                StatLine(lead: String(format: "%.1f", d.threePuttsPerRound), rest: " three-putts a round.").padding(.top, 14)
            }

        case .greens:
            MetricCard(title: "Greens in regulation", points: d.gir, lowerIsBetter: false, isPct: true,
                       empty: "Play a Deep round to see greens.")
            WidgetCard(title: "Where approaches finish", subtitle: "Each dot is an approach; around the green, misses by direction", opens: false) {
                GreensView(data: GreensData(shots: d.approaches), girPct: Int(TrendData.mean(d.gir).rounded()))
            }
            MissesCard(data: d)

        case .fairways:
            MetricCard(title: "Fairways hit", points: d.fir, lowerIsBetter: false, isPct: true,
                       empty: "Play a Deep round to see fairways.")
            WidgetCard(title: "Tee shots", subtitle: "Where drives finish on par 4s and 5s", opens: false) {
                FairwayFan(data: FanData(shots: d.teeShots))
            }
            WidgetCard(title: "Left and right", subtitle: "Out of bounds counts with its side", opens: false) {
                SideSplit(fan: FanData(shots: d.teeShots))
                let f = FanData(shots: d.teeShots)
                StatLine(lead: f.leftAll == f.rightAll ? "even" : f.leftAll > f.rightAll ? "left" : "right",
                         pre: f.leftAll == f.rightAll ? "Your misses are " : "You miss ",
                         rest: f.leftAll == f.rightAll ? " left and right." : " more often.")
                    .padding(.top, 16)
            }

        case .holeResults:
            let mix = d.holeMix
            WidgetCard(title: "Hole results", subtitle: "Every hole in these rounds, newer rounds against older", opens: false) {
                if mix.total == 0 {
                    EmptyNote("Log a round to see how your holes finish.")
                } else {
                    BubbleChart(data: mix.bubbles).frame(height: 236)
                    VStack(spacing: 4) {
                        ForEach(mix.rows, id: \.name) { r in
                            BubbleLegendRow(hue: r.hue, name: r.name, value: Fmt.plural(r.count, "hole"), delta: r.delta, higherIsBetter: r.higherIsBetter)
                        }
                    }
                    .padding(.top, 16)
                }
            }
            WidgetCard(title: "How holes finish", subtitle: "Birdies to triples", opens: false) {
                ShareBreakdown(parts: d.fiveWay)
            }
            WidgetCard(title: "By par", subtitle: "Average strokes over par per hole", opens: false) {
                ParBars(rows: d.byPar)
            }

        case .droppedShots:
            let bars = Array(d.droppedBars.suffix(10))
            WidgetCard(title: "Dropped shots", subtitle: "Holes over par, last \(Fmt.plural(max(1, bars.count), "full round"))", opens: false) {
                if bars.isEmpty {
                    EmptyNote("Finish an 18-hole round to see where shots go.")
                } else {
                    SwatchLegend(items: TrendData.droppedKinds.map { ($0.0, $0.1.base) })
                    StackedBars(bars: bars, colors: TrendData.droppedKinds.map(\.1.base), capacity: 18, barWidth: 22)
                        .frame(height: 240)
                        .padding(.top, 16)
                }
            }
            WidgetCard(title: "Per round", subtitle: "Average across these rounds", opens: false) {
                DroppedAverages(bars: d.droppedBars)
            }
            WidgetCard(title: "By par", subtitle: "Average strokes over par per hole", opens: false) {
                ParBars(rows: d.byPar)
            }
        }
    }
}

private struct MetricCard: View {
    let title: String
    let points: [TrendPoint]
    let lowerIsBetter: Bool
    let isPct: Bool
    let empty: String

    var body: some View {
        WidgetCard(title: title, subtitle: points.isEmpty ? nil : "Average of \(Fmt.plural(points.count, "round"))", opens: false) {
            if points.isEmpty {
                EmptyNote(empty)
            } else {
                let tr = Trend(points: points, lowerIsBetter: lowerIsBetter, unit: isPct ? "%" : "", dp: isPct ? 0 : 1)
                let m = TrendData.mean(points)
                HStack(alignment: .center) {
                    HeroNumber(value: isPct ? "\(Int(m.rounded()))" : String(format: "%.1f", m), unit: isPct ? "%" : nil, size: 40)
                    Spacer(minLength: 8)
                    TrendPill(trend: tr)
                }
                DotMatrix(points: points, rows: 15, tint: tr.flat ? Color.inkSoft : tr.improving ? Viz.mint.base : Viz.coral.base, interactive: true, animateIn: true)
                    .frame(height: 236)
                    .padding(.top, 10)
                Text("Drag across the chart to read each round.")
                    .font(.inter(12)).foregroundStyle(Color.muted)
                    .padding(.top, 10)
            }
        }
    }
}

private struct StatLine: View {
    let lead: String
    var pre: String = ""
    let rest: String
    var body: some View {
        (Text(pre) + Text(lead).font(.inter(14, .medium)).foregroundStyle(Color.ink) + Text(rest))
            .font(.inter(14)).foregroundStyle(Color.muted)
    }
}

private struct ParBars: View {
    let rows: [(par: Int, over: Double, holes: Int)]
    var body: some View {
        let top = max(1, rows.map(\.over).max() ?? 1)
        VStack(spacing: 14) {
            ForEach(rows, id: \.par) { r in
                HStack(spacing: 12) {
                    Text("Par \(r.par)").font(.inter(14)).foregroundStyle(Color.inkSoft).frame(width: 46, alignment: .leading)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Viz.track)
                            Capsule().fill(Viz.sky.base).frame(width: max(8, g.size.width * CGFloat(max(0, r.over) / top)))
                        }
                    }
                    .frame(height: 10)
                    Text(r.holes == 0 ? "–" : String(format: "%+.2f", r.over))
                        .font(.inter(14, .medium)).foregroundStyle(Color.ink).monospacedDigit()
                        .frame(width: 52, alignment: .trailing)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Par \(r.par)")
                .accessibilityValue(r.holes == 0 ? "No holes yet" : String(format: "%.2f over par on average, %d holes", r.over, r.holes))
            }
        }
    }
}

private struct MissesCard: View {
    let data: TrendData
    var body: some View {
        let counts = data.missCounts
        let total = counts.reduce(0, +)
        WidgetCard(title: "Misses by side", subtitle: "Approaches that missed the green", opens: false) {
            if total == 0 {
                EmptyNote("No missed greens yet.")
            } else {
                BubbleChart(data: data.missBubbles).frame(height: 210)
                VStack(spacing: 4) {
                    ForEach(Array(TrendData.missKinds.enumerated()), id: \.offset) { k, kind in
                        BubbleLegendRow(hue: kind.1, name: kind.0, value: Fmt.plural(counts[k], "miss", "misses"), delta: nil, higherIsBetter: false)
                    }
                }
                .padding(.top, 16)
                StatLine(lead: GreensData(shots: data.approaches).bias, pre: "Most misses come up ", rest: ".").padding(.top, 10)
            }
        }
    }
}

private struct DroppedAverages: View {
    let bars: [StackedBars.Bar]
    var body: some View {
        if bars.isEmpty {
            EmptyNote("Finish an 18-hole round to see averages.")
        } else {
            VStack(spacing: 4) {
                ForEach(Array(TrendData.droppedKinds.enumerated()), id: \.offset) { k, kind in
                    let avg = Double(bars.map { $0.parts[k] }.reduce(0, +)) / Double(bars.count)
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(kind.1.base).frame(width: 10, height: 10)
                        Text(kind.0 == "Triple+" ? "Triples or worse" : kind.0 + "s").font(.inter(14.5)).foregroundStyle(Color.inkSoft)
                        Spacer()
                        (Text(String(format: "%.1f", avg)).font(.inter(14.5, .medium)).foregroundStyle(Color.ink)
                            + Text(" a round").font(.inter(14.5)).foregroundStyle(Color.muted))
                            .monospacedDigit()
                    }
                    .frame(minHeight: 30)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

private struct RoundList: View {
    let widget: TrendWidget
    let data: TrendData
    @Environment(Router.self) private var router

    var body: some View {
        let rows: [(Round, String, String)] = data.stats.reversed().compactMap { r, s in
            value(r, s).map { (r, $0.0, $0.1) }
        }
        if !rows.isEmpty {
            WidgetCard(title: "Round by round", subtitle: "Newest first", opens: false) {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { k, row in
                        if k > 0 { Hairline() }
                        Button { router.push(.detail(row.0)) } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.0.course?.name ?? "Round").font(.inter(15, .medium)).foregroundStyle(Color.ink)
                                    Text("\(Fmt.sentenceDate.string(from: row.0.date)) · \(row.0.mode.title)")
                                        .font(.inter(12)).foregroundStyle(Color.muted)
                                }
                                Spacer(minLength: 8)
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(row.1).font(.inter(15, .medium)).foregroundStyle(Color.ink).monospacedDigit()
                                    Text(row.2).font(.inter(12)).foregroundStyle(Color.muted)
                                }
                                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.faint)
                            }
                            .padding(.vertical, 11)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressScaleStyle(scale: 0.985))
                    }
                }
                .padding(.top, -6)
                .padding(.bottom, -8)
            }
        }
    }

    private func value(_ r: Round, _ s: RoundStats) -> (String, String)? {
        switch widget {
        case .scoring:
            guard s.isComplete else { return nil }
            return ("\(s.score)", "\(Fmt.toPar(s.toPar)) · \(s.isFull18 ? "18 holes" : "9 holes")")
        case .putting:
            guard r.mode == .deep, let p = s.putts else { return nil }
            return ("\(p) putts", Fmt.plural(s.threePutts, "three-putt"))
        case .greens:
            guard r.mode == .deep, let pct = s.girPct else { return nil }
            return ("\(s.gir) of \(s.girHoles.count)", "\(Int(pct.rounded()))% greens")
        case .fairways:
            guard r.mode == .deep, let pct = s.firPct else { return nil }
            return ("\(s.firHit) of \(s.teeHoles.count)", "\(Int(pct.rounded()))% fairways")
        case .holeResults:
            guard s.isComplete else { return nil }
            let d = s.distribution
            return ("\(d[0] + d[1]) of \(s.playedIdx.count)", "par or better")
        case .droppedShots:
            guard s.isComplete else { return nil }
            let d = s.distribution
            return ("\(d[2] + d[3] + d[4]) over par", "\(d[3] + d[4]) double or worse")
        }
    }
}

extension TrendData {
    var puttParts: [ShareBreakdown.Part] {
        let p = deep.flatMap { s in s.puttHoles.compactMap { s.entry($0).putts } }
        return [
            .init(name: "One putt", count: p.filter { $0 <= 1 }.count, hue: Viz.mint),
            .init(name: "Two putts", count: p.filter { $0 == 2 }.count, hue: Viz.sky),
            .init(name: "Three+", count: p.filter { $0 >= 3 }.count, hue: Viz.coral)
        ]
    }

    var threePuttsPerRound: Double {
        let rs = deep.filter { $0.putts != nil && $0.isFull18 }
        return rs.isEmpty ? 0 : Double(rs.map(\.threePutts).reduce(0, +)) / Double(rs.count)
    }
}
