import PhotosUI
import SwiftData
import SwiftUI

struct CourseEditorView: View {
    let course: Course?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Course.order) private var courses: [Course]

    @State private var name = ""
    @State private var place = ""
    @State private var holes = 18
    @State private var pars: [Int] = Array(repeating: 4, count: 18)
    @State private var tees: [String] = [""]
    @State private var image: Data?
    @State private var photo: PhotosPickerItem?
    @State private var confirmDelete = false
    @State private var loaded = false

    private var isEdit: Bool { course != nil }

    var body: some View {
        VStack(spacing: 0) {
            HeroHeader(title: name.isEmpty ? "Untitled" : name, titleColor: name.isEmpty ? Color(hex: 0xC4C4C0) : .ink) {
                MonoLabel(isEdit ? "EDIT COURSE" : "NEW COURSE", size: 11, tracking: 1.4)
            }

            ScrollView {
                VStack(spacing: 12) {
                    sentenceCard
                    parCard
                    imageRow
                    if isEdit {
                        MonoButton(title: "DELETE COURSE", color: .danger) { confirmDelete = true }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 20)
                .padding(.bottom, 110)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.bg.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            PrimaryGlassButton(title: isEdit ? "Save changes" : "Add course", enabled: canSave) { save() }
                .disabled(!canSave)
                .padding(.horizontal, 16)
                .padding(.bottom, 0)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onAppear(perform: load)
        .onChange(of: photo) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self), let ui = UIImage(data: data) {
                    image = ui.resizedForPoster().jpegData(compressionQuality: 0.85)
                }
            }
        }
        .confirmationDialog("Delete \(name.isEmpty ? "this course" : name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete course and its rounds", role: .destructive) { delete() }
        } message: {
            Text("Every round played here is deleted too. This can't be undone.")
        }
    }

    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }

    private var sentenceCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            MonoLabel("COURSE")
            SentenceView(pieces: sentence, size: 26, lineHeight: 1.5, tracking: -0.5)
                .padding(.top, 12)
        }
        .padding(.horizontal, 22).padding(.top, 22).padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground(30)
    }

    private var sentence: [SentencePiece] {
        var p: [SentencePiece] = [
            .text("Called "),
            .view(AnyView(InlineField(text: $name, placeholder: "course name", size: 26))),
            .view(AnyView(punct(",")), glue: true),
            .lineBreak,
            .text("in "),
            .view(AnyView(InlineField(text: $place, placeholder: "city, region", size: 26))),
            .view(AnyView(punct(".")), glue: true),
            .lineBreak,
            .token("\(holes) holes", label: "\(holes) holes. Tap to change") { withAnimation(.logSpring) { holes = holes == 18 ? 9 : 18 } },
            .text(", par "),
            .view(AnyView(Text("\(pars.prefix(holes).reduce(0, +))").font(.inter(26, .medium)).tracking(-0.5).foregroundStyle(Color.ink))),
            .text("."),
            .lineBreak,
            .text("Tees:")
        ]
        for k in tees.indices {
            p.append(.lineBreak)
            p.append(.view(AnyView(InlineField(text: Binding(get: { k < tees.count ? tees[k] : "" }, set: { if k < tees.count { tees[k] = $0 } }),
                                               placeholder: "tee name", size: 26, onCommit: { dropEmptyTee(k) }))))
            if k == tees.count - 1 && tees.count < 6 && tees.allSatisfy({ !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                p.append(.text(" "))
                p.append(.add("tee+", label: "Add a tee") { tees.append(""); Haptics.tick() })
            }
        }
        return p
    }

    private func punct(_ s: String) -> some View {
        Text(s).font(.inter(26, .light)).foregroundStyle(Color.inkSoft)
    }

    private var parCard: some View {
        let ps = Array(pars.prefix(holes))
        let split = holes == 18 ? "OUT \(ps.prefix(9).reduce(0, +)) · IN \(ps.suffix(9).reduce(0, +))" : "TOTAL \(ps.reduce(0, +))"
        return VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                MonoLabel("PAR BY HOLE")
                Spacer()
                MonoLabel(split, size: 10.5, tracking: 1.2)
            }
            .padding(.horizontal, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 9), spacing: 6) {
                ForEach(0..<holes, id: \.self) { k in
                    Button {
                        pars[k] = pars[k] >= 5 ? 3 : pars[k] + 1
                        Haptics.tick()
                    } label: {
                        VStack(spacing: 2) {
                            Text("\(k + 1)").font(.mono(9)).foregroundStyle(Color(hex: 0x9A9A96))
                            Text("\(pars[k])").font(.inter(19, .medium)).foregroundStyle(Color.ink)
                                .contentTransition(.numericText(value: Double(pars[k])))
                        }
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white))
                    }
                    .buttonStyle(PressScaleStyle(scale: 0.92))
                    .accessibilityLabel("Hole \(k + 1), par \(pars[k]). Tap to change")
                }
            }
            .animation(.logSpring, value: holes)
        }
        .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 16)
        .cardBackground(30)
    }

    private var imageRow: some View {
        HStack(spacing: 14) {
            ZStack {
                Color(hex: 0xE2E2DF)
                if let image, let ui = UIImage(data: image) {
                    Image(uiImage: ui).resizable().scaledToFill()
                }
            }
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.black.opacity(0.06), lineWidth: 1))
            VStack(alignment: .leading, spacing: 2) {
                Text("Card image").font(.inter(16)).foregroundStyle(Color.ink)
                Text(image == nil ? "Shown on the Home stack. Optional" : "Shown on the Home stack").font(.inter(13)).foregroundStyle(Color.muted)
            }
            Spacer()
            PhotosPicker(selection: $photo, matching: .images) {
                Text(image == nil ? "CHOOSE" : "CHANGE").font(.mono(12)).tracking(1.6).foregroundStyle(Color.ink)
                    .padding(.horizontal, 6).frame(height: 44)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .cardBackground(22)
    }

    private func dropEmptyTee(_ k: Int) {
        guard k < tees.count, tees[k].trimmingCharacters(in: .whitespaces).isEmpty, tees.count > 1 else { return }
        tees.remove(at: k)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let c = course else { return }
        name = c.name; place = c.place; holes = c.holes
        pars = c.pars.count >= 18 ? c.pars : c.pars + Array(repeating: 4, count: 18 - c.pars.count)
        tees = c.tees.isEmpty ? [""] : c.tees
        image = c.posterImage
    }

    private func save() {
        let cleanTees = tees.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let finalTees = cleanTees.isEmpty ? ["White"] : cleanTees
        if let c = course {
            var yards: [String: [Int]] = [:]
            let old = c.tees
            for (k, t) in finalTees.enumerated() {
                if let y = c.yardsByTee[t] { yards[t] = y } else if k < old.count, let y = c.yardsByTee[old[k]] { yards[t] = y }
            }
            c.name = name.trimmingCharacters(in: .whitespaces)
            c.place = place.trimmingCharacters(in: .whitespaces)
            c.holes = holes
            c.pars = pars
            c.tees = finalTees
            c.yardsByTee = yards
            c.posterImage = image
        } else {
            let c = Course(name: name.trimmingCharacters(in: .whitespaces), place: place.trimmingCharacters(in: .whitespaces), holes: holes, pars: pars, tees: finalTees, posterImage: image, order: (courses.map(\.order).max() ?? -1) + 1)
            context.insert(c)
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }

    private func delete() {
        guard let c = course else { return }
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            context.delete(c)
            try? context.save()
        }
    }
}

extension UIImage {
    func resizedForPoster(maxSide: CGFloat = 1200) -> UIImage {
        let scale = min(1, maxSide / max(size.width, size.height))
        guard scale < 1 else { return self }
        let s = CGSize(width: size.width * scale, height: size.height * scale)
        return UIGraphicsImageRenderer(size: s).image { _ in draw(in: CGRect(origin: .zero, size: s)) }
    }
}

struct ManageCoursesView: View {
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Course.order) private var courses: [Course]

    var body: some View {
        VStack(spacing: 0) {
            HeroHeader(title: "Courses") {
                MonoLabel("\(courses.count) COURSE\(courses.count == 1 ? "" : "S")", size: 11, tracking: 1.4)
            }
            ScrollView {
                VStack(spacing: 9) {
                    ForEach(courses) { c in
                        Button { router.path.append(.editCourse(c)) } label: {
                            HStack(spacing: 14) {
                                ZStack {
                                    Color(hex: 0xE2E2DF)
                                    if let img = PosterCache.image(for: c) { Image(uiImage: img).resizable().scaledToFill() }
                                }
                                .frame(width: 52, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.name).font(.inter(16, .medium)).foregroundStyle(Color.ink)
                                    Text("\(c.place) · par \(c.totalPar)").font(.inter(13)).foregroundStyle(Color.muted)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(hex: 0xA3A39F))
                            }
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .cardBackground(16)
                        }
                        .buttonStyle(PressScaleStyle(scale: 0.98))
                    }
                    MonoButton(title: "ADD COURSE") { router.path.append(.newCourse) }
                }
                .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 40)
            }
        }
        .background(Color.bg.ignoresSafeArea())
    }
}
