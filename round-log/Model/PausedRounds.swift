import Foundation
import SwiftData

struct PausedRound: Codable, Identifiable, Equatable {
    var id: UUID
    var courseID: PersistentIdentifier
    var date: Date
    var tees: String
    var holesPlayed: HolesOption
    var conditions: [Condition]
    var mode: Mode
    var roundType: RoundType
    var notes: String
    var entries: [HoleEntry]
    var hole: Int
    var tracking: DeepTracking
    var pausedAt: Date
    var onSummary: Bool

    func stats(on c: Course) -> RoundStats { RoundStats(holes: entries, pars: c.pars, range: holesPlayed.range(courseHoles: c.holes)) }
}

@Observable
final class PausedRounds {
    static let shared = PausedRounds()
    private static let key = "rounds.paused"

    private(set) var all: [PausedRound] = []

    private init() {
        if let d = UserDefaults.standard.data(forKey: Self.key),
           let list = try? JSONDecoder().decode([PausedRound].self, from: d) {
            all = list
        }
    }

    func pause(_ d: RoundDraft, onSummary: Bool) {
        let p = PausedRound(id: d.id, courseID: d.course.persistentModelID, date: d.date, tees: d.tees,
                            holesPlayed: d.holesPlayed, conditions: d.conditions, mode: d.mode, roundType: d.roundType,
                            notes: d.notes, entries: d.entries, hole: d.hole, tracking: d.tracking,
                            pausedAt: Date(), onSummary: onSummary)
        all.removeAll { $0.id == d.id }
        all.insert(p, at: 0)
        persist()
    }

    func remove(_ id: UUID) {
        guard all.contains(where: { $0.id == id }) else { return }
        all.removeAll { $0.id == id }
        persist()
    }

    func removeAll() {
        all = []
        persist()
    }

    private func persist() {
        UserDefaults.standard.set(try? JSONEncoder().encode(all), forKey: Self.key)
    }
}
