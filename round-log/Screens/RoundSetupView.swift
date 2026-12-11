import SwiftUI

struct HeroHeader<Kicker: View>: View {
    let title: String
    var titleColor: Color = .ink
    @ViewBuilder let kicker: () -> Kicker

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            kicker()
            Text(title).heroTitle().foregroundStyle(titleColor)
                .lineLimit(1).truncationMode(.tail).minimumScaleFactor(0.6)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.2), value: title)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private enum SetupSheet: Identifiable {
    case date
    var id: Self { self }
}

struct RoundSetupView: View {
    let course: Course
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RoundDraft
    @State private var sheet: SetupSheet?
    @State private var playing: RoundDraft?
    @AppStorage("home.index") private var homeIndex = 0
    @Namespace private var startZoom
    @FocusState private var notesFocused: Bool

    init(course: Course) {
        self.course = course
        _draft = State(initialValue: RoundDraft(course: course))
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                LogoMark(size: 28)
                HStack {
                    GlassCircleButton(systemImage: "chevron.left", size: 44, iconSize: 17, label: "Back") { dismiss() }
                    Spacer()
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 44)
            .padding(.bottom, 14)

            HeroHeader(title: course.name) {
                (Text(course.place.uppercased()) + Text(" · ").foregroundStyle(Color.accent) + Text("PAR \(course.totalPar)"))
                    .font(.mono(11)).tracking(1.4).foregroundStyle(Color.label)
            }

            VStack(alignment: .leading, spacing: 0) {
                MonoLabel("SETUP")
                SentenceView(pieces: pieces, size: 29, lineHeight: 1.55)
                    .padding(.top, 16)
                Spacer(minLength: 12)
                TextField("", text: $draft.notes, prompt: Text("Add a note…").foregroundStyle(Color(hex: 0xB3B3AF)))
                    .submitLabel(.done)
                    .font(.inter(16)).foregroundStyle(Color.ink).tint(Color.accent)
                    .focused($notesFocused)
                    .padding(.top, 14)
                    .overlay(alignment: .top) { Hairline() }
            }
            .padding(.horizontal, 22).padding(.top, 26).padding(.bottom, 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .cardBackground(30)
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .offset(y: notesFocused ? -250 : 0)
            .animation(.spring(response: 0.4, dampingFraction: 0.9), value: notesFocused)
            .zIndex(1)

            PrimaryGlassButton(title: "Start round") { start() }
                .modifier(ZoomSource(id: "start", namespace: startZoom, radius: 29))
                .padding(.horizontal, 16)
                .padding(.top, 20)
        }
        .background(Color.bg.ignoresSafeArea())
        .ignoresSafeArea(.keyboard)
        .bottomSheet(item: $sheet) { _ in
            SheetChrome(title: "Date played") {
                DatePicker("Date played", selection: $draft.date, in: ...Date(), displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(Color.accent)
                    .padding(.horizontal, 16).padding(.bottom, 24)
                    .onChange(of: draft.date) { _, _ in
                        Haptics.tick()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { sheet = nil }
                    }
            }
        }
        .fullScreenCover(item: $playing) { d in
            RoundView(draft: d) { outcome in
                playing = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { router.home.removeAll() }
                if outcome == .paused {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { homeIndex = 0 }
                }
            }
            .modifier(ZoomDestination(id: "start", namespace: startZoom))
            .interactiveDismissDisabled()
        }
    }

    private var pieces: [SentencePiece] {
        SetupSentence.pieces(draft, course: course) { sheet = .date }
    }

    private func start() {
        notesFocused = false
        draft.begin()
        Haptics.light()
        playing = draft
    }
}

enum SetupSentence {
    static func pieces(_ draft: RoundDraft, course: Course, onDate: @escaping () -> Void) -> [SentencePiece] {
        var p: [SentencePiece] = []
        let holeOptions: [HolesOption] = course.holes <= 9 ? [.eighteen] : HolesOption.allCases
        let holesWord = course.holes <= 9 ? "9 holes" : draft.holesPlayed.phrase
        p.append(.text("Playing "))
        p.append(.token(holesWord, label: "Holes: \(holesWord). Tap to change") {
            guard holeOptions.count > 1, let i = holeOptions.firstIndex(of: draft.holesPlayed) else { return }
            draft.holesPlayed = holeOptions[(i + 1) % holeOptions.count]
        })
        p.append(.lineBreak)
        p.append(.text("from the "))
        p.append(.token(draft.tees, label: "Tees: \(draft.tees). Tap to change") {
            let t = course.tees.isEmpty ? ["White"] : course.tees
            let i = t.firstIndex(of: draft.tees) ?? -1
            draft.tees = t[(i + 1) % t.count]
        })
        p.append(.text(" tees,"))
        p.append(.lineBreak)
        p.append(.token(Fmt.dayWord(draft.date), label: "Date: \(Fmt.dayWord(draft.date)). Tap to change") { onDate() })
        let conds = draft.conditions.isEmpty ? [Condition.sunny] : draft.conditions
        for (n, c) in conds.enumerated() {
            p.append(.text(", "))
            p.append(.token(c.word, label: "Condition: \(c.word). Tap to change") { cycleCondition(draft, n) })
        }
        p.append(.text("."))
        if conds.count < Condition.allCases.count {
            p.append(.text(" "))
            p.append(.add("condition+", label: "Add another condition") {
                var cur = draft.conditions.isEmpty ? [.sunny] : draft.conditions
                if let f = Condition.allCases.first(where: { !cur.contains($0) }) { cur.append(f) }
                draft.conditions = cur
                Haptics.tick()
            })
        }
        p.append(.lineBreak)
        p.append(.text("A "))
        p.append(.token(draft.roundType.rawValue, label: "Round type: \(draft.roundType.rawValue). Tap to change") {
            let all = RoundType.allCases
            draft.roundType = all[(all.firstIndex(of: draft.roundType)! + 1) % all.count]
        })
        p.append(.text(" round,"))
        p.append(.lineBreak)
        p.append(.text("scoring in "))
        p.append(.token(draft.mode.title, label: "Mode: \(draft.mode.title). Tap to change") {
            draft.mode = draft.mode == .zen ? .deep : .zen
        })
        p.append(.text(" mode."))
        return p
    }

    private static func cycleCondition(_ draft: RoundDraft, _ n: Int) {
        var cur = draft.conditions.isEmpty ? [Condition.sunny] : draft.conditions
        let free = Condition.allCases.filter { $0 == cur[n] || !cur.contains($0) }
        let at = free.firstIndex(of: cur[n]) ?? 0
        if at == free.count - 1 && cur.count > 1 { cur.remove(at: n) } else { cur[n] = free[(at + 1) % free.count] }
        draft.conditions = cur
    }

}

struct EditRoundSheet: View {
    @Bindable var draft: RoundDraft
    @State private var pickingDate = false
    @FocusState private var notesFocused: Bool

    var body: some View {
        SheetChrome(title: "Edit round") {
            VStack(alignment: .leading, spacing: 0) {
                SentenceView(pieces: SetupSentence.pieces(draft, course: draft.course) {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { pickingDate.toggle() }
                }, size: 24, lineHeight: 1.55)
                if pickingDate {
                    DatePicker("Date played", selection: $draft.date, in: ...Date(), displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        .tint(Color.accent)
                        .padding(.top, 8)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                        .onChange(of: draft.date) { _, _ in
                            Haptics.tick()
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.9).delay(0.2)) { pickingDate = false }
                        }
                }
                TextField("", text: $draft.notes, prompt: Text("Add a note…").foregroundStyle(Color(hex: 0xB3B3AF)))
                    .submitLabel(.done)
                    .font(.inter(16)).foregroundStyle(Color.ink).tint(Color.accent)
                    .focused($notesFocused)
                    .padding(.top, 14)
                    .overlay(alignment: .top) { Hairline() }
                    .padding(.top, 18)
            }
            .padding(.horizontal, 22).padding(.vertical, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground(24)
            .padding(.horizontal, 16).padding(.bottom, 26)
        }
    }
}
