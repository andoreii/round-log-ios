import SwiftUI

struct ShotSheet: View {
    let kind: ShotKind
    var title: String? = nil
    @Binding var result: ShotResult?
    @State private var dragging = false

    var body: some View {
        let ttl = title ?? (kind == .tee ? "Tee shot" : "Approach")
        SheetChrome(title: ttl, trailing: AnyView(
            Text(result?.display ?? "Tap or drag").font(.inter(15, result == nil ? .regular : .medium))
                .foregroundStyle(result == nil ? Color.muted : Color.ink)
                .contentTransition(.opacity)
        )) {
            pad.padding(.horizontal, 20)
            penaltyRow.padding(.top, 14).padding(.bottom, 30)
        }
    }

    private var pad: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                GridPad()
                target(w: w, h: h)
                Text(kind == .tee ? "FAIRWAY" : "GREEN")
                    .font(.mono(10)).tracking(1.4).foregroundStyle(Color.black.opacity(0.4))
                    .position(x: w / 2, y: kind == .tee ? h * 0.7 + 6 : h / 2 + 38)
                edgeLabels(w: w, h: h)
                if let r = result {
                    let pt = CGPoint(x: (r.x + 1) / 2 * w, y: (1 - r.y) / 2 * h)
                    Circle()
                        .fill(RadialGradient(colors: [.white, .white.opacity(0.85), .white.opacity(0)], center: .center, startRadius: 0, endRadius: 63))
                        .frame(width: 180, height: 180)
                        .position(pt)
                        .allowsHitTesting(false)
                    Circle().fill(Color(hex: 0x1A1A1A))
                        .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                        .frame(width: 30, height: 30)
                        .shadow(color: .black.opacity(0.28), radius: 8, y: 6)
                        .scaleEffect(dragging ? 1.25 : 1)
                        .position(pt)
                        .allowsHitTesting(false)
                }
            }
            .animation(dragging ? nil : .spring(response: 0.35, dampingFraction: 0.65), value: result)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: dragging)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        dragging = true
                        set(v.location, w: w, h: h)
                    }
                    .onEnded { _ in dragging = false; Haptics.tick() }
            )
        }
        .frame(height: 330)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind == .tee ? "Tee shot target" : "Approach target")
        .accessibilityValue(result?.display ?? "Not set")
        .accessibilityAdjustableAction { _ in }
    }

    @ViewBuilder
    private func target(w: CGFloat, h: CGFloat) -> some View {
        if kind == .tee {
            Rectangle().fill(Color(hex: 0x1A1A1A, opacity: 0.045))
                .overlay(alignment: .leading) { DashedLine(vertical: true) }
                .overlay(alignment: .trailing) { DashedLine(vertical: true) }
                .frame(width: w * 0.2, height: h)
                .position(x: w / 2, y: h / 2)
        } else {
            Circle().fill(Color(hex: 0x1A1A1A, opacity: 0.045))
                .overlay(Circle().strokeBorder(Color.black.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
                .frame(width: 136, height: 136)
                .position(x: w / 2, y: h / 2)
        }
    }

    private func edgeLabels(w: CGFloat, h: CGFloat) -> some View {
        ZStack {
            Text("Long").position(x: w / 2, y: 28)
            Text("Short").position(x: w / 2, y: h - 28)
            Text("Left").rotationEffect(.degrees(90)).position(x: 18, y: h / 2)
            Text("Right").rotationEffect(.degrees(-90)).position(x: w - 16, y: h / 2)
        }
        .font(.inter(14)).foregroundStyle(Color.ink)
        .allowsHitTesting(false)
    }

    private func set(_ p: CGPoint, w: CGFloat, h: CGFloat) {
        let x = max(-0.9, min(0.9, p.x / w * 2 - 1))
        let y = max(-0.9, min(0.9, 1 - p.y / h * 2))
        var next = ShotResult(kind: kind, x: x, y: y)
        if let prev = result?.penalty, !next.isOnTarget { next.penalty = prev }
        if next.label != result?.label && result != nil { Haptics.tick() }
        result = next
    }

    private var penaltyRow: some View {
        let ok = result.map { !$0.isOnTarget } ?? false
        return HStack(spacing: 0) {
            ForEach(Array(TeePenalty.allCases.enumerated()), id: \.element) { n, pen in
                let on = ok && result?.penalty == pen
                Button {
                    guard ok, var r = result else { return }
                    r.penalty = r.penalty == pen ? nil : pen
                    result = r
                    Haptics.tick()
                } label: {
                    Text(pen.title).font(.inter(15, on ? .medium : .regular))
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Capsule().fill(on ? pen.tint : .clear))
                    .foregroundStyle(ok ? Color.ink : Color.faint2)
                    .frame(maxWidth: .infinity).frame(height: 64)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!ok)
                .overlay(alignment: .leading) { if n > 0 { Color(hex: 0xE5E5E3).frame(width: 1) } }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .animation(.easeOut(duration: 0.2), value: result?.penalty)
    }
}

private struct DashedLine: View {
    var vertical = false
    var body: some View {
        GeometryReader { g in
            Path { p in
                p.move(to: .zero)
                p.addLine(to: vertical ? CGPoint(x: 0, y: g.size.height) : CGPoint(x: g.size.width, y: 0))
            }
            .stroke(Color.black.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
    }
}

struct GridPad: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: 0xF7F7F6)))
            for k in 1..<5 {
                let x = size.width * CGFloat(k) / 5, y = size.height * CGFloat(k) / 5
                ctx.fill(Path(CGRect(x: x - 0.5, y: 0, width: 1, height: size.height)), with: .color(Color(hex: 0xEBEBE9)))
                ctx.fill(Path(CGRect(x: 0, y: y - 0.5, width: size.width, height: 1)), with: .color(Color(hex: 0xEBEBE9)))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color(hex: 0xECECEA), lineWidth: 1))
    }
}

extension TeePenalty {
    var tint: Color {
        switch self {
        case .ob: Color(hex: 0xE4E4E1)
        case .hazard: Color(hex: 0xD5E6F3)
        case .bunker: Color(hex: 0xECDDB2)
        }
    }
}

extension PenaltyType {
    var tint: Color {
        switch self {
        case .ob, .lostBall: Color(hex: 0xE4E4E1)
        case .water: Color(hex: 0xD5E6F3)
        case .unplayable: Color(hex: 0xECE3D3)
        }
    }
}

struct YardsSheet: View {
    @Binding var yards: Int?
    let start: Int
    let unit: DistanceUnit
    var title = "Approach distance"
    let done: () -> Void

    @State private var f: Double = 150
    @State private var lastAngle: Double?
    @State private var loaded = false

    var body: some View {
        SheetChrome(title: title, trailing: AnyView(Text("Drag or scroll").font(.inter(14)).foregroundStyle(Color.muted))) {
            dial
                .frame(height: 320)
                .padding(.horizontal, 20)
            HStack(spacing: 0) {
                actionButton("Clear", icon: "trash") { yards = nil; f = Double(start); Haptics.tick() }
                Color(hex: 0xE5E5E3).frame(width: 1, height: 40)
                actionButton("Done", icon: "checkmark.circle") { done() }
            }
            .padding(.top, 14).padding(.bottom, 30)
        }
        .onAppear {
            if !loaded { f = Double(yards ?? start); loaded = true }
        }
    }

    private func actionButton(_ title: String, icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 20, weight: .regular))
                Text(title).font(.inter(15))
            }
            .foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity).frame(height: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var dial: some View {
        GeometryReader { g in
            let cx = g.size.width / 2, cy: CGFloat = 165, R: CGFloat = 140
            ZStack {
                Canvas { ctx, _ in
                    let base = floor(f), frac = f - base
                    for d in -60..<60 {
                        let v = Int(base) + d
                        guard v >= 0, v <= 400 else { continue }
                        let ang = (Double(d) - frac) * 3
                        let major = v % 5 == 0
                        let len: CGFloat = major ? 30 : 20
                        let op = max(0.12, 1 - abs(ang) / 190) * (major ? 1 : 0.8)
                        let rad = ang * .pi / 180
                        let dx = sin(rad), dy = -cos(rad)
                        var p = Path()
                        p.move(to: CGPoint(x: cx + dx * R, y: cy + dy * R))
                        p.addLine(to: CGPoint(x: cx + dx * (R - len), y: cy + dy * (R - len)))
                        ctx.stroke(p, with: .color((major ? Color(hex: 0x3A3A38) : Color(hex: 0x9A9A96)).opacity(op)), lineWidth: major ? 1.6 : 1.2)
                    }
                }
                Capsule().fill(Color(hex: 0x1A1A1A)).frame(width: 2, height: 44).position(x: cx, y: 32)
                VStack(spacing: 4) {
                    Text(yards.map(String.init) ?? "—")
                        .font(.inter(42, .light)).tracking(-1.6).foregroundStyle(Color.ink)
                        .monospacedDigit()
                    Text(unit.abbrev).font(.inter(14)).foregroundStyle(Color.muted)
                }
                .position(x: cx, y: cy)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let a = atan2(v.location.y - cy, v.location.x - cx) * 180 / .pi
                        if let last = lastAngle {
                            var d = a - last
                            if d > 180 { d -= 360 }
                            if d < -180 { d += 360 }
                            setDial(f - d / 3)
                        }
                        lastAngle = a
                    }
                    .onEnded { _ in lastAngle = nil; setDial(f.rounded()) }
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) in \(unit.title.lowercased())")
        .accessibilityValue(yards.map(String.init) ?? "Not set")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: setDial((f + 5).rounded())
            case .decrement: setDial((f - 5).rounded())
            @unknown default: break
            }
        }
    }

    private func setDial(_ v: Double) {
        f = max(0, min(400, v))
        let r = Int(f.rounded())
        if r != yards { yards = r; Haptics.tick() }
    }
}

struct PenaltySheet: View {
    @Binding var entry: HoleEntry

    var body: some View {
        SheetChrome(title: "Penalties") {
            BigStepper(value: entry.penalties, size: 120, label: "Penalty strokes",
                       dec: { entry.penalties = max(0, entry.penalties - 1) },
                       inc: { entry.penalties = min(9, entry.penalties + 1) })
                .padding(.horizontal, 26).padding(.top, 18).padding(.bottom, 10)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)], spacing: 0) {
                ForEach(Array(PenaltyType.allCases.enumerated()), id: \.element) { n, t in
                    let on = entry.penaltyTypes.contains(t)
                    Button {
                        if on { entry.penaltyTypes.removeAll { $0 == t } } else {
                            entry.penaltyTypes.append(t)
                            if entry.penalties < entry.penaltyTypes.count { entry.penalties = entry.penaltyTypes.count }
                        }
                        Haptics.tick()
                    } label: {
                        Text(t.title).font(.inter(15, on ? .medium : .regular))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().fill(on ? t.tint : .clear))
                        .foregroundStyle(Color.ink)
                        .frame(maxWidth: .infinity).frame(height: 64)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .overlay(alignment: .leading) { if n % 2 == 1 { Color(hex: 0xE5E5E3).frame(width: 1) } }
                    .overlay(alignment: .top) { if n > 1 { Color(hex: 0xE5E5E3).frame(height: 1) } }
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .animation(.easeOut(duration: 0.2), value: entry.penaltyTypes)
            .padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 34)
        }
    }
}

struct ScorecardSheet: View {
    let stats: RoundStats
    var current: Int?
    var bottomPadding: CGFloat = 34
    var onPick: ((Int) -> Void)?

    var body: some View {
        let played = stats.playedIdx
        SheetChrome(title: "Scorecard", trailing: AnyView(
            Text(played.isEmpty ? "No holes yet" : "\(Fmt.toPar(stats.toPar)) thru \(played.count)").font(.inter(14)).foregroundStyle(Color.muted)
        )) {
            ScorecardGrid(stats: stats, current: current, onPick: onPick, surface: true)
                .padding(.horizontal, 16).padding(.bottom, bottomPadding)
        }
    }
}

struct ScorecardGrid: View {
    let stats: RoundStats
    var current: Int?
    var onPick: ((Int) -> Void)?
    var background: Color = .card
    var surface = false

    var body: some View {
        if surface {
            VStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 0) {
                    ForEach(Array(halves.enumerated()), id: \.element.lowerBound) { n, r in
                        if n > 0 { gridLine.frame(height: 1) }
                        half(r)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Viz.cardRadius, style: .continuous))
                .cardSurface()
                legend.padding(.horizontal, 4)
            }
        } else {
            VStack(spacing: 0) {
                ForEach(halves, id: \.lowerBound) { r in half(r) }
                legend.padding(.horizontal, 4).padding(.top, 2).padding(.bottom, 10)
            }
            .padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 6)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(background))
        }
    }

    private var rows: (CGFloat, CGFloat, CGFloat) { surface ? (34, 30, 48) : (30, 26, 46) }

    private var halves: [Range<Int>] {
        [0..<9, 9..<18].filter { $0.overlaps(stats.range) }
    }

    private func half(_ r: Range<Int>) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("HOLE").frame(height: rows.0)
                Text("PAR").frame(height: rows.1)
                Text("SCORE").frame(height: rows.2)
            }
            .font(.mono(10)).tracking(1).foregroundStyle(Color.label)
            .frame(width: 44, alignment: .leading)
            .padding(.leading, surface ? 12 : 0)
            ForEach(r, id: \.self) { h in
                let sc = stats.entry(h).strokes
                Button { onPick?(h) } label: {
                    VStack(spacing: 0) {
                        Text("\(h + 1)").font(.mono(11.5)).foregroundStyle(Color.label).frame(height: rows.0)
                        Text("\(stats.par(h))").font(.inter(14)).foregroundStyle(Color.muted).frame(height: rows.1)
                        ScoreMark(score: sc, par: stats.par(h)).frame(height: rows.2)
                    }
                    .frame(maxWidth: .infinity)
                    .background {
                        if surface { Rectangle().fill(h == current ? Color.card : .clear) }
                        else { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(h == current ? Color.white : .clear) }
                    }
                    .overlay(alignment: .leading) { if surface { gridLine.frame(width: 1) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(onPick == nil || !stats.range.contains(h))
                .accessibilityLabel("Hole \(h + 1), par \(stats.par(h)), \(sc.map { "\($0)" } ?? "not played")")
            }
            let scs = r.map { stats.entry($0).strokes }
            VStack(spacing: 0) {
                Text(r.lowerBound == 0 ? "OUT" : "IN").font(.mono(11.5)).foregroundStyle(Color.label).frame(height: rows.0)
                Text("\(r.map(stats.par).reduce(0, +))").font(.inter(14)).foregroundStyle(Color.muted).frame(height: rows.1)
                Text(scs.allSatisfy { $0 != nil } ? "\(scs.compactMap { $0 }.reduce(0, +))" : "–")
                    .font(.inter(14, .semibold)).foregroundStyle(Color.ink).frame(height: rows.2)
            }
            .frame(maxWidth: .infinity)
            .overlay(alignment: .leading) { if surface { gridLine.frame(width: 1) } }
        }
        .overlay(alignment: .top) {
            if surface {
                VStack(spacing: 0) {
                    Color.clear.frame(height: rows.0 - 0.5); gridLine.frame(height: 1)
                    Color.clear.frame(height: rows.1 - 1); gridLine.frame(height: 1)
                }
            }
        }
        .padding(.vertical, surface ? 0 : 4)
    }

    private var gridLine: Color { Color(hex: 0xEBEBE9) }

    private var legend: some View {
        HStack(spacing: 16) {
            legendItem("Birdie") { Circle().strokeBorder(Color(hex: 0x1A1A1A), lineWidth: 1.3).frame(width: 11, height: 11) }
            legendItem("Bogey") { RoundedRectangle(cornerRadius: 2).strokeBorder(Color(hex: 0x1A1A1A), lineWidth: 1.3).frame(width: 11, height: 11) }
            legendItem("Double") {
                RoundedRectangle(cornerRadius: 1).strokeBorder(Color(hex: 0x1A1A1A), lineWidth: 1.3).frame(width: 9, height: 9)
                    .padding(1.5).overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Color(hex: 0x1A1A1A), lineWidth: 1.3))
            }
            legendItem("Triple+") { RoundedRectangle(cornerRadius: 2).fill(Color(hex: 0x2A2A28)).frame(width: 11, height: 11) }
            Spacer()
        }
        .font(.inter(12)).foregroundStyle(Color.muted)
        .accessibilityHidden(true)
    }

    private func legendItem<V: View>(_ t: String, @ViewBuilder _ mark: () -> V) -> some View {
        HStack(spacing: 6) { mark(); Text(t) }
    }
}

struct ScoreMark: View {
    let score: Int?
    let par: Int
    var size: CGFloat = 25

    var body: some View {
        let ink = Color(hex: 0x1A1A1A)
        Group {
            if let s = score {
                let d = s - par
                let label = Text("\(s)").font(.inter(14)).foregroundStyle(d >= 3 ? Color.white : Color.ink)
                ZStack {
                    if d <= -2 {
                        Circle().strokeBorder(ink, lineWidth: 1.3)
                        Circle().strokeBorder(ink, lineWidth: 1.3).padding(-3.3)
                    } else if d == -1 {
                        Circle().strokeBorder(ink, lineWidth: 1.3)
                    } else if d == 1 {
                        RoundedRectangle(cornerRadius: 3).strokeBorder(ink, lineWidth: 1.3)
                    } else if d == 2 {
                        RoundedRectangle(cornerRadius: 2).strokeBorder(ink, lineWidth: 1.3)
                        RoundedRectangle(cornerRadius: 3).strokeBorder(ink, lineWidth: 1.3).padding(-3.3)
                    } else if d >= 3 {
                        RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0x2A2A28))
                    }
                    label
                }
            } else {
                Text("–").font(.inter(14)).foregroundStyle(Color(hex: 0xA3A39F))
            }
        }
        .frame(width: size, height: size)
    }
}
