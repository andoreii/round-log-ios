import CoreMotion
import SwiftData
import SwiftUI

struct HomeView: View {
    @Environment(Router.self) private var router
    @Query(sort: \Course.order) private var courses: [Course]
    @AppStorage("home.index") private var idx = 0
    @State private var listIn = true
    @State private var paused = PausedRounds.shared
    @State private var resuming: RoundDraft?
    @State private var resumeOnSummary = false
    @State private var deleting: PausedRound?
    @State private var popping: AnyHashable?
    @Namespace private var zoom

    private var items: [DeckItem] { DeckItem.deck(courses: courses, paused: paused.all) }
    private var current: Course? { items.isEmpty ? nil : items[min(idx, items.count - 1)].course }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.top, -4)
                .zIndex(3)
            CourseStack(items: items, zoom: zoom, idx: $idx, popping: popping, onTap: open, onHold: hold, onAdd: { router.path.append(.newCourse) }, onChange: {
                listIn = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { listIn = true }
            })
            .aspectRatio(356 / 380, contentMode: .fit)
            .frame(maxWidth: 356)
            .padding(.horizontal, 17)
            .padding(.top, 10)
            .zIndex(2)

            divider.padding(.top, 9)
            recentRounds.padding(.top, 20)
            Spacer(minLength: 0)
        }
        .tabBarClearance()
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: items.map(\.key)) { old, new in
            guard idx < old.count else { idx = max(0, min(idx, new.count - 1)); return }
            let top = old[idx]
            if let k = new.firstIndex(of: top) {
                if k != idx { idx = k }
            } else if top.isResume, let k = new.firstIndex(where: { !$0.isResume && $0.course == top.course }) {
                idx = k
            } else if idx >= new.count {
                idx = max(0, new.count - 1)
            }
        }
        .onAppear { router.homeZoom = zoom }
        .fullScreenCover(item: $resuming) { d in
            RoundView(draft: d, startOnSummary: resumeOnSummary) { _ in resuming = nil }
            .modifier(ZoomDestination(id: AnyHashable(d.id), namespace: zoom))
            .interactiveDismissDisabled()
        }
        .bottomSheet(item: $deleting) { p in
            DeleteRoundSheet(round: p, course: courses.first { $0.persistentModelID == p.courseID }) {
                deleting = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    withAnimation(.spring(duration: 0.22, bounce: 0.3)) { popping = p.id }
                    Haptics.detent()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        Haptics.pop()
                        withAnimation(.spring(duration: 0.38, bounce: 0.12)) { PausedRounds.shared.remove(p.id) }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { popping = nil }
                    }
                }
            } cancel: { deleting = nil }
        }
    }

    private func hold(_ item: DeckItem) {
        guard case .resume(let p, _) = item else { return }
        Haptics.detent()
        deleting = p
    }

    private func open(_ item: DeckItem) {
        switch item {
        case .course(let c):
            router.path.append(.setup(c))
        case .resume(let p, let c):
            Haptics.light()
            resumeOnSummary = p.onSummary
            resuming = RoundDraft(resuming: p, course: c)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            GlassCircleButton(systemImage: "pencil", size: 44, iconSize: 17, weight: .medium, label: "Edit course") {
                if let c = current { router.path.append(.editCourse(c)) }
            }
            .disabled(current == nil)
            Spacer()
            GlassCircleButton(systemImage: "plus", size: 44, iconSize: 17, weight: .medium, label: "New course") {
                router.path.append(.newCourse)
            }
        }
        .overlay { LogoMark(size: 44) }
        .padding(.horizontal, 16)
        .frame(height: 60)
    }

    private var divider: some View {
        HStack(spacing: 30) {
            Color(hex: 0xE4E4E2).frame(height: 1)
            Capsule().fill(Color(hex: 0xD3D3D1)).frame(width: 54, height: 6)
            Color(hex: 0xE4E4E2).frame(height: 1)
        }
        .padding(.horizontal, 20)
        .accessibilityHidden(true)
    }

    private var recentRounds: some View {
        let rounds = (current?.rounds ?? []).sorted { $0.date > $1.date }.prefix(3)
        return VStack(spacing: 9) {
            ForEach(Array(rounds.enumerated()), id: \.element.persistentModelID) { i, r in
                Button { router.path.append(.detail(r)) } label: { RecentRow(round: r) }
                    .buttonStyle(PressScaleStyle(scale: 0.98))
                    .opacity(listIn ? 1 : 0)
                    .offset(y: listIn ? 0 : CGFloat(18 + i * 6))
                    .blur(radius: listIn ? 0 : 3)
                    .animation(listIn ? .spring(response: 0.6, dampingFraction: 0.7).delay(0.08 + Double(i) * 0.07) : .easeOut(duration: 0.18), value: listIn)
            }
            if rounds.isEmpty && current != nil {
                Text("No rounds yet.")
                    .font(.system(size: 22, design: .serif).italic())
                    .foregroundStyle(Color(hex: 0x6E6E6B))
                    .padding(.top, 34)
                    .opacity(listIn ? 1 : 0)
                    .animation(.easeOut(duration: 0.4), value: listIn)
            }
        }
        .padding(.horizontal, 16)
    }
}

private struct RecentRow: View {
    let round: Round
    var body: some View {
        let s = round.stats
        HStack(spacing: 0) {
            Text(Fmt.dotDate.string(from: round.date))
                .font(.mono(12.5)).tracking(1).foregroundStyle(Color.label)
                .frame(width: 76).frame(maxHeight: .infinity)
                .overlay(alignment: .trailing) { Color(hex: 0xE3E3E1).frame(width: 1) }
            HStack(spacing: 8) {
                Text("\(s.score)").font(.inter(16.5, .medium)).foregroundStyle(Color.ink)
                Text("\(round.mode.title) · \(s.isComplete ? "\(s.range.count) holes" : "\(s.playedIdx.count) of \(s.range.count) holes")")
                    .font(.inter(13)).foregroundStyle(Color.label)
            }
            .padding(.horizontal, 18)
            Spacer()
        }
        .frame(height: 50)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color(hex: 0xF4F4F3)))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Color(hex: 0xE3E3E1), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(round.date.formatted(date: .abbreviated, time: .omitted)), \(s.score), \(round.mode.title)")
    }
}

struct CourseStack: View {
    let items: [DeckItem]
    let zoom: Namespace.ID
    @Binding var idx: Int
    var popping: AnyHashable? = nil
    let onTap: (DeckItem) -> Void
    let onHold: (DeckItem) -> Void
    let onAdd: () -> Void
    let onChange: () -> Void

    private enum Direction { case up, down }

    init(items: [DeckItem], zoom: Namespace.ID, idx: Binding<Int>, popping: AnyHashable? = nil, onTap: @escaping (DeckItem) -> Void, onHold: @escaping (DeckItem) -> Void = { _ in },
         onAdd: @escaping () -> Void, onChange: @escaping () -> Void) {
        self.items = items
        self.zoom = zoom
        self._idx = idx
        self.popping = popping
        self.onTap = onTap
        self.onHold = onHold
        self.onAdd = onAdd
        self.onChange = onChange
        self._current = State(initialValue: idx.wrappedValue)
    }

    @State private var current: Int
    @State private var dy: CGFloat = 0
    @State private var dx: CGFloat = 0
    @State private var direction: Direction?
    @State private var above: AnyHashable?
    @State private var exitX: CGFloat = 0
    @State private var busy = false
    @State private var move = 0
    @State private var dragging = false
    @State private var pastThreshold = false
    @State private var holdWork: DispatchWorkItem?
    @State private var held = false
    @State private var motion = MotionTilt()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let parkY: CGFloat = -520
    private let pullStart: CGFloat = -470

    var body: some View {
        GeometryReader { g in
            content(w: g.size.width, ch: g.size.height - 30)
        }
        .onAppear { if !reduceMotion { motion.start() } }
        .onDisappear { motion.stop() }
        .onChange(of: idx) { _, new in
            if new != current && !busy {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { current = new }
            }
        }
    }

    @ViewBuilder
    private func content(w: CGFloat, ch: CGFloat) -> some View {
        let n = items.count
        if n == 0 {
            Button(action: onAdd) {
                PaperCard(title: "Add a course").frame(width: w, height: ch)
            }
            .buttonStyle(PressScaleStyle(scale: 0.98))
        } else {
            let top = min(current, n - 1)
            let tilt = motion.tilt
            let k: Double = reduceMotion ? 0 : 7
            let pressed = dragging && abs(dx) < 6 && abs(dy) < 6

            ZStack(alignment: .top) {
                edge(1, inset: 8, top: ch - 20, tilt: tilt)
                edge(2, inset: 26, top: ch - 10, tilt: tilt)
                edge(3, inset: 46, top: ch - 1, tilt: tilt)

                ZStack {
                    ForEach(Array(items.enumerated()), id: \.element.id) { k, item in
                        let p = slot(of: k, top: top, n: n)
                        if p <= 2 || p == n - 1 || item.id == above {
                            let s = placement(id: item.id, p: p)
                            DeckCard(item: item)
                                .modifier(ZoomSource(id: item.id, namespace: zoom, radius: 22))
                                .rotation3DEffect(.degrees(s.rotX), axis: (1, 0, 0), anchor: .top, perspective: 0.6)
                                .rotationEffect(.degrees(s.rotZ))
                                .scaleEffect(s.scale, anchor: .bottom)
                                .offset(x: s.x, y: s.y)
                                .brightness(s.bright)
                                .shadow(color: .black.opacity(s.shade), radius: 16 + s.rotX, y: 14 + s.rotX)
                                .opacity(s.opacity)
                                .scaleEffect(item.id == popping ? 1.035 : 1)
                                .transition(item.id == popping
                                            ? .asymmetric(insertion: .opacity, removal: AnyTransition(.blurReplace).combined(with: .scale(scale: 0.82)))
                                            : .opacity)
                                .zIndex(s.z)
                                .allowsHitTesting(false)
                        }
                    }
                }
                .frame(width: w, height: ch)
                .mask(alignment: .top) {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 120)
                        Rectangle().frame(height: ch + 400)
                    }
                    .frame(width: w + 400)
                    .offset(y: -120)
                }
                .scaleEffect(pressed ? 0.985 : 1)
                .animation(.spring(response: 0.25, dampingFraction: 0.7), value: pressed)
                .contentShape(Rectangle())
                .gesture(drag(n: n))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(items[top].accessibilityName)
                .accessibilityHint(items[top].isResume ? "Resumes the round. Swipe up or down for courses." : "Starts a round. Swipe up or down for other courses.")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onTap(items[top]) }
                .accessibilityScrollAction { edge in
                    guard !busy, n > 1 else { return }
                    if edge == .bottom { commitNext(velocity: .zero, n: n) } else {
                        prepareAbove(n: n)
                        DispatchQueue.main.async { commitPrev(velocity: .zero, n: n) }
                    }
                }
            }
            .rotation3DEffect(.degrees(-tilt.height * k), axis: (1, 0, 0), perspective: 0.5)
            .rotation3DEffect(.degrees(tilt.width * k), axis: (0, 1, 0), perspective: 0.5)
            .animation(.spring(response: 0.5, dampingFraction: 1), value: tilt)
        }
    }

    private func slot(of k: Int, top: Int, n: Int) -> Int { (k - top + n) % n }

    private struct Placement {
        var x: CGFloat = 0, y: CGFloat = 0
        var rotX: Double = 0, rotZ: Double = 0
        var scale: CGFloat = 1
        var bright: Double = 0
        var shade: Double = 0.1
        var opacity: Double = 1
        var z: Double = 0
    }

    private var pulledY: CGFloat {
        let y = pullStart + dy * 1.5
        return y > 0 ? y * 0.15 : y
    }

    private func placement(id: AnyHashable, p: Int) -> Placement {
        if id == above {
            if direction == .down {
                return Placement(x: dx * 0.45, y: pulledY, rotX: Double(min(14, max(0, -pulledY / 34))), rotZ: Double(dx / 16), shade: 0.16, z: 10)
            }
            if reduceMotion { return Placement(opacity: 0, z: 10) }
            return Placement(x: exitX, y: parkY, rotX: 14, rotZ: Double(exitX / 16), shade: 0.16, opacity: 0, z: 10)
        }
        switch p {
        case 0:
            if direction == .up {
                let r = Double(min(14, max(0, -dy) / 20))
                return Placement(x: dx * 0.45, y: dy, rotX: r, rotZ: Double(dx / 16), scale: 1 + CGFloat(r) * 0.0018, shade: 0.1 + r / 200, z: 5)
            }
            let push = direction == .down ? min(1, max(0, dy) / 240) : 0
            return Placement(y: push * 18, scale: 1 - push * 0.05, bright: -push * 0.04, shade: 0.12 - push * 0.03, z: 5)
        case 1:
            let lift = direction == .up ? eased(-dy / 240) : 0
            return Placement(y: (1 - lift) * 24, scale: 0.92 + lift * 0.08, bright: -0.05 + lift * 0.05, shade: 0.06 + lift * 0.06, z: 3)
        default:
            return Placement(y: 34, scale: 0.86, bright: -0.08, shade: 0, opacity: 0, z: 1)
        }
    }

    private func eased(_ x: CGFloat) -> CGFloat {
        let t = min(1, max(0, x))
        return t * t * (3 - 2 * t)
    }

    private func edge(_ i: Int, inset: CGFloat, top: CGFloat, tilt: CGSize) -> some View {
        let colors: [UInt32] = [0xECEBE8, 0xE4E3E0, 0xDBDAD7]
        let ci = CGFloat(i)
        let lift = direction == .up ? eased(-dy / 240) : 0
        let push = direction == .down ? eased(dy / 240) : 0
        return UnevenRoundedRectangle(bottomLeadingRadius: 26, bottomTrailingRadius: 26, style: .continuous)
            .fill(Color(hex: colors[i - 1]))
            .frame(height: 30)
            .shadow(color: .black.opacity(0.05 + Double(i) * 0.02), radius: 7, y: 6)
            .padding(.leading, inset - tilt.width * ci * 3)
            .padding(.trailing, inset + tilt.width * ci * 3)
            .offset(y: top + tilt.height * ci * 2.5 + (push - lift) * ci * 4)
            .zIndex(-Double(i))
    }

    private func drag(n: Int) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                guard !busy, !held else { return }
                if !dragging, items[min(current, n - 1)].isResume {
                    let item = items[min(current, n - 1)]
                    let work = DispatchWorkItem {
                        held = true
                        dy = 0; dx = 0; direction = nil
                        onHold(item)
                    }
                    holdWork = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
                }
                if abs(v.translation.height) > 6 || abs(v.translation.width) > 6 { holdWork?.cancel() }
                dragging = true
                if n > 1 && abs(v.translation.height) > 4 {
                    let d: Direction = v.translation.height < 0 ? .up : .down
                    if d != direction { begin(d, n: n) }
                }
                dy = v.translation.height
                dx = v.translation.width
                let past = abs(dy) > 60 && n > 1
                if past != pastThreshold { pastThreshold = past; if past { Haptics.detent() } }
            }
            .onEnded { v in
                holdWork?.cancel(); holdWork = nil
                if held { held = false; dragging = false; dy = 0; dx = 0; return }
                guard !busy else { return }
                dragging = false
                pastThreshold = false
                let ty = v.translation.height, tx = v.translation.width
                if abs(ty) < 6 && abs(tx) < 6 {
                    dy = 0; dx = 0; direction = nil
                    onTap(items[min(current, n - 1)])
                } else if direction == .up && (ty < -60 || v.predictedEndTranslation.height < -200) {
                    commitNext(velocity: v.velocity, n: n)
                } else if direction == .down && (ty > 60 || v.predictedEndTranslation.height > 200) {
                    commitPrev(velocity: v.velocity, n: n)
                } else {
                    cancel()
                }
            }
    }

    private func begin(_ d: Direction, n: Int) {
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) {
            if d == .up {
                above = nil
            } else {
                prepareAbove(n: n)
            }
            direction = d
        }
    }

    private func prepareAbove(n: Int) {
        guard above == nil else { return }
        let top = min(current, n - 1)
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { above = items[(top - 1 + n) % n].id }
    }

    private func commitNext(velocity v: CGSize, n: Int) {
        let top = min(current, n - 1)
        busy = true
        Haptics.light()
        onChange()
        exitX = max(-140, min(140, dx * 0.6 + v.width * 0.08))
        let remaining = parkY - dy
        let rel = remaining == 0 ? 0 : max(0, min(10, v.height / remaining))
        let next = (top + 1) % n
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.22)) {
                dy = 0; dx = 0; direction = nil
                above = items[top].id
                current = next
            } completion: { busy = false }
            idx = next
            return
        }
        withAnimation(.interpolatingSpring(duration: 0.5, bounce: 0, initialVelocity: rel)) {
            above = items[top].id
        }
        withAnimation(.interpolatingSpring(duration: 0.52, bounce: 0.14)) {
            dy = 0; dx = 0; direction = nil
            current = next
        }
        release()
        idx = next
    }

    private func commitPrev(velocity v: CGSize, n: Int) {
        let top = min(current, n - 1)
        busy = true
        onChange()
        let from = direction == .down ? pulledY : pullStart
        let rel = from == 0 ? 0 : max(0, min(10, v.height / -from))
        let anim: Animation = reduceMotion ? .easeOut(duration: 0.22) : .interpolatingSpring(duration: 0.55, bounce: 0.16, initialVelocity: rel)
        if direction != .down {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { direction = .down }
        }
        let prev = (top - 1 + n) % n
        withAnimation(anim, completionCriteria: .logicallyComplete) {
            dy = 0; dx = 0; direction = nil
            above = nil
            current = prev
        } completion: {
            Haptics.light()
        }
        release()
        idx = prev
    }

    private func release() {
        move += 1
        let m = move
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { if move == m { busy = false } }
    }

    private func cancel() {
        withAnimation(.interpolatingSpring(duration: 0.45, bounce: 0.24)) { dy = 0; dx = 0 } completion: {
            guard dy == 0, !dragging else { return }
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { direction = nil }
        }
    }
}

enum DeckItem: Identifiable {
    case resume(PausedRound, Course)
    case course(Course)

    var id: AnyHashable {
        switch self {
        case .resume(let p, _): AnyHashable(p.id)
        case .course(let c): AnyHashable(c.persistentModelID)
        }
    }

    var course: Course {
        switch self {
        case .resume(_, let c), .course(let c): c
        }
    }

    var isResume: Bool { if case .resume = self { true } else { false } }

    struct Key: Hashable { let id: AnyHashable; let course: PersistentIdentifier; let isResume: Bool }
    var key: Key { Key(id: id, course: course.persistentModelID, isResume: isResume) }

    var accessibilityName: String {
        switch self {
        case .resume(let p, let c): "Round in progress at \(c.name), hole \(p.hole + 1)"
        case .course(let c): c.name
        }
    }

    static func deck(courses: [Course], paused: [PausedRound]) -> [DeckItem] {
        let resumes: [DeckItem] = paused.compactMap { p in
            courses.first { $0.persistentModelID == p.courseID }.map { .resume(p, $0) }
        }
        return resumes + courses.map { .course($0) }
    }
}

struct DeleteRoundSheet: View {
    let round: PausedRound
    let course: Course?
    let delete: () -> Void
    let cancel: () -> Void

    var body: some View {
        SheetChrome(title: "Delete this round?") {
            VStack(spacing: 0) {
                Text(detail)
                    .font(.inter(15)).foregroundStyle(Color.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                HStack(spacing: 10) {
                    Button(action: cancel) {
                        Text("Keep it")
                            .font(.inter(16, .medium)).foregroundStyle(Color.ink)
                            .frame(maxWidth: .infinity).frame(height: glassInset(54))
                            .contentShape(Capsule())
                    }
                    .glassButton()
                    Button(action: delete) {
                        Text("Delete round")
                            .font(.inter(16, .medium)).foregroundStyle(Color.badText)
                            .frame(maxWidth: .infinity).frame(height: glassInset(54))
                            .contentShape(Capsule())
                    }
                    .glassButton()
                }
                .padding(.top, 20)
            }
            .padding(.horizontal, 16).padding(.bottom, 26)
        }
    }

    private var detail: String {
        let name = course?.name ?? "This course"
        guard let c = course else { return "The holes you've entered won't be saved." }
        let s = round.stats(on: c)
        let where_ = s.playedIdx.isEmpty ? "not started" : "\(Fmt.toPar(s.toPar)) thru \(s.playedIdx.count)"
        return "\(name), \(where_). The holes you've entered won't be saved, and this can't be undone."
    }
}

struct DeckCard: View {
    let item: DeckItem
    var body: some View {
        switch item {
        case .course(let c): PosterCard(course: c)
        case .resume(let p, let c): ResumeCard(round: p, course: c)
        }
    }
}

struct ResumeCard: View {
    let round: PausedRound
    let course: Course

    var body: some View {
        let s = round.stats(on: course)
        let played = s.playedIdx.count
        let total = s.range.count
        Color(hex: 0x1A1A19)
            .overlay {
                if let img = PosterCache.image(for: course) {
                    Image(uiImage: img).resizable().scaledToFill()
                }
            }
            .overlay(Color.black.opacity(0.3))
            .overlay(LinearGradient(stops: [.init(color: .clear, location: 0.4),
                                            .init(color: .black.opacity(0.7), location: 1)],
                                    startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .topLeading) {
                HStack(spacing: 8) {
                    Circle().fill(Color.accent).frame(width: 7, height: 7)
                    Text("IN PROGRESS") + Text(" · ").foregroundStyle(Color.accent) + Text(Fmt.dayWord(round.date).uppercased())
                }
                .font(.mono(11)).tracking(1.6).foregroundStyle(Color.white.opacity(0.9))
                .padding(22)
            }
            .overlay(alignment: .bottom) {
                HStack(alignment: .lastTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        (Text(course.name.uppercased()) + Text(" · ") + Text(round.mode.title.uppercased()))
                            .font(.mono(11)).tracking(1.6).foregroundStyle(Color.white.opacity(0.75))
                            .lineLimit(1)
                        Group {
                            if round.onSummary {
                                Text("\(s.score)") + Text(" strokes").foregroundStyle(Color.white.opacity(0.55)).fontWeight(.light)
                            } else {
                                Text("Hole \(round.hole + 1)") + Text(" of \(total)").foregroundStyle(Color.white.opacity(0.55)).fontWeight(.light)
                            }
                        }
                        .font(.inter(40, .medium)).tracking(-1.2).foregroundStyle(Color.white)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    Spacer(minLength: 0)
                    Text(played == 0 ? "NOT STARTED" : "\(Fmt.toPar(s.toPar)) THRU \(played)")
                        .font(.mono(12)).tracking(1.4).foregroundStyle(Color.white.opacity(0.85))
                        .fixedSize()
                }
                .padding(.horizontal, 22).padding(.bottom, 22)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).inset(by: 0.5).stroke(LinearGradient(colors: [.white.opacity(0.5), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.04)), lineWidth: 1))
            .accessibilityElement(children: .combine)
            .accessibilityHint(round.onSummary ? "Opens the round summary" : "Resumes the round")
    }
}

struct PosterCard: View {
    let course: Course
    var body: some View {
        PaperBackground()
            .overlay {
                if let img = PosterCache.image(for: course) {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    Text(course.name.isEmpty ? "Untitled" : course.name)
                        .heroTitle()
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color.ink.opacity(0.35))
                        .padding(24)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).inset(by: 0.5).stroke(LinearGradient(colors: [.white.opacity(0.9), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.04)), lineWidth: 1))
    }
}

struct PaperCard: View {
    let title: String
    var body: some View {
        ZStack {
            PaperBackground()
            VStack(spacing: 10) {
                Image(systemName: "plus").font(.system(size: 28, weight: .light))
                Text(title).font(.inter(17, .medium))
            }
            .foregroundStyle(Color.inkSoft)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.08), radius: 15, y: 14)
    }
}

struct PaperBackground: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: 0xF3F2EF)))
            var y: CGFloat = 8 + 9.5
            while y < size.height {
                var x: CGFloat = 8 + 9.5
                while x < size.width {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 1.3, y: y - 1.3, width: 2.6, height: 2.6)), with: .color(.black.opacity(0.2)))
                    x += 19
                }
                y += 19
            }
        }
    }
}

enum PosterCache {
    private static var cache: [String: UIImage] = [:]
    static func image(for c: Course) -> UIImage? {
        guard let d = c.posterImage else { return nil }
        let key = "\(c.persistentModelID.hashValue)-\(d.count)"
        if let img = cache[key] { return img }
        let img = UIImage(data: d)?.preparingForDisplay() ?? UIImage(data: d)
        cache[key] = img
        return img
    }
}

@Observable
final class MotionTilt {
    var tilt: CGSize = .zero
    private let manager = CMMotionManager()
    private var reference: CMAttitude?

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1 / 30
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let m else { return }
            if self.reference == nil { self.reference = m.attitude.copy() as? CMAttitude }
            let a = m.attitude.copy() as! CMAttitude
            if let r = self.reference { a.multiply(byInverseOf: r) }
            let t = CGSize(width: max(-1, min(1, a.roll / 0.5)), height: max(-1, min(1, a.pitch / 0.5)))
            if abs(t.width - self.tilt.width) > 0.02 || abs(t.height - self.tilt.height) > 0.02 { self.tilt = t }
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        reference = nil
        tilt = .zero
    }
}
