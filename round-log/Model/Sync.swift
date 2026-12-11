import Foundation
import Network
import Supabase
import SwiftData
import UIKit

@MainActor
@Observable
final class Sync {
    static let shared = Sync()

    private(set) var pending = 0
    private(set) var lastSynced = UserDefaults.standard.object(forKey: Keys.lastSynced) as? Date
    private(set) var problem: String?

    private var context: ModelContext?
    private var userID: String?
    private var outbox: [String: Pending] = [:]
    private var running = false
    private var again = false
    private var debounce: Task<Void, Never>?
    private var quiet = false
    private let monitor = NWPathMonitor()
    private static let pageSize = 500
    static let keepPerType = 20
    private static let roundSelect = "*, round_conditions(*), round_holes(*, round_hole_penalties(*))"

    private enum Keys {
        static let outbox = "sync.outbox"
        static let owner = "sync.owner"
        static let lastSynced = "sync.lastSynced"
        static func cursor(_ table: String, _ user: String) -> String { "sync.cursor.\(table).\(user)" }
        static let profileUpdatedAt = "sync.profile.updatedAt"
        static let profileDirty = "sync.profile.dirty"
        static let photoDirty = "sync.profile.photoDirty"
    }

    private var folder: String? { userID?.lowercased() }
    private var posterQueue: [UUID] = []

    struct Pending: Codable {
        enum Kind: String, Codable { case course, round }
        var kind: Kind
        var id: UUID
        var at: Date
        var deleted = false
        var courseID: UUID?
        var key: String { Self.key(kind, id) }
        static func key(_ kind: Kind, _ id: UUID) -> String { "\(kind.rawValue):\(id.uuidString)" }
    }

    func attach(_ context: ModelContext) {
        self.context = context
        if let data = UserDefaults.standard.data(forKey: Keys.outbox),
           let list = try? JSONDecoder().decode([Pending].self, from: data) {
            outbox = Dictionary(list.map { ($0.key, $0) }, uniquingKeysWith: { $1 })
        }
        pending = outbox.count
        fixDuplicateIDs()
        trim()
        NotificationCenter.default.addObserver(forName: ModelContext.willSave, object: context, queue: nil) { _ in
            MainActor.assumeIsolated { Sync.shared.record() }
        }
        monitor.pathUpdateHandler = { path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in Sync.shared.request() }
        }
        monitor.start(queue: .main)
    }

    func start(userID: String) {
        self.userID = userID
        let d = UserDefaults.standard
        if d.string(forKey: Keys.owner) != userID, let c = context {
            let now = Date()
            for course in (try? c.fetch(FetchDescriptor<Course>())) ?? [] { enqueue(Pending(kind: .course, id: course.uuid, at: now)) }
            for round in (try? c.fetch(FetchDescriptor<Round>())) ?? [] { enqueue(Pending(kind: .round, id: round.uuid, at: now)) }
            persist()
            d.set(userID, forKey: Keys.owner)
        }
        request()
    }

    func request(after delay: Double = 0) {
        debounce?.cancel()
        debounce = Task {
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            guard !Task.isCancelled else { return }
            await run()
        }
    }

    func flush() async -> Int {
        if userID != nil, (try? await supabase.auth.session) != nil { _ = await push() }
        return outbox.count
    }

    func wipe() {
        quiet = true
        defer { quiet = false }
        if let c = context {
            try? c.delete(model: Round.self)
            try? c.delete(model: Course.self)
            try? c.save()
        }
        let d = UserDefaults.standard
        if let u = userID {
            d.removeObject(forKey: Keys.cursor("courses", u))
            d.removeObject(forKey: Keys.cursor("rounds", u))
        }
        for k in [Keys.outbox, Keys.owner, Keys.lastSynced, Keys.profileUpdatedAt, Keys.profileDirty, Keys.photoDirty,
                  SettingsKey.name, SettingsKey.handicap] { d.removeObject(forKey: k) }
        outbox = [:]
        posterQueue = []
        pending = 0
        lastSynced = nil
        problem = nil
        userID = nil
    }

    private func record() {
        guard !quiet, let c = context else { return }
        let now = Date()
        for m in c.insertedModelsArray + c.changedModelsArray {
            if let course = m as? Course { enqueue(Pending(kind: .course, id: course.uuid, at: now)) }
            if let round = m as? Round { enqueue(Pending(kind: .round, id: round.uuid, at: now)) }
        }
        for m in c.deletedModelsArray {
            if let course = m as? Course { enqueue(Pending(kind: .course, id: course.uuid, at: now, deleted: true)) }
            if let round = m as? Round { enqueue(Pending(kind: .round, id: round.uuid, at: now, deleted: true, courseID: round.course?.uuid)) }
        }
        persist()
        request(after: 1)
    }

    private func enqueue(_ p: Pending) {
        var p = p
        if p.courseID == nil { p.courseID = outbox[p.key]?.courseID }
        outbox[p.key] = p
    }

    private func persist() {
        pending = outbox.count
        UserDefaults.standard.set(try? JSONEncoder().encode(Array(outbox.values)), forKey: Keys.outbox)
    }

    private func run() async {
        guard let userID, context != nil else { return }
        if running { again = true; return }
        running = true
        defer {
            running = false
            if again { again = false; request() }
        }
        do {
            _ = try await supabase.auth.session
        } catch {
            problem = error is URLError ? nil : "Sign in again to sync."
            return
        }
        guard await push() else { return }
        do {
            try await pull("courses", select: "*, course_tees(*, course_hole_yards(number, yards)), course_holes(*)", user: userID, apply: apply(courses:))
            try await downloadPosters()
            try await pull("rounds", select: Self.roundSelect, user: userID, apply: apply(rounds:))
            try await syncProfile()
            lastSynced = Date()
            UserDefaults.standard.set(lastSynced, forKey: Keys.lastSynced)
        } catch {
            if !(error is URLError) { problem = "Couldn't download changes. \(error.localizedDescription)" }
        }
    }

    private func push() async -> Bool {
        var rejected: [String] = []
        let order: (Pending) -> (Int, Date) = { ($0.kind == .course ? 0 : 1, $0.at) }
        for p in outbox.values.sorted(by: { order($0) < order($1) }) {
            do {
                switch p.kind {
                case .course:
                    let c = p.deleted ? nil : course(p.id)
                    let path = "\(folder ?? "")/\(p.id.uuidString.lowercased()).jpg"
                    if let data = c?.posterImage {
                        _ = try await supabase.storage.from("posters").upload(path, data: data, options: FileOptions(contentType: "image/jpeg", upsert: true))
                    } else {
                        _ = try? await supabase.storage.from("posters").remove(paths: [path])
                    }
                    try await supabase.rpc("save_course", params: ["course": c.map(CoursePayload.init) ?? CoursePayload(tombstone: p)]).execute()
                case .round:
                    if p.deleted {
                        if let cid = p.courseID {
                            try await supabase.rpc("save_round", params: ["round": RoundPayload(tombstone: p, courseID: cid)]).execute()
                        }
                    } else if let r = round(p.id), let payload = RoundPayload(r) {
                        try await supabase.rpc("save_round", params: ["round": payload]).execute()
                    }
                }
                if outbox[p.key]?.at == p.at { outbox[p.key] = nil }
            } catch is URLError {
                persist()
                return false
            } catch let e as PostgrestError {
                rejected.append(e.message)
            } catch let e as StorageError {
                rejected.append(e.message)
            } catch {
                problem = "Sign in again to sync."
                persist()
                return false
            }
        }
        persist()
        problem = rejected.first.map { "\(rejected.count) change\(rejected.count == 1 ? "" : "s") couldn't sync. \($0)" }
        return true
    }

    private func pull<Row: Pulled>(_ table: String, select: String, user: String, apply: ([Row]) -> Void) async throws {
        let key = Keys.cursor(table, user)
        var cursor = UserDefaults.standard.string(forKey: key) ?? "1970-01-01T00:00:00Z"
        while true {
            let rows: [Row] = try await supabase.from(table).select(select)
                .gt("server_updated_at", value: cursor)
                .order("server_updated_at")
                .limit(Self.pageSize)
                .execute().value
            apply(rows)
            guard let last = rows.last else { return }
            cursor = last.server_updated_at.replacingOccurrences(of: "+00:00", with: "Z")
            UserDefaults.standard.set(cursor, forKey: key)
            if rows.count < Self.pageSize { return }
        }
    }

    private func apply(courses rows: [CourseRow]) {
        guard let c = context, !rows.isEmpty else { return }
        quiet = true
        defer { quiet = false }
        for row in rows where outbox[Pending.key(.course, row.id)] == nil {
            let existing = course(row.id)
            if row.deleted_at != nil {
                if let existing { c.delete(existing) }
                continue
            }
            let course = existing ?? {
                let n = Course(name: row.name, place: row.place, pars: [], tees: [])
                n.uuid = row.id
                c.insert(n)
                return n
            }()
            row.write(to: course)
            if row.has_poster { posterQueue.append(row.id) }
        }
        try? c.save()
    }

    private func downloadPosters() async throws {
        guard let folder else { return }
        while let id = posterQueue.first {
            let data = try await supabase.storage.from("posters").download(path: "\(folder)/\(id.uuidString.lowercased()).jpg")
            posterQueue.removeFirst()
            guard let c = course(id), outbox[Pending.key(.course, id)] == nil else { continue }
            quiet = true
            c.posterImage = data
            try? context?.save()
            quiet = false
        }
    }

    func profileChanged(photo: Bool = false) {
        let d = UserDefaults.standard
        d.set(Date(), forKey: Keys.profileUpdatedAt)
        d.set(true, forKey: Keys.profileDirty)
        if photo { d.set(true, forKey: Keys.photoDirty) }
        request(after: 1)
    }

    private func syncProfile() async throws {
        guard let folder else { return }
        let d = UserDefaults.standard
        if d.bool(forKey: Keys.profileDirty) { return try await pushProfile(folder, photo: d.bool(forKey: Keys.photoDirty)) }
        let rows: [ProfileRow] = try await supabase.from("profiles").select().execute().value
        guard let row = rows.first else { return try await pushProfile(folder, photo: true) }
        guard row.updated_at > (d.object(forKey: Keys.profileUpdatedAt) as? Date ?? .distantPast) else { return }
        if row.has_photo {
            let data = try await supabase.storage.from("avatars").download(path: "\(folder)/original.jpg")
            if let image = UIImage(data: data) {
                ProfilePhoto.shared.set(original: image, crop: PhotoCrop(scale: CGFloat(row.photo_crop_scale ?? 1), x: CGFloat(row.photo_crop_x ?? 0), y: CGFloat(row.photo_crop_y ?? 0)))
            }
        } else {
            ProfilePhoto.shared.remove()
        }
        d.set(row.name, forKey: SettingsKey.name)
        d.set(row.handicap.map { String(format: "%.1f", $0) } ?? "", forKey: SettingsKey.handicap)
        d.set(row.updated_at, forKey: Keys.profileUpdatedAt)
    }

    private func pushProfile(_ folder: String, photo: Bool) async throws {
        let d = UserDefaults.standard
        let stamp = d.object(forKey: Keys.profileUpdatedAt) as? Date ?? Date()
        let p = ProfilePhoto.shared
        if photo {
            let path = "\(folder)/original.jpg"
            if let data = p.original?.jpegData(compressionQuality: 0.9) {
                _ = try await supabase.storage.from("avatars").upload(path, data: data, options: FileOptions(contentType: "image/jpeg", upsert: true))
            } else {
                _ = try? await supabase.storage.from("avatars").remove(paths: [path])
            }
        }
        let handicap = Double((d.string(forKey: SettingsKey.handicap) ?? "").replacingOccurrences(of: ",", with: "."))
        try await supabase.from("profiles").upsert(ProfileRow(
            id: folder, name: d.string(forKey: SettingsKey.name) ?? "",
            handicap: handicap.map { min(99.9, max(-99.9, $0)) },
            photo_crop_scale: p.original == nil ? nil : Double(p.crop.scale),
            photo_crop_x: p.original == nil ? nil : Double(p.crop.x),
            photo_crop_y: p.original == nil ? nil : Double(p.crop.y),
            has_photo: p.original != nil, updated_at: stamp), returning: .minimal).execute()
        guard (d.object(forKey: Keys.profileUpdatedAt) as? Date) == stamp else { return }
        d.set(stamp, forKey: Keys.profileUpdatedAt)
        d.set(false, forKey: Keys.profileDirty)
        d.set(false, forKey: Keys.photoDirty)
    }

    private func apply(rounds rows: [RoundRow]) {
        guard let c = context, !rows.isEmpty else { return }
        quiet = true
        defer { quiet = false }
        for row in rows where outbox[Pending.key(.round, row.id)] == nil {
            let existing = round(row.id)
            if row.deleted_at != nil {
                if let existing { c.delete(existing) }
                continue
            }
            guard let course = course(row.course_id) else { continue }
            let round = existing ?? {
                let n = Round(course: course, date: row.played_at, tees: row.tees, holesPlayed: .eighteen, conditions: [], mode: .zen, roundType: .casual, notes: "", holes: [])
                n.uuid = row.id
                c.insert(n)
                return n
            }()
            row.write(to: round, course: course)
        }
        try? c.save()
    }

    private func trim() {
        guard let c = context, let all = try? c.fetch(FetchDescriptor<Round>(sortBy: [SortDescriptor(\.date, order: .reverse)])) else { return }
        quiet = true
        defer { quiet = false }
        var count: [String: Int] = [:]
        var changed = false
        for r in all {
            count[r.roundTypeRaw, default: 0] += 1
            guard count[r.roundTypeRaw]! > Self.keepPerType, outbox[Pending.key(.round, r.uuid)] == nil else { continue }
            c.delete(r)
            changed = true
        }
        if changed { try? c.save() }
    }

    func loadOlder(course: UUID?, mode: Mode?, limit: Int = 20) async throws -> Int {
        guard let c = context else { return 0 }
        let local = ((try? c.fetch(FetchDescriptor<Round>())) ?? []).map(\.uuid.uuidString)
        var q = supabase.from("rounds").select(Self.roundSelect).is("deleted_at", value: nil)
        if !local.isEmpty { q = q.not("id", operator: .in, value: "(\(local.joined(separator: ",")))") }
        if let course { q = q.eq("course_id", value: course.uuidString) }
        if let mode { q = q.eq("mode", value: mode.rawValue) }
        let rows: [RoundRow] = try await q.order("played_at", ascending: false).limit(limit).execute().value
        apply(rounds: rows)
        return rows.count
    }

    private func course(_ id: UUID) -> Course? {
        try? context?.fetch(FetchDescriptor<Course>(predicate: #Predicate { $0.uuid == id })).first
    }

    private func round(_ id: UUID) -> Round? {
        try? context?.fetch(FetchDescriptor<Round>(predicate: #Predicate { $0.uuid == id })).first
    }

    private func fixDuplicateIDs() {
        guard let c = context else { return }
        quiet = true
        defer { quiet = false }
        var seen = Set<UUID>()
        var changed = false
        for course in (try? c.fetch(FetchDescriptor<Course>())) ?? [] where !seen.insert(course.uuid).inserted {
            course.uuid = UUID(); changed = true
        }
        for round in (try? c.fetch(FetchDescriptor<Round>())) ?? [] where !seen.insert(round.uuid).inserted {
            round.uuid = UUID(); changed = true
        }
        if changed { try? c.save() }
    }
}

protocol Pulled: Decodable {
    var server_updated_at: String { get }
}

struct CoursePayload: Encodable, Sendable {
    struct Tee: Encodable, Sendable { let name: String; let position: Int }
    struct Hole: Encodable, Sendable { let number: Int; let par: Int; let handicap: Int? }
    struct Yards: Encodable, Sendable { let tee: String; let number: Int; let yards: Int }

    let id: UUID
    let name: String
    let place: String
    let hole_count: Int
    let position: Int
    let created_at: Date
    let updated_at: Date
    let deleted_at: Date?
    let has_poster: Bool
    let tees: [Tee]
    let holes: [Hole]
    let yards: [Yards]

    @MainActor init(_ c: Course) {
        let count = c.holes == 9 ? 9 : 18
        var names: [String] = []
        for t in c.tees where !t.isEmpty && !names.contains(t) { names.append(String(t.prefix(30))) }
        id = c.uuid
        name = c.name.isEmpty ? "Untitled" : String(c.name.prefix(100))
        place = c.place
        hole_count = count
        position = c.order
        created_at = c.createdAt
        updated_at = Date()
        deleted_at = nil
        has_poster = c.posterImage != nil
        tees = names.enumerated().map { Tee(name: $1, position: $0) }
        holes = (0..<count).map { i in
            Hole(number: i + 1, par: min(6, max(3, c.par(i))), handicap: c.handicap(i).flatMap { (1...18).contains($0) ? $0 : nil })
        }
        yards = names.flatMap { t in
            (0..<count).compactMap { i in c.yards(i, tee: t).flatMap { $0 > 0 ? Yards(tee: t, number: i + 1, yards: $0) : nil } }
        }
    }

    init(tombstone p: Sync.Pending) {
        id = p.id; name = "Deleted"; place = ""; hole_count = 18; position = 0
        created_at = p.at; updated_at = p.at; deleted_at = p.at; has_poster = false
        tees = []; holes = []; yards = []
    }
}

struct RoundPayload: Encodable, Sendable {
    struct Hole: Encodable, Sendable {
        let number: Int
        let par: Int
        let strokes: Int?
        let putts: Int?
        let tee_x: Double?
        let tee_y: Double?
        let tee_label: String?
        let tee_penalty: String?
        let approach_x: Double?
        let approach_y: Double?
        let approach_label: String?
        let approach_yards: Int?
        let penalty_strokes: Int
        let penalty_types: [String]
    }

    let id: UUID
    let course_id: UUID
    let played_at: Date
    let tees: String
    let holes_played: String
    let mode: String
    let round_type: String
    let notes: String
    let updated_at: Date
    let deleted_at: Date?
    let conditions: [String]
    let holes: [Hole]

    @MainActor init?(_ r: Round) {
        guard let course = r.course else { return nil }
        let pars = r.parsSnapshot.isEmpty ? course.pars : r.parsSnapshot
        let entries = r.holes
        func clamp(_ v: Double) -> Double { min(1, max(-1, v)) }
        id = r.uuid
        course_id = course.uuid
        played_at = r.date
        tees = r.tees
        holes_played = r.holesPlayed.rawValue
        mode = r.mode.rawValue
        round_type = r.roundType.rawValue
        notes = r.notes
        updated_at = Date()
        deleted_at = nil
        conditions = Array(Set(r.conditionsRaw))
        holes = r.holesPlayed.range(courseHoles: course.holes).compactMap { i in
            guard i < entries.count, i < 18 else { return nil }
            let e = entries[i]
            guard e.strokes != nil || e.putts != nil || e.tee != nil || e.approach != nil || e.penalties > 0 else { return nil }
            return Hole(number: i + 1, par: min(6, max(3, i < pars.count ? pars[i] : 4)),
                        strokes: e.strokes.map { min(20, max(1, $0)) }, putts: e.putts.map { min(10, max(0, $0)) },
                        tee_x: e.tee.map { clamp($0.x) }, tee_y: e.tee.map { clamp($0.y) }, tee_label: e.tee?.label,
                        tee_penalty: e.tee?.penalty?.rawValue,
                        approach_x: e.approach.map { clamp($0.x) }, approach_y: e.approach.map { clamp($0.y) },
                        approach_label: e.approach?.label, approach_yards: e.approachYards.flatMap { $0 > 0 ? $0 : nil },
                        penalty_strokes: min(9, max(0, e.penalties)), penalty_types: Array(Set(e.penaltyTypes.map(\.rawValue))))
        }
    }

    init(tombstone p: Sync.Pending, courseID: UUID) {
        id = p.id; course_id = courseID; played_at = p.at; tees = ""; holes_played = "eighteen"; mode = "zen"
        round_type = "casual"; notes = ""; updated_at = p.at; deleted_at = p.at; conditions = []; holes = []
    }
}

struct CourseRow: Pulled {
    struct Tee: Decodable { let name: String; let position: Int; let course_hole_yards: [Yards] }
    struct Hole: Decodable { let number: Int; let par: Int; let handicap: Int? }
    struct Yards: Decodable { let number: Int; let yards: Int }

    let id: UUID
    let name: String
    let place: String
    let hole_count: Int
    let position: Int
    let created_at: Date
    let deleted_at: Date?
    let server_updated_at: String
    let has_poster: Bool
    let course_tees: [Tee]
    let course_holes: [Hole]

    @MainActor func write(to c: Course) {
        c.name = name
        c.place = place
        c.holes = hole_count
        c.order = position
        c.createdAt = created_at
        if !has_poster { c.posterImage = nil }
        var pars = Array(repeating: 4, count: 18)
        var hcps = Array(repeating: 0, count: 18)
        for h in course_holes where (1...18).contains(h.number) {
            pars[h.number - 1] = h.par
            hcps[h.number - 1] = h.handicap ?? 0
        }
        c.pars = pars
        c.handicaps = hcps.prefix(hole_count).contains(0) ? [] : Array(hcps.prefix(hole_count))
        let tees = course_tees.sorted { $0.position < $1.position }
        c.tees = tees.map(\.name)
        var yards: [String: [Int]] = [:]
        for t in tees {
            let list = t.course_hole_yards.sorted { $0.number < $1.number }
            if list.count == hole_count { yards[t.name] = list.map(\.yards) }
        }
        c.yardsByTee = yards
    }
}

struct RoundRow: Pulled {
    struct ConditionRow: Decodable { let condition: String }
    struct Penalty: Decodable { let type: String }
    struct Hole: Decodable {
        let number: Int
        let par: Int
        let strokes: Int?
        let putts: Int?
        let tee_x: Double?
        let tee_y: Double?
        let tee_penalty: String?
        let approach_x: Double?
        let approach_y: Double?
        let approach_yards: Int?
        let penalty_strokes: Int
        let round_hole_penalties: [Penalty]

        var entry: HoleEntry {
            var e = HoleEntry(strokes: strokes, putts: putts)
            if let x = tee_x, let y = tee_y {
                e.tee = ShotResult(kind: .tee, x: x, y: y, penalty: tee_penalty.flatMap(TeePenalty.init(rawValue:)))
            }
            if let x = approach_x, let y = approach_y { e.approach = ShotResult(kind: .approach, x: x, y: y) }
            e.approachYards = approach_yards
            e.penalties = penalty_strokes
            e.penaltyTypes = round_hole_penalties.compactMap { PenaltyType(rawValue: $0.type) }
            return e
        }
    }

    let id: UUID
    let course_id: UUID
    let played_at: Date
    let tees: String
    let holes_played: String
    let mode: String
    let round_type: String
    let notes: String
    let deleted_at: Date?
    let server_updated_at: String
    let round_conditions: [ConditionRow]
    let round_holes: [Hole]

    @MainActor func write(to r: Round, course: Course) {
        r.course = course
        r.date = played_at
        r.tees = tees
        r.holesPlayed = HolesOption(rawValue: holes_played) ?? .eighteen
        r.mode = Mode(rawValue: mode) ?? .zen
        r.roundType = RoundType(rawValue: round_type) ?? .casual
        r.notes = notes
        r.conditions = round_conditions.compactMap { Condition(rawValue: $0.condition) }
        var entries = Array(repeating: HoleEntry(), count: max(course.holes, 18))
        var pars = course.pars + Array(repeating: 4, count: max(0, 18 - course.pars.count))
        for h in round_holes where (1...entries.count).contains(h.number) {
            entries[h.number - 1] = h.entry
            pars[h.number - 1] = h.par
        }
        r.parsSnapshot = pars
        r.holes = entries
    }
}

struct ProfileRow: Codable, Sendable {
    let id: String
    let name: String
    let handicap: Double?
    let photo_crop_scale: Double?
    let photo_crop_x: Double?
    let photo_crop_y: Double?
    let has_photo: Bool
    let updated_at: Date
}
