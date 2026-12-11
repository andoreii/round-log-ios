import Foundation
import SwiftData

@Observable
final class RoundDraft: Hashable, Identifiable {
    let id: UUID
    let course: Course
    var date = Date()
    var tees: String
    var holesPlayed: HolesOption = .eighteen
    var conditions: [Condition] = [.sunny]
    var mode: Mode
    var roundType: RoundType = .casual
    var notes = ""
    var entries: [HoleEntry]
    var hole: Int = 0
    var tracking = DeepTracking.current

    init(course: Course) {
        self.id = UUID()
        self.course = course
        let d = UserDefaults.standard
        let defTee = d.string(forKey: SettingsKey.defaultTees) ?? "White"
        tees = course.tees.contains(defTee) ? defTee : (course.tees.first(where: { $0 == "White" }) ?? course.tees.first ?? "White")
        mode = Mode(rawValue: d.string(forKey: SettingsKey.defaultMode) ?? "") ?? .zen
        entries = Array(repeating: HoleEntry(), count: max(course.holes, 18))
    }

    init(resuming p: PausedRound, course: Course) {
        id = p.id
        self.course = course
        date = p.date
        tees = p.tees
        holesPlayed = p.holesPlayed
        conditions = p.conditions
        mode = p.mode
        roundType = p.roundType
        notes = p.notes
        entries = p.entries
        hole = p.hole
        tracking = p.tracking
    }

    static func == (a: RoundDraft, b: RoundDraft) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }

    var range: Range<Int> { holesPlayed.range(courseHoles: course.holes) }
    var isZen: Bool { mode == .zen }

    func begin() {
        tracking = DeepTracking.current
        entries = Array(repeating: HoleEntry(), count: max(course.holes, 18))
        if mode == .deep && tracking.putts {
            for i in range { entries[i].putts = 2 }
        }
        hole = range.lowerBound
    }

    func settle() {
        if mode == .deep && tracking.putts {
            for i in range where entries[i].strokes == nil && entries[i].putts == nil { entries[i].putts = 2 }
        }
        if !range.contains(hole) { hole = range.lowerBound }
    }

    var stats: RoundStats { RoundStats(holes: entries, pars: course.pars, range: range) }

    func par(_ i: Int) -> Int { course.par(i) }

    func save(into context: ModelContext) -> Round {
        var holes = entries
        for i in holes.indices where !range.contains(i) { holes[i] = HoleEntry() }
        let r = Round(course: course, date: date, tees: tees, holesPlayed: holesPlayed, conditions: conditions, mode: mode, roundType: roundType, notes: notes, holes: holes)
        context.insert(r)
        try? context.save()
        return r
    }
}
