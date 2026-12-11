import SwiftData
import SwiftUI

struct MainView: View {
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        ZStack(alignment: .bottom) {
            ZStack {
                page(.home) { stack($router.home, courseZoom: router.homeZoom) { HomeView() } }
                page(.history) { stack($router.history, roundZoom: router.historyZoom) { HistoryView() } }
                page(.trends) { stack($router.trends) { TrendsView() } }
                page(.settings) { stack($router.settings) { SettingsView() } }
            }

            if router.path.isEmpty {
                VStack {
                    Spacer()
                    GlassNavBar()
                        .padding(.horizontal, 16)
                        .padding(.bottom, 22)
                }
                .ignoresSafeArea(.container, edges: .bottom)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .ignoresSafeArea(.keyboard)
        .animation(.spring(response: 0.4, dampingFraction: 0.9), value: router.path.isEmpty)
        .onChange(of: router.tab) { _, new in
            if new == .history || new == .trends { router.lastRecordsTab = new }
        }
        .bottomSheet(item: $router.sheet) { sheet in
            switch sheet {
            case .historyFilter: HistoryFilterSheet()
            case .trendsFilter: TrendsFilterSheet()
            }
        }
    }

    private func page<Content: View>(_ tab: AppTab, @ViewBuilder _ content: () -> Content) -> some View {
        let on = router.tab == tab
        return content()
            .opacity(on ? 1 : 0)
            .allowsHitTesting(on)
            .accessibilityHidden(!on)
    }
}

func stack<Root: View>(_ path: Binding<[Route]>, roundZoom: Namespace.ID? = nil, courseZoom: Namespace.ID? = nil, @ViewBuilder root: () -> Root) -> some View {
    NavigationStack(path: path) {
        root()
            .background(Color.bg.ignoresSafeArea())
            .navigationDestination(for: Route.self) { RouteView(route: $0, roundZoom: roundZoom, courseZoom: courseZoom) }
    }
}

struct RouteView: View {
    let route: Route
    var roundZoom: Namespace.ID? = nil
    var courseZoom: Namespace.ID? = nil
    var body: some View {
        switch route {
        case .setup(let c): RoundSetupView(course: c)
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .background(Color.bg.ignoresSafeArea())
            .modifier(ZoomDestination(id: AnyHashable(c.persistentModelID), namespace: courseZoom))
        case .newCourse: CourseEditorView(course: nil).taskScreen()
        case .editCourse(let c): CourseEditorView(course: c).taskScreen()
        case .detail(let r): RoundDetailView(round: r).detailScreen()
            .modifier(ZoomDestination(id: r.persistentModelID, namespace: roundZoom))
        case .manageCourses: ManageCoursesView().detailScreen()
        case .trend(let w): TrendDetailView(widget: w)
        }
    }
}

extension View {
    func taskScreen() -> some View {
        self.navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .logoInNavBar()
            .background(Color.bg.ignoresSafeArea())
    }

    func detailScreen() -> some View {
        self.navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .logoInNavBar()
            .background(Color.bg.ignoresSafeArea())
    }

    func tabBarClearance() -> some View {
        self.safeAreaPadding(.bottom, 64)
    }
}

struct GlassNavBar: View {
    @Environment(Router.self) private var router
    @AppStorage(SettingsKey.name) private var name = ""
    @AppStorage(SettingsKey.handicap) private var handicap = ""
    @AppStorage("home.index") private var homeIndex = 0
    @Query(sort: \Course.order) private var courses: [Course]
    @State private var paused = PausedRounds.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownIndex = 0
    @State private var lastDirection: CGFloat = 1
    private var courseDirection: CGFloat {
        homeIndex == shownIndex ? lastDirection : (homeIndex > shownIndex ? 1 : -1)
    }

    static let height: CGFloat = 60
    private var height: CGFloat { Self.height }

    private enum Group { case home, records, profile }

    private func group(_ tab: AppTab) -> Group {
        switch tab {
        case .home: .home
        case .history, .trends: .records
        case .settings: .profile
        }
    }
    private var group: Group { group(router.tab) }

    private static let recordTabs: [AppTab] = [.history, .trends]
    private static let recordItems = [
        NavItem(asset: "IconHistory", label: "History"),
        NavItem(asset: "IconTrends", label: "Trends")
    ]

    var body: some View {
        container {
            HStack(spacing: 10) {
                home
                NavGroup(expanded: group == .records,
                         closed: Self.recordItems[Self.recordTabs.firstIndex(of: router.lastRecordsTab) ?? 0],
                         label: "History and Trends",
                         items: Self.recordItems, selection: Self.recordTabs.firstIndex(of: router.tab) ?? 0,
                         open: { go(router.lastRecordsTab) },
                         select: { i, tick in go(Self.recordTabs[i], tick: tick) })
                profile
            }
        }
        .frame(height: height)
        .coordinateSpace(.named(NavLens.space))
        .overlayPreferenceValue(NavLens.Key.self) { lens in
            if let lens { LensView(lens: lens) }
        }
    }

    private var topItem: DeckItem? {
        let deck = DeckItem.deck(courses: courses, paused: paused.all)
        return deck.isEmpty ? nil : deck[min(max(homeIndex, 0), deck.count - 1)]
    }
    private var topCourse: Course? { topItem?.course }

    private var topSubtitle: String {
        switch topItem {
        case .resume(let p, _): p.onSummary ? "Round to finish" : "In progress · Hole \(p.hole + 1)"
        case .course(let c): c.place.isEmpty ? "Par \(c.totalPar)" : "\(c.place) · Par \(c.totalPar)"
        case nil: "Add one to start"
        }
    }

    private var home: some View {
        let on = group == .home
        let course = topCourse
        return Button { go(.home) } label: {
            HStack(spacing: 6) {
                LogoMark(size: 38)
                    .scaleEffect(on ? 1 : 0.78)
                    .frame(width: height - 12, height: height - 12)

                if on {
                    VStack(alignment: .leading, spacing: 1) {
                        ZStack(alignment: .leading) {
                            Text(course?.name ?? "No courses yet")
                                .font(.inter(15, .semibold)).foregroundStyle(Color.ink)
                                .id(topItem?.id)
                                .transition(courseRoll(delay: 0))
                        }
                        ZStack(alignment: .leading) {
                            Text(topSubtitle)
                                .font(.inter(12)).foregroundStyle(Color.muted)
                                .id(topItem?.id)
                                .transition(courseRoll(delay: 0.04))
                        }
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, 14)
                    .transition(.opacity.combined(with: .offset(x: 12)))
                }
            }
            .animation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.34), value: topItem?.id)
            .padding(6)
            .frame(maxWidth: on ? .infinity : height, alignment: .leading)
            .frame(height: height)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .clipShape(Capsule())
        .navGlass()
        .onAppear { shownIndex = homeIndex }
        .onChange(of: homeIndex) { old, new in
            lastDirection = new >= old ? 1 : -1
            shownIndex = new
        }
        .accessibilityLabel(on ? "Home, \(course?.name ?? "no courses")" : "Home")
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
    }

    private func courseRoll(delay: Double) -> AnyTransition {
        if reduceMotion { return .opacity.animation(.easeOut(duration: 0.2)) }
        let d = courseDirection
        return .asymmetric(
            insertion: .modifier(active: RollBlur(y: 10 * d, blur: 4, opacity: 0), identity: RollBlur(y: 0, blur: 0, opacity: 1))
                .animation(.timingCurve(0.16, 1, 0.3, 1, duration: 0.34).delay(delay)),
            removal: .modifier(active: RollBlur(y: -8 * d, blur: 4, opacity: 0), identity: RollBlur(y: 0, blur: 0, opacity: 1))
                .animation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.18)))
    }

    private var profile: some View {
        let on = group == .profile
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return Button { go(.settings) } label: {
            HStack(spacing: 10) {
                AvatarView(name: trimmed, size: height - 12,
                           fill: on ? Color(hex: 0x1A1A1A) : Color(hex: 0xE4E4E1),
                           ink: on ? .white : .ink)

                if on {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(trimmed.isEmpty ? "Your profile" : trimmed)
                            .font(.inter(15, .semibold)).foregroundStyle(Color.ink)
                        Text(handicap.isEmpty ? "Settings" : "Handicap \(handicap) · Settings")
                            .font(.inter(12)).foregroundStyle(Color.muted)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, 14)
                    .transition(.opacity.combined(with: .offset(x: 12)))
                }
            }
            .padding(6)
            .frame(maxWidth: on ? .infinity : height, alignment: .leading)
            .frame(height: height)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .clipShape(Capsule())
        .navGlass()
        .accessibilityLabel(trimmed.isEmpty ? "Settings" : "\(trimmed), Settings")
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
    }

    private func go(_ tab: AppTab, tick: Bool = true) {
        guard tab != router.tab else { return }
        if tick { Haptics.tick() }
        let changesGroup = group(tab) != group
        withAnimation(changesGroup ? .spring(response: 0.32, dampingFraction: 0.78) : .spring(response: 0.26, dampingFraction: 0.9)) {
            router.tab = tab
        }
    }

    @ViewBuilder
    private func container<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 0) { content() }
        } else {
            content()
        }
    }
}

private struct RollBlur: ViewModifier {
    let y: CGFloat
    let blur: CGFloat
    let opacity: Double
    func body(content: Content) -> some View {
        content.offset(y: y).blur(radius: blur).opacity(opacity)
    }
}

struct NavItem {
    let asset: String
    let label: String

    func icon(_ size: CGFloat = 22) -> some View {
        Image(asset).renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size)
    }
}

private struct NavGroup: View {
    let expanded: Bool
    let closed: NavItem
    let label: String
    let items: [NavItem]
    let selection: Int
    let open: () -> Void
    let select: (Int, Bool) -> Void

    private var height: CGFloat { GlassNavBar.height }

    var body: some View {
        ZStack {
            if expanded {
                GlassTabs(items: items, selection: selection, select: select)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
            } else {
                Button(action: open) {
                    closed.icon(24)
                        .foregroundStyle(Color.ink)
                        .frame(width: height, height: height)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .transition(.opacity.combined(with: .scale(scale: 0.6)))
                .accessibilityLabel(label)
            }
        }
        .frame(maxWidth: expanded ? .infinity : height)
        .frame(height: height)
        .clipShape(Capsule())
        .navGlass()
    }
}

private struct GlassTabs: View {
    let items: [NavItem]
    let selection: Int
    let select: (Int, Bool) -> Void

    static let inset: CGFloat = 4

    private var height: CGFloat { GlassNavBar.height }

    @State private var frame: CGRect = .zero
    @State private var fingerX: CGFloat?
    @State private var hover: Int?
    @State private var pending: Int?
    @State private var crossed = false
    @State private var stretch: CGFloat = 1
    @State private var lead: CGFloat = 0
    @State private var trail: CGFloat = 1
    @State private var landing = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                VStack(spacing: 2) {
                    items[i].icon(22)
                        .frame(height: 24)
                    Text(items[i].label)
                        .font(.inter(10, .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(i == current ? Color.ink : Color.ink.opacity(0.5))
                .frame(maxWidth: .infinity)
                .frame(height: height - Self.inset * 2)
                    .accessibilityElement()
                    .accessibilityLabel(items[i].label)
                    .accessibilityAddTraits(i == selection ? [.isSelected, .isButton] : .isButton)
                    .accessibilityAction { select(i, true) }
            }
        }
        .background(alignment: .leading) {
            GeometryReader { g in
                let w = g.size.width / CGFloat(items.count)
                Capsule().fill(Color.black.opacity(0.07))
                    .frame(width: max(0, trail - lead) * w, height: g.size.height)
                    .offset(x: lead * w)
            }
            .opacity(fingerX == nil ? 1 : 0)
            .animation(.easeOut(duration: 0.1), value: fingerX == nil)
        }
        .padding(Self.inset)
        .contentShape(Capsule())
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(NavLens.space)) } action: { frame = $0 }
        .gesture(drag)
        .preference(key: NavLens.Key.self, value: lens)
        .onAppear { place(selection, animated: false) }
        .onChange(of: selection) { _, new in
            place(new, animated: !landing)
            landing = false
            pending = nil
        }
    }

    private var current: Int { hover ?? pending ?? selection }

    private var itemWidth: CGFloat { max(1, (frame.width - Self.inset * 2) / CGFloat(items.count)) }

    private var lens: NavLens? {
        guard frame != .zero else { return nil }
        let w = itemWidth
        if let x = fingerX {
            let lo = frame.minX + Self.inset + w / 2, hi = frame.maxX - Self.inset - w / 2
            let cx = min(max(x, lo), hi)
            let lw = min(w + 8, 96)
            return NavLens(rect: CGRect(x: cx - lw / 2, y: frame.midY - (height + 10) / 2, width: lw, height: height + 10),
                           lifted: true, stretch: stretch)
        }
        let i = CGFloat(current)
        return NavLens(rect: CGRect(x: frame.minX + Self.inset + i * w, y: frame.minY + Self.inset, width: w, height: height - Self.inset * 2),
                       lifted: false, stretch: 1)
    }

    private func index(at x: CGFloat) -> Int {
        let i = Int(((x - frame.minX - Self.inset) / itemWidth).rounded(.down))
        return min(max(i, 0), items.count - 1)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(NavLens.space))
            .onChanged { v in
                let i = index(at: v.location.x)
                if fingerX == nil {
                    hover = i; crossed = false
                } else if i != hover {
                    hover = i; crossed = true
                    Haptics.tick()
                }
                fingerX = v.location.x
                stretch = 1 + min(abs(v.velocity.width) / 2800, 0.22)
            }
            .onEnded { v in
                let i = index(at: v.location.x)
                landing = i != selection
                if landing { place(i, animated: false); pending = i }
                fingerX = nil; hover = nil; stretch = 1
                select(i, !crossed)
            }
    }

    private func place(_ i: Int, animated: Bool) {
        let newLead = CGFloat(i), newTrail = newLead + 1
        guard animated else {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { lead = newLead; trail = newTrail }
            return
        }
        let right = newLead > lead
        withAnimation(.spring(response: right ? 0.32 : 0.22, dampingFraction: 0.84)) { lead = newLead }
        withAnimation(.spring(response: right ? 0.22 : 0.32, dampingFraction: 0.84)) { trail = newTrail }
    }
}

struct NavLens: Equatable {
    static let space = "navbar"
    var rect: CGRect
    var lifted: Bool
    var stretch: CGFloat

    struct Key: PreferenceKey {
        static let defaultValue: NavLens? = nil
        static func reduce(value: inout NavLens?, nextValue: () -> NavLens?) {
            if let n = nextValue() { value = n }
        }
    }
}

private struct LensView: View {
    let lens: NavLens
    var body: some View {
        Color.clear
            .frame(width: lens.rect.width, height: lens.rect.height)
            .lensGlass()
            .scaleEffect(x: lens.stretch, y: 1 - (lens.stretch - 1) * 0.45)
            .opacity(lens.lifted ? 1 : 0)
            .animation(.easeOut(duration: lens.lifted ? 0.08 : 0.14), value: lens.lifted)
            .position(x: lens.rect.midX, y: lens.rect.midY)
            .animation(.spring(response: 0.22, dampingFraction: 0.76), value: lens)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private extension View {
    @ViewBuilder
    func navGlass() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: Capsule())
        } else {
            self.glass(Capsule())
        }
    }

    @ViewBuilder
    func lensGlass() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.clear, in: Capsule())
                .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        } else {
            self.background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.7), lineWidth: 1))
                .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        }
    }
}

struct LoadingView: View {
    let done: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = 0.0
    @State private var sweep = false

    var body: some View {
        ZStack {
            Color.bg.ignoresSafeArea()
            LogoMark(size: 92, progress: drawn)
                .offset(y: -40)

            VStack {
                Spacer()
                GeometryReader { g in
                    Capsule().fill(Color.accent)
                        .frame(width: g.size.width * 0.4)
                        .offset(x: sweep ? g.size.width : -g.size.width * 0.4)
                }
                .frame(width: 96, height: 3)
                .background(Capsule().fill(Color.black.opacity(0.07)))
                .clipShape(Capsule())
                .padding(.bottom, 96 - 34)
            }
        }
        .onAppear {
            if reduceMotion {
                drawn = 1
            } else {
                withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.7)) { drawn = 1 }
                withAnimation(.timingCurve(0.6, 0, 0.4, 1, duration: 1.1).delay(0.45).repeatForever(autoreverses: false)) { sweep = true }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0.6 : 1.25)) { done() }
        }
    }
}

