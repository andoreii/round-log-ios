import SwiftData
import SwiftUI

struct SummaryView: View {
    enum Source { case draft(RoundDraft), saved(Round) }

    let source: Source
    var animateIn = false
    var saved = false
    var pressed = false
    var headerTrailing: CGFloat = 50
    var onBack: (() -> Void)? = nil
    var onScorecard: (() -> Void)?
    var onSave: (() -> Void)? = nil

    private var stats: RoundStats {
        switch source {
        case .draft(let d): d.stats
        case .saved(let r): r.stats
        }
    }
    private var courseName: String {
        switch source {
        case .draft(let d): d.course.name
        case .saved(let r): r.course?.name ?? "Course"
        }
    }
    private var tees: String {
        switch source {
        case .draft(let d): d.tees
        case .saved(let r): r.tees
        }
    }
    private var date: Date {
        switch source {
        case .draft(let d): d.date
        case .saved(let r): r.date
        }
    }
    private var mode: Mode {
        switch source {
        case .draft(let d): d.mode
        case .saved(let r): r.mode
        }
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    private var notes: String {
        switch source {
        case .draft(let d): d.notes
        case .saved(let r): r.notes
        }
    }

    var body: some View {
        let s = stats
        VStack(alignment: .leading, spacing: 0) {
            header(s)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        MonoLabel("THE ROUND")
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(recap(s).enumerated()), id: \.offset) { n, l in
                                (Text(l.0).font(.inter(26, .light)) + Text(l.1).font(.inter(26, .medium)).foregroundStyle(Color.ink) + Text(l.2).font(.inter(26, .light))).tracking(-0.5)
                                    .foregroundStyle(Color.inkSoft)
                                    .lineSpacing(26 * 0.6 - 8)
                                    .frame(minHeight: 26 * 1.6)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .modifier(Settle(on: shown, index: n, active: animateIn && !reduceMotion))
                            }
                        }
                        .padding(.top, 16)
                        if !notes.isEmpty {
                            Text(notes).font(.inter(15)).foregroundStyle(Color.muted)
                                .padding(.top, 14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .overlay(alignment: .top) { Hairline().padding(.top, 0) }
                                .padding(.top, 14)
                        }
                    }
                    .padding(.horizontal, 24).padding(.vertical, 28)
                    .frame(maxWidth: .infinity, minHeight: 470, alignment: .topLeading)
                    .cardBackground(30)
                    .scaleEffect(pressed ? 0.965 : 1, anchor: .center)
                    .brightness(pressed ? -0.025 : 0)

                    HStack {
                        if let onBack {
                            Button(action: onBack) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 18, weight: .light))
                                    .foregroundStyle(Color.label)
                                    .frame(width: 52, height: 52)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.leading, -6)
                            .accessibilityLabel("Back to the holes")
                        }
                        Spacer()
                        if let onScorecard { MonoButton(title: "SCORECARD", action: onScorecard).padding(.trailing, 6) }
                    }
                    .padding(.top, onBack == nil ? 2 : 10)
                }
                .padding(.horizontal, 16)
                .padding(.top, 28)
                .padding(.bottom, onSave == nil ? 40 : 100)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .overlay(alignment: .bottom) {
            if let onSave {
                PrimaryGlassButton(title: saved ? "Saved" : "Save round", height: 56,
                                   icon: saved ? AnyView(Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).transition(.scale(scale: 0.5).combined(with: .opacity))) : nil,
                                   action: onSave)
                    .padding(.horizontal, 16)
                    .animation(.spring(response: 0.35, dampingFraction: 0.75), value: saved)
            }
        }
        .onAppear {
            if animateIn && !reduceMotion {
                withAnimation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.5)) { shown = true }
            } else { shown = true }
        }
    }

    private func header(_ s: RoundStats) -> some View {
        let dateWord = Calendar.current.isDateInToday(date) ? "TODAY" : Fmt.monoDate.string(from: date).uppercased()
        return VStack(alignment: .leading, spacing: 4) {
            (Text(courseName.uppercased()) + Text(" · ").foregroundStyle(Color.accent) + Text(tees.uppercased()) + Text(" · ").foregroundStyle(Color.accent) + Text(dateWord))
                .font(.mono(11)).tracking(1.4).foregroundStyle(Color.label)
                .lineLimit(1)
            HStack(alignment: .bottom, spacing: 16) {
                Group {
                    if s.playedIdx.isEmpty { Text("–") }
                    else { CountUpText(value: s.score, active: animateIn && !reduceMotion) }
                }
                .font(.inter(64, .light)).tracking(-3).foregroundStyle(Color.ink)
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.playedIdx.isEmpty ? "E" : Fmt.toPar(s.toPar)).foregroundStyle(Color.ink)
                    Text("OUT ") + Text(s.out.map(String.init) ?? "–").foregroundStyle(Color.ink)
                    Text("IN ") + Text(s.inn.map(String.init) ?? "–").foregroundStyle(Color.ink)
                }
                .font(.mono(11)).tracking(1.2).foregroundStyle(Color.label)
                .padding(.leading, 16)
                .overlay(alignment: .leading) { Color(hex: 0xE2E2DF).frame(width: 1) }
                .padding(.bottom, 10)
            }
        }
        .padding(.horizontal, 22)
        .padding(.trailing, headerTrailing)
        .padding(.top, 22)
        .accessibilityElement(children: .combine)
    }

    private func recap(_ s: RoundStats) -> [(String, String, String)] {
        var lines: [(String, String, String)] = []
        let n = s.playedIdx.count
        lines.append(("", Fmt.plural(n, "hole"), " at \(courseName)."))
        let d = s.toPar
        lines.append(("", "\(s.score) strokes", ", \(d > 0 ? "\(d) over par" : d < 0 ? "\(-d) under par" : "even par")."))
        if let o = s.out, let i = s.inn { lines.append(("Out in ", "\(o)", ", back in \(i).")) }
        if mode == .deep {
            if let p = s.putts { lines.append(("", Fmt.plural(p, "putt"), ".")) }
            let parFourFive = s.playedIdx.filter { s.par($0) > 3 }.count
            if !s.teeHoles.isEmpty { lines.append(("Hit ", "\(s.firHit) of \(max(parFourFive, s.teeHoles.count))", " fairways.")) }
            if !s.girHoles.isEmpty { lines.append(("", "\(s.gir)", " green\(s.gir == 1 ? "" : "s") in regulation.")) }
            let pen = s.penalties
            lines.append(("", pen == 0 ? "No penalties" : Fmt.plural(pen, "penalty", "penalties"), "."))
        } else {
            let dist = s.distribution
            lines.append(("", Fmt.plural(dist[0], "birdie"), ", \(Fmt.plural(dist[1], "par")), \(Fmt.plural(dist[2], "bogey"))."))
        }
        return lines
    }
}

private struct Settle: ViewModifier {
    let on: Bool
    let index: Int
    let active: Bool
    func body(content: Content) -> some View {
        if active {
            content
                .opacity(on ? 1 : 0)
                .offset(y: on ? 0 : 8)
                .blur(radius: on ? 0 : 3)
                .animation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.5).delay(0.08 + Double(index) * 0.045), value: on)
        } else {
            content
        }
    }
}

struct RoundDetailView: View {
    let round: Round
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var sheet: RoundSheet?
    @State private var confirmDelete = false

    var body: some View {
        ZStack {
            Color.bg.ignoresSafeArea()
            if round.modelContext != nil {
                SummaryView(source: .saved(round), onScorecard: { sheet = .scorecard })
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Delete round", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold))
                }
                .accessibilityLabel("More")
            }
        }
        .bottomSheet(item: $sheet) { _ in
            ScorecardSheet(stats: round.stats)
        }
        .confirmationDialog("Delete this round?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete round", role: .destructive) {
                dismiss()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    context.delete(round)
                    try? context.save()
                }
            }
        } message: { Text("This can't be undone.") }
    }
}
