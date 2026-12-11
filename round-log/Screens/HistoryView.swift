import SwiftData
import SwiftUI

struct HistoryView: View {
    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var context
    @Query(sort: \Round.date, order: .reverse) private var rounds: [Round]
    @Namespace private var zoom
    @State private var loadingOlder = false
    @State private var noOlder: HistoryFilter?
    @State private var olderError: String?

    private var filtered: [Round] {
        let f = router.historyFilter
        return rounds.filter { r in
            (f.course == nil || r.course?.persistentModelID == f.course) && (f.mode == nil || r.mode == f.mode)
        }
    }

    private func loadOlder() {
        let f = router.historyFilter
        let course = f.course.flatMap { context.model(for: $0) as? Course }?.uuid
        loadingOlder = true
        olderError = nil
        Task {
            do {
                if try await Sync.shared.loadOlder(course: course, mode: f.mode) < 20 { noOlder = f }
            } catch {
                olderError = error is URLError ? "Older rounds need a connection." : "Couldn't load older rounds."
            }
            loadingOlder = false
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(filtered) { r in
                    Button { router.push(.detail(r)) } label: { HistoryCard(round: r) }
                        .buttonStyle(PressScaleStyle(scale: 0.98))
                        .modifier(ZoomSource(id: r.persistentModelID, namespace: zoom))
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                }
                if filtered.isEmpty {
                    Text(rounds.isEmpty ? "No rounds yet." : "No rounds match this filter.")
                        .font(.inter(20, .light)).foregroundStyle(Color.muted)
                        .padding(.top, 40)
                        .transition(.opacity)
                }
                if noOlder != router.historyFilter {
                    PrimaryGlassButton(title: loadingOlder ? "Loading…" : "Load older rounds", height: 50, enabled: !loadingOlder, action: loadOlder)
                        .padding(.top, 8)
                    if let olderError {
                        Text(olderError).font(.inter(14)).foregroundStyle(Color.muted)
                    }
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.9), value: filtered.map(\.persistentModelID))
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .tabBarClearance()
        .onAppear { router.historyZoom = zoom }
        .navigationTitle("History")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                FilterToolbarButton(active: router.historyFilter.isActive) { router.sheet = .historyFilter }
            }
        }
    }
}

struct FilterToolbarButton: View {
    let active: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.system(size: 16, weight: .semibold))
                .overlay(alignment: .topTrailing) {
                    Circle().fill(Color.accent).frame(width: 7, height: 7)
                        .offset(x: 5, y: -4)
                        .scaleEffect(active ? 1 : 0.3).opacity(active ? 1 : 0)
                        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: active)
                }
        }
        .accessibilityLabel("Filter")
        .accessibilityValue(active ? "On" : "Off")
    }
}

struct HistoryCard: View {
    let round: Round

    var body: some View {
        let s = round.stats
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                HStack(spacing: 7) {
                    Text(round.course?.name ?? "Course").lineLimit(1)
                    if !round.tees.isEmpty {
                        Text("·").foregroundStyle(Color.accent)
                        Text(round.tees).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Text(Fmt.monoDate.string(from: round.date))
                    .fixedSize()
            }
            .font(.mono(11.5)).tracking(1.4).textCase(.uppercase)
            .foregroundStyle(Color.label)

            HStack(alignment: .center, spacing: 0) {
                Text("\(s.score)")
                    .font(.inter(60, .light)).tracking(-2).monospacedDigit()
                    .foregroundStyle(Color.ink)
                    .padding(.trailing, 18)
                Hairline(vertical: true)
                    .frame(height: 64)
                VStack(alignment: .leading, spacing: 6) {
                    Text(Fmt.toPar(s.toPar)).foregroundStyle(Color.ink)
                    nine("OUT", s.out)
                    nine("IN", s.inn)
                }
                .font(.mono(13)).tracking(1.2)
                .padding(.leading, 18)
                Spacer(minLength: 0)
            }
            .padding(.top, 12)

            Hairline()
                .padding(.top, 14)

            TagFlow(spacing: 16) {
                DotTag(text: holesText, color: .ink)
                DotTag(text: round.roundType.title, color: round.roundType.dot)
                DotTag(text: round.mode.title, color: round.mode.dot)
            }
            .padding(.top, 14)
        }
        .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(round.course?.name ?? "Course"), \(round.date.formatted(date: .abbreviated, time: .omitted)). Score \(s.score), \(Fmt.toPar(s.toPar))")
        .accessibilityValue([holesText, round.roundType.title, round.mode.title].joined(separator: ", "))
    }

    private func nine(_ label: String, _ value: Int?) -> some View {
        HStack(spacing: 8) {
            Text(label).foregroundStyle(Color.label)
            Text(value.map(String.init) ?? "–").foregroundStyle(Color.ink)
        }
    }

    private var holesText: String {
        if let c = round.course, c.holes <= 9 { return "9 holes" }
        return round.holesPlayed.short
    }

}

private struct DotTag: View {
    let text: String
    let color: Color
    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.mono(11.5)).tracking(1.4).textCase(.uppercase).foregroundStyle(Color.inkSoft)
        }
    }
}

struct TagFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let w = rows.map { $0.width }.max() ?? 0
        let h = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: proposal.width ?? w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows = [Row()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let gap = rows[rows.count - 1].items.isEmpty ? 0 : spacing
            if rows[rows.count - 1].width + gap + size.width > width, !rows[rows.count - 1].items.isEmpty {
                rows.append(Row())
            }
            var r = rows[rows.count - 1]
            r.width += (r.items.isEmpty ? 0 : spacing) + size.width
            r.height = max(r.height, size.height)
            r.items.append(i)
            rows[rows.count - 1] = r
        }
        return rows
    }
}

extension RoundType {
    var title: String { rawValue.capitalized }
    var dot: Color {
        switch self {
        case .casual: Color(hex: 0x3F5B8E)
        case .competitive: Color(hex: 0xB4552A)
        case .tournament: Color(hex: 0x8C6A1E)
        case .practice: Color(hex: 0x6E5A86)
        }
    }
}

extension Mode {
    var dot: Color { self == .zen ? Color(hex: 0x6B6243) : Color(hex: 0x3E6670) }
}

struct HistoryFilterSheet: View {
    @Environment(Router.self) private var router
    @Query(sort: \Course.order) private var courses: [Course]

    var body: some View {
        @Bindable var router = router
        SheetChrome(title: "Filter", trailing: AnyView(
            MonoButton(title: "RESET", color: router.historyFilter.isActive ? .ink : .faint2) { router.historyFilter = HistoryFilter() }
        )) {
            VStack(alignment: .leading, spacing: 0) {
                MonoLabel("COURSE").padding(.top, -8).padding(.bottom, 4)
                CourseChecklist(courses: courses, selection: $router.historyFilter.course)
                MonoLabel("MODE").padding(.top, 20).padding(.bottom, 10)
                GlassSegmented(options: [(Mode?.none, "All"), (Mode.zen, "Zen"), (Mode.deep, "Deep")], selection: $router.historyFilter.mode)
            }
            .padding(.horizontal, 24).padding(.bottom, 20)
        }
    }
}

struct CourseChecklist: View {
    let courses: [Course]
    @Binding var selection: PersistentIdentifier?

    var body: some View {
        VStack(spacing: 0) {
            row("All courses", on: selection == nil) { selection = nil }
            ForEach(courses) { c in
                row(c.name, on: selection == c.persistentModelID) { selection = c.persistentModelID }
            }
        }
    }

    private func row(_ label: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { action(); Haptics.tick() } label: {
            HStack {
                Text(label).font(.inter(16)).foregroundStyle(Color.ink)
                Spacer()
                if on { Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Color.ink) }
            }
            .frame(height: 50)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Color(hex: 0xEEEEEC).frame(height: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
