import Foundation

struct RoundStats {
    let holes: [HoleEntry]
    let pars: [Int]
    let range: Range<Int>

    func par(_ i: Int) -> Int { i < pars.count ? pars[i] : 4 }
    func entry(_ i: Int) -> HoleEntry { i < holes.count ? holes[i] : HoleEntry() }

    var playedIdx: [Int] { range.filter { entry($0).strokes != nil } }
    var score: Int { playedIdx.reduce(0) { $0 + (entry($1).strokes ?? 0) } }
    var parPlayed: Int { playedIdx.reduce(0) { $0 + par($1) } }
    var toPar: Int { score - parPlayed }
    var isComplete: Bool { playedIdx.count == range.count }
    var isFull18: Bool { range.count == 18 }

    private func nine(_ r: Range<Int>) -> Int? {
        let idx = r.filter { range.contains($0) }
        guard !idx.isEmpty, idx.count == 9 else { return nil }
        let s = idx.compactMap { entry($0).strokes }
        return s.count == idx.count ? s.reduce(0, +) : nil
    }
    var out: Int? { nine(0..<9) }
    var inn: Int? { nine(9..<18) }

    var puttHoles: [Int] { playedIdx.filter { entry($0).putts != nil } }
    var putts: Int? { puttHoles.isEmpty ? nil : puttHoles.reduce(0) { $0 + (entry($1).putts ?? 0) } }
    var threePutts: Int { puttHoles.filter { (entry($0).putts ?? 0) >= 3 }.count }

    var teeHoles: [Int] { playedIdx.filter { par($0) > 3 && entry($0).tee != nil } }
    var firHit: Int { teeHoles.filter { entry($0).tee?.label == "Fairway" }.count }
    var firPct: Double? { teeHoles.isEmpty ? nil : Double(firHit) / Double(teeHoles.count) * 100 }

    var girHoles: [Int] { playedIdx.filter { entry($0).putts != nil } }
    func isGIR(_ i: Int) -> Bool {
        let e = entry(i)
        guard let s = e.strokes, let p = e.putts else { return false }
        return s - p <= par(i) - 2
    }
    var gir: Int { girHoles.filter(isGIR).count }
    var girPct: Double? { girHoles.isEmpty ? nil : Double(gir) / Double(girHoles.count) * 100 }

    var penalties: Int { playedIdx.reduce(0) { $0 + entry($1).penalties } }

    var distribution: [Int] {
        var d = [0, 0, 0, 0, 0]
        for i in playedIdx {
            let diff = (entry(i).strokes ?? 0) - par(i)
            d[diff < 0 ? 0 : min(diff + 1, 4)] += 1
        }
        return d
    }
}

enum Fmt {
    static func toPar(_ d: Int) -> String { d == 0 ? "E" : d > 0 ? "+\(d)" : "\(d)" }

    static func resultWord(strokes: Int, par: Int) -> String {
        if strokes == 1 { return "Hole in one" }
        switch strokes - par {
        case ...(-3): return "Albatross"
        case -2: return "Eagle"
        case -1: return "Birdie"
        case 0: return "Par"
        case 1: return "Bogey"
        case 2: return "Double bogey"
        case let d: return "+\(d)"
        }
    }

    static func plural(_ n: Int, _ word: String, _ pluralWord: String? = nil) -> String {
        "\(n) \(n == 1 ? word : (pluralWord ?? word + "s"))"
    }

    static let monoDate: DateFormatter = { let f = DateFormatter(); f.dateFormat = "MMM d"; return f }()
    static let dotDate: DateFormatter = { let f = DateFormatter(); f.dateFormat = "MM·dd"; return f }()
    static let shortDate: DateFormatter = { let f = DateFormatter(); f.dateFormat = "MMM d"; return f }()
    static let sentenceDate: DateFormatter = { let f = DateFormatter(); f.dateFormat = "EEE, MMM d"; return f }()

    static func dayWord(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "today" }
        if cal.isDateInYesterday(d) { return "yesterday" }
        return sentenceDate.string(from: d)
    }
}
