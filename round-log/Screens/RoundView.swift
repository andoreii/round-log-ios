import SwiftData
import SwiftUI

enum RoundSheet: Identifiable {
    case tee, approach, yards, penalties, scorecard, edit
    var id: Self { self }
}

enum RoundOutcome { case saved, paused, discarded }

struct RoundView: View {
    @Bindable var draft: RoundDraft
    let finish: (RoundOutcome) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(SettingsKey.keepAwake) private var keepAwake = true

    @State private var screen: Screen = .hole
    @State private var sheet: RoundSheet?
    @State private var dir: CGFloat = 1
    @State private var saved = false
    @State private var pressed = false
    @State private var stamp = 1.0
    @State private var page: Int?
    @State private var jumping = false

    enum Screen { case hole, summary }

    init(draft: RoundDraft, startOnSummary: Bool = false, finish: @escaping (RoundOutcome) -> Void) {
        self.draft = draft
        self.finish = finish
        _screen = State(initialValue: startOnSummary ? .summary : .hole)
    }

    private var i: Int { draft.hole }
    private var par: Int { draft.par(i) }
    private var entry: HoleEntry {
        get { draft.entries[i] }
        nonmutating set { draft.entries[i] = newValue }
    }
    private var unit: DistanceUnit { .current }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack(alignment: .top) {
                switch screen {
                case .hole: holeScreen.transition(.opacity)
                case .summary:
                    SummaryView(source: .draft(draft), animateIn: true, saved: saved, pressed: pressed,
                                onBack: { go(to: draft.range.lowerBound, jump: true) }, onScorecard: nil, onSave: save)
                        .transition(.opacity.combined(with: .scale(scale: 0.985)))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .background(Color.bg.ignoresSafeArea())
        .bottomSheet(item: $sheet) { s in sheetContent(s) }
        .onChange(of: draft.holesPlayed) { _, _ in resettle() }
        .onChange(of: draft.mode) { _, _ in resettle() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = keepAwake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var topBar: some View {
        ZStack {
            LogoMark(size: 28, progress: stamp)
            HStack(spacing: 10) {
                barButton(.close, label: "Exit round") { exit() }
                    .accessibilityHint("Keeps the round on Home to resume later")
                barButton(.edit, label: "Edit round") { sheet = .edit }
                Spacer(minLength: 0)
                barButton(.scorecard, label: "Scorecard") { sheet = .scorecard }
                let onSummary = screen == .summary
                barButton(onSummary ? .back : .finish, label: onSummary ? "Back to hole \(i + 1)" : "Finish round") {
                    go(to: onSummary ? i : draft.range.upperBound, jump: true)
                }
                .accessibilityHint(onSummary ? "" : "Goes straight to the round summary")
            }
            .padding(.horizontal, 16)
            .disabled(saved)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 44)
        .animation(.easeOut(duration: 0.2), value: screen)
    }

    private func barButton(_ glyph: BarGlyph.Kind, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            BarGlyph(kind: glyph)
                .stroke(Color.ink, style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
                .frame(width: 20, height: 20)
                .id(glyph)
                .transition(.scale(scale: 0.5).combined(with: .opacity))
                .frame(width: glassInset(44), height: glassInset(44))
                .contentShape(Circle())
        }
        .glassCircleButton()
        .accessibilityLabel(label)
    }

    private var holeScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            pager
                .padding(.top, 28)
            nav
                .padding(.horizontal, 22)
                .padding(.top, 10)
                .padding(.bottom, 4)
        }
        .onAppear { if page != draft.hole { page = draft.hole } }
    }

    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 12) {
                ForEach(Array(draft.range), id: \.self) { h in
                    Group {
                        if draft.isZen { zenCard(h) } else { deepCard(h) }
                    }
                    .containerRelativeFrame([.horizontal, .vertical])
                    .allowsHitTesting(h == i)
                    .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                        content
                            .scaleEffect(reduceMotion ? 1 : 1 - abs(phase.value) * 0.06)
                            .opacity(1 - abs(phase.value) * 0.45)
                    }
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        .scrollPosition(id: $page)
        .scrollIndicators(.hidden)
        .onChange(of: page) { old, new in pageChanged(from: old, to: new) }
    }

    private var nav: some View {
        let first = i == draft.range.lowerBound, last = i == draft.range.upperBound - 1
        return HStack {
            navButton("chevron.left", label: "Previous hole") { go(to: i - 1) }
                .disabled(first)
                .opacity(first ? 0.3 : 1)
            Spacer(minLength: 0)
            navButton(last ? "checkmark" : "chevron.right", label: last ? "Finish round" : "Next hole") { go(to: i + 1) }
        }
        .padding(.horizontal, -12)
    }

    private func navButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(Color.label)
                .frame(width: 52, height: 52)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var header: some View {
        Group {
            if draft.isZen { zenHeader } else { deepHeader }
        }
        .padding(.horizontal, 22)
        .padding(.top, 22)
    }

    private var holeNumber: some View {
        Text("\(i + 1)")
            .font(.inter(64, .light)).tracking(-3)
            .foregroundStyle(Color.ink)
            .contentTransition(.numericText(countsDown: dir < 0))
    }

    private var holeAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.86)
    }

    private var zenHeader: some View {
        VStack(spacing: 0) {
            Text(draft.course.name.uppercased())
                .font(.mono(11)).tracking(1.4).foregroundStyle(Color.label)
                .lineLimit(1)
            Button { sheet = .scorecard } label: { holeNumber }
                .buttonStyle(.plain)
                .accessibilityLabel("Hole \(i + 1), open scorecard")
            monoStat("PAR ", "\(par)")
                .font(.mono(11)).tracking(1.2).foregroundStyle(Color.label)
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: dir < 0))
        }
        .frame(maxWidth: .infinity)
        .animation(holeAnimation, value: i)
    }

    private var deepHeader: some View {
        VStack(alignment: .leading, spacing: 4) {
            (Text(draft.course.name.uppercased()) + Text(" · ").foregroundStyle(Color.accent) + Text(draft.tees.uppercased()))
                .font(.mono(11)).tracking(1.4).foregroundStyle(Color.label)
                .lineLimit(1)

            HStack(alignment: .lastTextBaseline, spacing: 16) {
                Button { sheet = .scorecard } label: {
                    ZStack(alignment: .leading) {
                        ForEach(Array(draft.range), id: \.self) { h in
                            Text("\(h + 1)").font(.inter(64, .light)).tracking(-3).hidden()
                        }
                        holeNumber
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hole \(i + 1), open scorecard")

                VStack(alignment: .leading, spacing: 4) {
                    monoStat("PAR ", "\(par)")
                    monoStat("HCP ", draft.course.handicap(i).map(String.init) ?? "–")
                    if let y = draft.course.yards(i, tee: draft.tees) {
                        (Text("\(y)").foregroundStyle(Color.ink) + Text(" \(unit.caps)"))
                    } else {
                        Text("– \(unit.caps)")
                    }
                }
                .font(.mono(11)).tracking(1.2).foregroundStyle(Color.label)
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: dir < 0))
                .padding(.leading, 16)
                .overlay(alignment: .leading) { Color(hex: 0xE2E2DF).frame(width: 1) }

                Spacer(minLength: 8)
                parDots(i)
            }
            .animation(holeAnimation, value: i)
        }
    }

    private func monoStat(_ a: String, _ b: String) -> Text {
        Text(a) + Text(b).foregroundStyle(Color.ink)
    }

    private func parDots(_ h: Int) -> some View {
        let par = draft.par(h), e = draft.entries[h]
        let s = e.strokes ?? 0
        let count = max(par, s), perRow = 6
        let rows = (count + perRow - 1) / perRow
        return VStack(alignment: .trailing, spacing: 6) {
            ForEach((0..<rows).reversed(), id: \.self) { r in
                HStack(spacing: 6) {
                    ForEach(r * perRow ..< min(count, (r + 1) * perRow), id: \.self) { k in
                        ZStack {
                            Circle().strokeBorder(Color(hex: 0xC9C9C5), lineWidth: 1.5)
                                .opacity(k < s ? 0 : 1)
                            Circle().fill(k < par ? Color(hex: 0x1A1A1A) : Color.accent)
                                .scaleEffect(k < s ? 1 : 0.3)
                                .opacity(k < s ? 1 : 0)
                        }
                        .frame(width: 14, height: 14)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                    }
                }
                .transition(.offset(y: 8).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.62), value: s)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(e.strokes == nil ? "Par \(par), no strokes yet" : "\(s) strokes on a par \(par)")
    }

    private func zenCard(_ h: Int) -> some View {
        let par = draft.par(h), e = draft.entries[h]
        let strokes = e.strokes ?? par
        return BigStepper(value: strokes, size: 168, unset: e.strokes == nil, label: "Strokes, hole \(h + 1)",
                          dec: { draft.entries[h].strokes = max(1, strokes - 1) },
                          inc: { draft.entries[h].strokes = draft.entries[h].strokes == nil ? par + 1 : min(15, strokes + 1) },
                          scrub: (1...15, { draft.entries[h].strokes = $0 }))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .cardBackground(30)
    }

    private func deepCard(_ h: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MonoLabel("THIS HOLE")
            SentenceView(pieces: holeSentence(h), size: 29, lineHeight: 1.55)
                .padding(.top, 16)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardBackground(30)
    }

    private func holeSentence(_ h: Int) -> [SentencePiece] {
        let e = draft.entries[h], t = draft.tracking, par = draft.par(h)
        var p: [SentencePiece] = []
        func lower(_ s: String) -> String { s.prefix(1).lowercased() + s.dropFirst() }
        let yd: SentencePiece = .token(e.approachYards.map { "\($0) \(unit.abbrev)" } ?? "how far", set: e.approachYards != nil, label: "Distance") { sheet = .yards }
        let appr: SentencePiece = .token(e.approach.map { lower($0.display) } ?? "where", set: e.approach != nil, label: par > 3 ? "Approach result" : "Tee shot result") { sheet = .approach }

        if par > 3 {
            if t.tee {
                p += [.text("Tee shot went "), .token(e.tee.map { lower($0.display) } ?? "where", set: e.tee != nil, label: "Tee shot result") { sheet = .tee }, .text("."), .lineBreak]
            }
            if t.yards || t.approach {
                p.append(.text("Approach "))
                if t.yards { p += [.text("from "), yd] }
                if t.approach { p += [.text(" finished "), appr] }
                p += [.text("."), .lineBreak]
            }
        } else if t.yards || t.approach {
            p.append(.text("Tee shot "))
            if t.yards { p += [.text("from "), yd] }
            if t.approach { p += [.text(" finished "), appr] }
            p += [.text("."), .lineBreak]
        }

        var mid: [SentencePiece] = []
        if t.putts {
            let n = e.putts ?? 2
            mid.append(.view(AnyView(ScrubToken(value: n, set: e.putts != nil, range: 0...8, label: "Putts",
                                                word: { Fmt.plural($0, "putt") }) { draft.entries[h].putts = $0 })))
        }
        if t.penalties {
            if !mid.isEmpty { mid.append(.text(", ")) }
            mid.append(.token(e.penalties == 0 ? "no penalties" : Fmt.plural(e.penalties, "penalty", "penalties"), set: e.penalties > 0, label: "Penalties") { sheet = .penalties })
        }
        if !mid.isEmpty {
            if case .token(let first, let set, let label, let action) = mid[0], !t.putts {
                mid[0] = .token(first.prefix(1).uppercased() + first.dropFirst(), set: set, label: label, action: action)
            }
            p += mid + [.text("."), .lineBreak]
        }

        let strokes = e.strokes ?? par
        p.append(.view(AnyView(ScrubToken(value: strokes, set: e.strokes != nil, range: 1...15, label: "Strokes",
                                          word: { Fmt.plural($0, "stroke") }) { draft.entries[h].strokes = $0 })))
        p.append(.text(e.strokes == nil ? "." : ". \(Fmt.resultWord(strokes: strokes, par: par))."))
        return p
    }

    @ViewBuilder
    private func sheetContent(_ s: RoundSheet) -> some View {
        switch s {
        case .tee:
            ShotSheet(kind: .tee, result: Binding(get: { draft.entries[i].tee }, set: { draft.entries[i].tee = $0 }))
        case .approach:
            ShotSheet(kind: .approach, title: par > 3 ? "Approach" : "Tee shot", result: Binding(get: { draft.entries[i].approach }, set: { draft.entries[i].approach = $0 }))
        case .yards:
            YardsSheet(yards: Binding(get: { draft.entries[i].approachYards }, set: { draft.entries[i].approachYards = $0 }),
                       start: entry.approachYards ?? (par == 3 ? draft.course.yards(i, tee: draft.tees) ?? 150 : 150),
                       unit: unit, title: par > 3 ? "Approach distance" : "Tee shot distance") { sheet = nil }
        case .penalties:
            PenaltySheet(entry: Binding(get: { draft.entries[i] }, set: { draft.entries[i] = $0 }))
        case .scorecard:
            ScorecardSheet(stats: draft.stats, current: screen == .hole ? i : nil) { h in go(to: h, jump: true) }
        case .edit:
            EditRoundSheet(draft: draft)
        }
    }

    private func go(to n: Int, jump: Bool = false) {
        let r = draft.range
        sheet = nil
        if n < r.lowerBound { return }
        if n >= r.upperBound {
            if entry.strokes == nil { entry.strokes = par }
            Haptics.light()
            withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) { screen = .summary }
            return
        }
        if screen == .summary {
            draft.hole = n
            page = n
            withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) { screen = .hole }
            return
        }
        guard n != i else { return }
        jumping = jump
        withAnimation(reduceMotion ? .easeOut(duration: 0.22) : .spring(response: 0.48, dampingFraction: 0.9)) { page = n }
    }

    private func pageChanged(from old: Int?, to new: Int?) {
        guard let new, let old, new != old, draft.range.contains(new) else { return }
        if new > old && !jumping {
            for h in old..<new where draft.entries[h].strokes == nil { draft.entries[h].strokes = draft.par(h) }
        }
        jumping = false
        dir = new > old ? 1 : -1
        sheet = nil
        Haptics.tick()
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.86)) {
            draft.hole = new
        }
    }

    private func exit() {
        if screen == .hole && draft.stats.playedIdx.isEmpty {
            PausedRounds.shared.remove(draft.id)
            finish(.discarded)
            return
        }
        PausedRounds.shared.pause(draft, onSummary: screen == .summary)
        Haptics.light()
        finish(.paused)
    }

    private func resettle() {
        draft.settle()
        if page != draft.hole { page = draft.hole }
    }

    private func save() {
        guard !saved else { return }
        _ = draft.save(into: context)
        PausedRounds.shared.remove(draft.id)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { saved = true }
        if reduceMotion {
            Haptics.success()
        } else {
            withAnimation(.timingCurve(0.3, 0, 0.6, 1, duration: 0.12)) { pressed = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                Haptics.success()
                withAnimation(.spring(duration: 0.5, bounce: 0.32)) { pressed = false }
                stamp = 0
                withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.6)) { stamp = 1 }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { finish(.saved) }
    }
}


struct BarGlyph: Shape {
    enum Kind { case close, edit, scorecard, finish, back }
    let kind: Kind

    func path(in rect: CGRect) -> Path {
        let k = rect.width / 24
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * k, y: rect.minY + y * k) }
        var p = Path()
        switch kind {
        case .close:
            p.move(to: pt(6, 18)); p.addLine(to: pt(18, 6))
            p.move(to: pt(6, 6)); p.addLine(to: pt(18, 18))
        case .scorecard:
            p.move(to: pt(3.75, 9)); p.addLine(to: pt(20.25, 9))
            p.move(to: pt(3.75, 15.75)); p.addLine(to: pt(20.25, 15.75))
        case .finish:
            p.move(to: pt(4.5, 12.75)); p.addLine(to: pt(10.5, 18.75)); p.addLine(to: pt(19.5, 5.25))
        case .back:
            p.move(to: pt(15.75, 19.5)); p.addLine(to: pt(8.25, 12)); p.addLine(to: pt(15.75, 4.5))
        case .edit:
            p.move(to: pt(16.862, 4.487))
            p.addLine(to: pt(18.549, 2.799))
            p.addArc(center: pt(19.875, 4.125), radius: 1.875 * k, startAngle: .degrees(225), endAngle: .degrees(45), clockwise: false)
            p.addLine(to: pt(10.582, 16.07))
            p.addQuadCurve(to: pt(8.685, 17.2), control: pt(9.75, 16.85))
            p.addLine(to: pt(6, 18))
            p.addLine(to: pt(6.8, 15.315))
            p.addQuadCurve(to: pt(7.93, 13.418), control: pt(7.15, 14.25))
            p.closeSubpath()
            p.move(to: pt(16.862, 4.487)); p.addLine(to: pt(19.5, 7.125))
        }
        return p
    }
}

struct ScrubToken: View {
    let value: Int
    var set = true
    let range: ClosedRange<Int>
    let label: String
    let word: (Int) -> String
    var size: CGFloat = 29
    var tracking: CGFloat = -0.6
    let onChange: (Int) -> Void

    @State private var start: Int?
    @State private var vertical: Bool?
    @State private var held = false
    private let step: CGFloat = 40

    var body: some View {
        Text(word(value))
            .font(.inter(size, .medium)).tracking(tracking)
            .foregroundStyle(set ? Color.ink : Color(hex: 0x9A9A96))
            .contentTransition(.numericText(value: Double(value)))
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: value)
            .padding(.horizontal, 2)
            .overlay(alignment: .bottom) { Underline(set: set).offset(y: size * 0.02) }
            .fixedSize()
            .scaleEffect(held ? 1.05 : 1, anchor: .leading)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: held)
            .contentShape(Rectangle().inset(by: -10))
            .simultaneousGesture(scrub)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(word(value))
            .accessibilityHint("Swipe up or down to change")
            .accessibilityAdjustableAction { dir in
                switch dir {
                case .increment: change(to: value + 1)
                case .decrement: change(to: value - 1)
                @unknown default: break
                }
            }
    }

    private var scrub: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if start == nil { start = value; withAnimation(.easeOut(duration: 0.15)) { held = true } }
                let dx = abs(v.translation.width), dy = abs(v.translation.height)
                if vertical == nil, max(dx, dy) > 8 {
                    vertical = dy > dx
                    if vertical == false { withAnimation(.easeOut(duration: 0.15)) { held = false } }
                }
                guard vertical == true, let s = start else { return }
                change(to: s + Int((-v.translation.height / step).rounded()))
            }
            .onEnded { _ in
                start = nil; vertical = nil
                withAnimation(.easeOut(duration: 0.2)) { held = false }
            }
    }

    private func change(to n: Int) {
        let n = min(range.upperBound, max(range.lowerBound, n))
        guard n != value || !set else { return }
        onChange(n)
        Haptics.tick()
    }
}
