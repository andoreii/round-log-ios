import SwiftUI

enum SettingsKey {
    static let name = "profile.name"
    static let handicap = "profile.handicap"
    static let defaultMode = "rounds.defaultMode"
    static let defaultTees = "rounds.defaultTees"
    static let distanceUnit = "rounds.distanceUnit"
    static let trackPutts = "deep.putts"
    static let trackTee = "deep.tee"
    static let trackApproach = "deep.approach"
    static let trackYards = "deep.yards"
    static let trackPenalties = "deep.penalties"
    static let haptics = "course.haptics"
    static let keepAwake = "course.keepAwake"
}

struct DeepTracking: Codable, Equatable {
    var putts = true
    var tee = true
    var approach = true
    var yards = true
    var penalties = true

    static var current: DeepTracking {
        let d = UserDefaults.standard
        func b(_ k: String) -> Bool { d.object(forKey: k) as? Bool ?? true }
        return DeepTracking(putts: b(SettingsKey.trackPutts), tee: b(SettingsKey.trackTee), approach: b(SettingsKey.trackApproach), yards: b(SettingsKey.trackYards), penalties: b(SettingsKey.trackPenalties))
    }
}

enum DistanceUnit: String, CaseIterable {
    case yards, meters
    var title: String { self == .yards ? "Yards" : "Meters" }
    var abbrev: String { self == .yards ? "yds" : "m" }
    var caps: String { self == .yards ? "YDS" : "M" }

    static var current: DistanceUnit { DistanceUnit(rawValue: UserDefaults.standard.string(forKey: SettingsKey.distanceUnit) ?? "") ?? .yards }
}
