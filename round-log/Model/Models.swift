import Foundation
import SwiftData

enum HolesOption: String, Codable, CaseIterable {
    case eighteen, front9, back9

    var phrase: String {
        switch self {
        case .eighteen: "18 holes"
        case .front9: "the front 9"
        case .back9: "the back 9"
        }
    }

    var short: String {
        switch self {
        case .eighteen: "18 holes"
        case .front9: "Front 9"
        case .back9: "Back 9"
        }
    }

    func range(courseHoles count: Int) -> Range<Int> {
        if count <= 9 { return 0..<count }
        switch self {
        case .eighteen: return 0..<18
        case .front9: return 0..<9
        case .back9: return 9..<18
        }
    }
}

enum Condition: String, Codable, CaseIterable {
    case sunny, cloudy, windy, rain, hot, cold
    var word: String { rawValue }
}

enum Mode: String, Codable, CaseIterable {
    case zen, deep
    var title: String { self == .zen ? "Zen" : "Deep" }
}

enum RoundType: String, Codable, CaseIterable {
    case casual, competitive, tournament, practice
}

enum PenaltyType: String, Codable, CaseIterable {
    case ob, water, unplayable, lostBall

    var title: String {
        switch self {
        case .ob: "OB"
        case .water: "Water"
        case .unplayable: "Unplayable"
        case .lostBall: "Lost ball"
        }
    }
}

enum TeePenalty: String, Codable, CaseIterable {
    case ob, hazard, bunker
    var title: String {
        switch self {
        case .ob: "OB"
        case .hazard: "Hazard"
        case .bunker: "Bunker"
        }
    }
}

enum ShotKind { case tee, approach }

struct ShotResult: Codable, Equatable {
    var x: Double
    var y: Double
    var label: String
    var penalty: TeePenalty?

    init(kind: ShotKind, x: Double, y: Double, penalty: TeePenalty? = nil) {
        self.x = x; self.y = y
        self.label = ShotResult.label(kind: kind, x: x, y: y)
        self.penalty = penalty
    }

    static func label(kind: ShotKind, x: Double, y: Double) -> String {
        let t = kind == .approach ? 0.34 : 0.3
        let h = x < -t ? "left" : x > t ? "right" : ""
        let vt = kind == .approach ? 0.34 : 0.55
        let v = y > vt ? "Long" : y < -vt ? "Short" : ""
        if kind == .approach && hypot(x * 175, y * 165) <= 68 { return "Green" }
        if h.isEmpty && v.isEmpty { return kind == .tee ? "Fairway" : "Fringe" }
        if !v.isEmpty && !h.isEmpty { return "\(v) \(h)" }
        return v.isEmpty ? h.capitalized : v
    }

    var isOnTarget: Bool { label == "Fairway" || label == "Green" }

    var display: String { label + (penalty.map { " · \($0.title)" } ?? "") }
}

struct HoleEntry: Codable, Equatable {
    var strokes: Int?
    var putts: Int?
    var tee: ShotResult?
    var approach: ShotResult?
    var approachYards: Int?
    var penalties: Int = 0
    var penaltyTypes: [PenaltyType] = []
}

@Model
final class Course {
    var uuid: UUID = UUID()
    var name: String = ""
    var place: String = ""
    var holes: Int = 18
    var pars: [Int] = []
    var handicaps: [Int] = []
    var yardsByTee: [String: [Int]] = [:]
    var tees: [String] = []
    @Attribute(.externalStorage) var posterImage: Data?
    var createdAt: Date = Date()
    var order: Int = 0

    @Relationship(deleteRule: .cascade, inverse: \Round.course)
    var rounds: [Round]? = []

    init(name: String, place: String, holes: Int = 18, pars: [Int], handicaps: [Int] = [], yardsByTee: [String: [Int]] = [:], tees: [String], posterImage: Data? = nil, order: Int = 0) {
        self.name = name
        self.place = place
        self.holes = holes
        self.pars = pars
        self.handicaps = handicaps
        self.yardsByTee = yardsByTee
        self.tees = tees
        self.posterImage = posterImage
        self.order = order
    }

    var activePars: [Int] { Array(pars.prefix(holes)) }
    var totalPar: Int { activePars.reduce(0, +) }

    func par(_ hole: Int) -> Int { hole < pars.count ? pars[hole] : 4 }
    func handicap(_ hole: Int) -> Int? { hole < handicaps.count ? handicaps[hole] : nil }
    func yards(_ hole: Int, tee: String) -> Int? {
        guard let list = yardsByTee[tee], hole < list.count else { return nil }
        return list[hole]
    }
}

@Model
final class Round {
    var uuid: UUID = UUID()
    var course: Course?
    var date: Date = Date()
    var tees: String = ""
    var holesPlayedRaw: String = HolesOption.eighteen.rawValue
    var conditionsRaw: [String] = []
    var modeRaw: String = Mode.zen.rawValue
    var roundTypeRaw: String = RoundType.casual.rawValue
    var notes: String = ""
    var holesData: Data = Data()
    var parsSnapshot: [Int] = []

    init(course: Course, date: Date, tees: String, holesPlayed: HolesOption, conditions: [Condition], mode: Mode, roundType: RoundType, notes: String, holes: [HoleEntry]) {
        self.course = course
        self.date = date
        self.tees = tees
        self.holesPlayedRaw = holesPlayed.rawValue
        self.conditionsRaw = conditions.map(\.rawValue)
        self.modeRaw = mode.rawValue
        self.roundTypeRaw = roundType.rawValue
        self.notes = notes
        self.parsSnapshot = course.pars
        self.holes = holes
    }

    var holesPlayed: HolesOption {
        get { HolesOption(rawValue: holesPlayedRaw) ?? .eighteen }
        set { holesPlayedRaw = newValue.rawValue }
    }
    var conditions: [Condition] {
        get { conditionsRaw.compactMap(Condition.init(rawValue:)) }
        set { conditionsRaw = newValue.map(\.rawValue) }
    }
    var mode: Mode {
        get { Mode(rawValue: modeRaw) ?? .zen }
        set { modeRaw = newValue.rawValue }
    }
    var roundType: RoundType {
        get { RoundType(rawValue: roundTypeRaw) ?? .casual }
        set { roundTypeRaw = newValue.rawValue }
    }
    var holes: [HoleEntry] {
        get { (try? JSONDecoder().decode([HoleEntry].self, from: holesData)) ?? [] }
        set { holesData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var stats: RoundStats {
        RoundStats(holes: holes, pars: parsSnapshot.isEmpty ? (course?.pars ?? []) : parsSnapshot, range: holesPlayed.range(courseHoles: course?.holes ?? parsSnapshot.count))
    }
}
