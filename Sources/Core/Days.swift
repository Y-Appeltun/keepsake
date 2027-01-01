// What kind of day it was: a trip, a holiday, a busy day or an ordinary one. Worked out from dates and places only.
import Foundation

public struct Birthday: Codable, Hashable, Identifiable, Sendable { public var id = UUID(), name: String, month: Int, day: Int; public init(name: String, month: Int, day: Int) { self.name = name; self.month = month; self.day = day } }

public struct Days: Sendable {
    public enum Kind: Equatable, Sendable { case trip, holiday(String), busy, ordinary }
    var count: [Int: Int] = [:], median: [String: Double] = [:], away: [Int: Bool] = [:]
    let birthdays: [Birthday]
    static let far = 60.0                       // km from home that makes a trip

    public init(_ X: [Photo], birthdays: [Birthday] = []) {
        self.birthdays = birthdays; var spots: [Int: [(Double, Double)]] = [:], perMonth: [String: [Int]] = [:]
        for x in X where !x.screenshot { let k = dayKey(x.date); count[k, default: 0] += 1; if let a = x.lat, let o = x.lon { spots[k, default: []].append((a, o)) } }
        for (k, n) in count { perMonth[monthKey(dayDate(k)), default: []].append(n) }
        median = perMonth.mapValues { let s = $0.sorted(); return s.count % 2 == 1 ? Double(s[s.count / 2]) : Double(s[s.count / 2 - 1] + s[s.count / 2]) / 2 }
        // Home is the place with photos on the most days of the last 180.
        let keys = spots.keys.sorted(), dates = keys.map(dayDate); var cells: [[Int]: (n: Int, at: (Double, Double))] = [:], lo = 0
        let cellsOf = keys.map { k in Dictionary(spots[k]!.map { ([Int(($0.0 * 20).rounded()), Int(($0.1 * 20).rounded())], $0) }, uniquingKeysWith: { a, _ in a }) }
        for i in keys.indices {
            for (c, p) in cellsOf[i] { cells[c, default: (0, p)].n += 1 }
            while dates[i].timeIntervalSince(dates[lo]) > 180 * 86400 { for c in cellsOf[lo].keys { if let v = cells[c] { cells[c] = v.n > 1 ? (v.n - 1, v.at) : nil } }; lo += 1 }
            guard let home = cells.max(by: { ($0.value.n, $1.key[0], $1.key[1]) < ($1.value.n, $0.key[0], $0.key[1]) }), home.value.n >= 3 else { continue }
            let l = spots[keys[i]]!; away[keys[i]] = l.filter { km($0, home.value.at) > Days.far }.count * 2 > l.count
        }
    }
    public func holiday(_ k: Int) -> String? {
        let m = k / 100 % 100, d = k % 100
        if let b = birthdays.first(where: { $0.month == m && $0.day == d }) { return "\(b.name)’s birthday" }
        if m == 10 && d == 31 { return "Halloween" }
        if m == 12 && (d == 24 || d == 25) { return "Christmas" }
        if m == 11 { let first = cal.component(.weekday, from: dayDate(k / 100 * 100 + 1)); if d == (5 - first + 7) % 7 + 1 + 21 { return "Thanksgiving" } }
        return nil
    }
    public func kind(_ k: Int) -> Kind {
        if away[k] == true { return .trip }
        let n = count[k] ?? 0; if let h = holiday(k), n >= 3 { return .holiday(h) }
        return n >= 6 && Double(n) >= 3 * (median[monthKey(dayDate(k))] ?? 1) ? .busy : .ordinary
    }
}
