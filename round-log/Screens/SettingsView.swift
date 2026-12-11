import PhotosUI
import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(Router.self) private var router
    @Environment(AuthStore.self) private var auth
    @Query(sort: \Course.order) private var courses: [Course]
    @Query(sort: \Round.date) private var rounds: [Round]

    @AppStorage(SettingsKey.name) private var name = ""
    @AppStorage(SettingsKey.handicap) private var handicap = ""
    @AppStorage(SettingsKey.defaultMode) private var defaultMode = Mode.zen.rawValue
    @AppStorage(SettingsKey.defaultTees) private var defaultTees = "White"
    @AppStorage(SettingsKey.distanceUnit) private var unit = DistanceUnit.yards.rawValue
    @AppStorage(SettingsKey.trackPutts) private var putts = true
    @AppStorage(SettingsKey.trackTee) private var tee = true
    @AppStorage(SettingsKey.trackApproach) private var approach = true
    @AppStorage(SettingsKey.trackYards) private var yards = true
    @AppStorage(SettingsKey.trackPenalties) private var penalties = true
    @AppStorage(SettingsKey.haptics) private var haptics = true
    @AppStorage(SettingsKey.keepAwake) private var awake = true
    @State private var sync = Sync.shared
    @State private var unsynced = 0

    @State private var editing: Field?
    @State private var draftText = ""
    @State private var exportURL: URL?
    @State private var confirmSignOut = false
    @State private var pickingPhoto = false
    @State private var pickedItem: PhotosPickerItem?
    @State private var cropping: CropJob?
    @State private var confirmRemovePhoto = false

    struct CropJob: Identifiable {
        let id = UUID()
        let image: UIImage
        let crop: PhotoCrop
    }

    enum Field { case name, handicap }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                section("PROFILE") {
                    photoRow.row(first: true)
                    valueRow("Name", name.isEmpty ? "Not set" : name) { draftText = name; editing = .name }.row()
                    valueRow("Handicap index", handicap.isEmpty ? "Not set" : handicap) { draftText = handicap; editing = .handicap }.row()
                }
                section("ROUNDS") {
                    picker("Default mode", $defaultMode, Mode.allCases.map { ($0.title, $0.rawValue) }).row(first: true)
                    picker("Default tees", $defaultTees, teeOptions.map { ($0, $0) }).row()
                    picker("Distance", $unit, DistanceUnit.allCases.map { ($0.title, $0.rawValue) }).row()
                }
                section("DEEP MODE STATS", foot: "Strokes are always tracked. Turn off anything you don’t want to enter on each hole.") {
                    toggle("Putts", $putts).row(first: true)
                    toggle("Tee shot result", $tee).row()
                    toggle("Approach result", $approach).row()
                    toggle("Approach yardage", $yards).row()
                    toggle("Penalties", $penalties).row()
                }
                section("ON THE COURSE") {
                    toggle("Haptics", $haptics).row(first: true)
                    toggle("Keep screen awake", $awake).row()
                }
                section("COURSES & DATA", foot: sync.problem ?? "Rounds sync to your account whenever there's a connection.") {
                    NavigationLink(value: Route.manageCourses) {
                        HStack {
                            rowLabel("Manage courses", "\(courses.count)")
                            chevron
                        }
                    }
                    .tint(Color.ink)
                    .row(first: true)
                    if let url = exportURL {
                        ShareLink(item: url) { rowLabel("Export rounds", "CSV") }.tint(Color.ink).row()
                    }
                    Button { sync.request() } label: { rowLabel("Sync", syncStatus) }.tint(Color.ink).row()
                }
                if auth.user != nil {
                    VStack(spacing: 0) {
                        Button(role: .destructive) { confirmSignOut = true } label: {
                            Text("Sign out").font(.inter(16)).foregroundStyle(Color(hex: 0xC4352B))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .row(first: true)
                    }
                    .cardSurface()
                    .padding(.top, 28)
                }
                Text("round-log · version 0.1").font(.inter(13)).foregroundStyle(Color(hex: 0xA3A39F))
                    .frame(maxWidth: .infinity).padding(.top, 20)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(Color.bg.ignoresSafeArea())
        .tint(Color.ink)
        .tabBarClearance()
        .navigationTitle("Settings")
        .toolbarTitleDisplayMode(.inlineLarge)
        .onAppear { exportURL = CSVExport.write(rounds: rounds) }
        .onChange(of: rounds.count) { _, _ in exportURL = CSVExport.write(rounds: rounds) }
        .alert(editing == .name ? "Name" : "Handicap index", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField(editing == .name ? "Your name" : "e.g. 18.4", text: $draftText)
                .keyboardType(editing == .handicap ? .decimalPad : .default)
            Button("Save") {
                let t = draftText.trimmingCharacters(in: .whitespaces)
                if editing == .name { name = t } else {
                    handicap = Double(t.replacingOccurrences(of: ",", with: ".")).map { String(format: "%.1f", $0) } ?? ""
                }
                editing = nil
                sync.profileChanged()
            }
            Button("Cancel", role: .cancel) { editing = nil }
        }
        .photosPicker(isPresented: $pickingPhoto, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    cropping = CropJob(image: img.downscaled(maxSide: 2048), crop: PhotoCrop())
                }
                pickedItem = nil
            }
        }
        .fullScreenCover(item: $cropping) { job in
            PhotoCropView(image: job.image, crop: job.crop) { crop in
                ProfilePhoto.shared.set(original: job.image, crop: crop)
                sync.profileChanged(photo: true)
                cropping = nil
            } onCancel: {
                cropping = nil
            }
        }
        .confirmationDialog("Remove your photo?", isPresented: $confirmRemovePhoto, titleVisibility: .visible) {
            Button("Remove photo", role: .destructive) { ProfilePhoto.shared.remove(); sync.profileChanged(photo: true) }
        }
        .confirmationDialog("Sign out?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) {
                Task {
                    let left = await sync.flush()
                    if left > 0 { unsynced = left } else { await signOut() }
                }
            }
        } message: {
            Text("Your rounds stay in your account and leave this iPhone.")
        }
        .alert("\(unsynced) change\(unsynced == 1 ? "" : "s") haven't synced", isPresented: Binding(get: { unsynced > 0 }, set: { if !$0 { unsynced = 0 } })) {
            Button("Sign out anyway", role: .destructive) { Task { await signOut() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Signing out now deletes them. Connect to the internet and they'll sync first.")
        }
    }

    private var syncStatus: String {
        if sync.pending > 0 { return "\(sync.pending) waiting" }
        guard let t = sync.lastSynced else { return "Not yet" }
        return t.formatted(.relative(presentation: .named))
    }

    private func signOut() async {
        sync.wipe()
        PausedRounds.shared.removeAll()
        ProfilePhoto.shared.remove()
        await auth.signOut()
    }

    @ViewBuilder private var photoRow: some View {
        let photo = ProfilePhoto.shared
        let label = HStack(spacing: 14) {
            AvatarView(name: name, size: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text("Profile photo").font(.inter(16)).foregroundStyle(Color.ink)
                if photo.avatar == nil {
                    Text("Choose a photo").font(.inter(13)).foregroundStyle(Color.muted)
                }
            }
            Spacer()
            chevron
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())

        if photo.avatar == nil {
            Button { pickingPhoto = true } label: { label }
                .tint(Color.ink)
                .accessibilityLabel("Profile photo, none set")
                .accessibilityHint("Choose a photo")
        } else {
            Menu {
                if let original = photo.original {
                    Button { cropping = CropJob(image: original, crop: photo.crop) } label: {
                        Label("Adjust position", systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                    }
                }
                Button { pickingPhoto = true } label: { Label("Choose new photo", systemImage: "photo") }
                Button(role: .destructive) { confirmRemovePhoto = true } label: { Label("Remove photo", systemImage: "trash") }
            } label: { label }
                .tint(Color.ink)
                .accessibilityLabel("Profile photo")
        }
    }

    private var teeOptions: [String] {
        var seen: [String] = []
        for t in courses.flatMap(\.tees) + ["Black", "Blue", "White", "Gold", "Red"] where !seen.contains(t) { seen.append(t) }
        if !seen.contains(defaultTees) { seen.insert(defaultTees, at: 0) }
        return seen
    }

    private func section<C: View>(_ title: String, foot: String = "", @ViewBuilder _ rows: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MonoLabel(title, size: 11.5, tracking: 1.2)
                .padding(.horizontal, 16).padding(.bottom, 8)
            VStack(spacing: 0) { rows() }
                .cardSurface()
            if !foot.isEmpty {
                Text(foot).font(.inter(13)).foregroundStyle(Color.muted)
                    .padding(.horizontal, 16).padding(.top, 8)
            }
        }
        .padding(.top, 22)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color(hex: 0xBDBDB9))
    }

    private func rowLabel(_ label: String, _ value: String) -> some View {
        LabeledContent {
            Text(value).font(.inter(15)).foregroundStyle(Color.muted)
        } label: {
            Text(label).font(.inter(16)).foregroundStyle(Color.ink)
        }
    }

    private func valueRow(_ label: String, _ value: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                rowLabel(label, value)
                chevron
            }
        }
        .tint(Color.ink)
    }

    private func picker(_ label: String, _ selection: Binding<String>, _ options: [(String, String)]) -> some View {
        HStack {
            Text(label).font(.inter(16)).foregroundStyle(Color.ink)
            Spacer(minLength: 8)
            Picker(label, selection: selection) {
                ForEach(options, id: \.1) { Text($0.0).tag($0.1) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .tint(Color.muted)
            .padding(.trailing, -10)
        }
        .onChange(of: selection.wrappedValue) { _, _ in Haptics.tick() }
    }

    private func toggle(_ label: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) { Text(label).font(.inter(16)).foregroundStyle(Color.ink) }
            .tint(Color(hex: 0x1A1A1A))
    }
}

enum CSVExport {
    static func write(rounds: [Round]) -> URL? {
        var lines = ["date,course,tees,holes,mode,type,conditions,score,to_par,out,in,putts,fairways_hit,fairway_chances,gir,penalties,notes"]
        let df = ISO8601DateFormatter()
        df.formatOptions = [.withFullDate]
        func esc(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        for r in rounds.sorted(by: { $0.date < $1.date }) {
            let s = r.stats
            let cols: [String] = [
                df.string(from: r.date), esc(r.course?.name ?? ""), esc(r.tees), r.holesPlayed.short, r.mode.rawValue, r.roundType.rawValue,
                esc(r.conditions.map(\.rawValue).joined(separator: " ")), "\(s.score)", "\(s.toPar)",
                s.out.map(String.init) ?? "", s.inn.map(String.init) ?? "", s.putts.map(String.init) ?? "",
                r.mode == .deep ? "\(s.firHit)" : "", r.mode == .deep ? "\(s.teeHoles.count)" : "",
                r.mode == .deep ? "\(s.gir)" : "", "\(s.penalties)", esc(r.notes)
            ]
            lines.append(cols.joined(separator: ","))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("round-log rounds.csv")
        do {
            try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch { return nil }
    }
}

private extension View {
    func row(first: Bool = false) -> some View {
        self.frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .overlay(alignment: .top) {
                if !first { Hairline().padding(.leading, 16) }
            }
    }
}
