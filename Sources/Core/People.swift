// People: the best photos of one person from every year. The person's own face has to be a main one in the photo.
import Foundation

public struct PersonPick: Identifiable, Sendable { public var id: String, year: Int, on: Bool, there: Bool, score: Double? = nil }          // there: already in the person's album
public struct PersonRest: Identifiable, Sendable { public var id: String, why: String, on = false, score: Double? = nil }          // has the name, but wasn't suggested
public struct PersonPage: Sendable {
    public var rest: [PersonRest] = []
    public var name: String, album: String, picks: [PersonPick], looked: Int, tagged: Int, count = 20, short: Bool, added: [Added]? = nil
    public init(name: String, album: String, picks: [PersonPick], looked: Int, tagged: Int, short: Bool) { self.name = name; self.album = album; self.picks = picks; self.looked = looked; self.tagged = tagged; self.short = short }
    public mutating func choose(_ n: Int) { count = n; for i in picks.indices { picks[i].on = i < n } }
    /// The ongoing album gets every picked photo. The short one holds only these, ready to share.
    public var plan: [(path: [String], ids: [String])] { let l = picks.filter(\.on).map(\.id) + rest.filter(\.on).map(\.id); return l.isEmpty ? [] : [([People.folder, album], l)] + (short ? [([People.folder, "\(album), \(l.count) favorites"], l)] : []) }
}

public enum People {
    /// Is this photo about the person? With face sizes: their face is close to the largest one, in a group of at most four. Without: at most two named people.
    public static func main(_ x: Photo, _ name: String) -> Bool {
        guard x.people.contains(name), !x.screenshot, !x.video else { return false }
        if let s = x.face[name], x.topFace > 0 { return s >= 0.7 * x.topFace && x.faceCount <= 4 }
        return x.people.count <= 2
    }
    /// Every other photo with the name, and why it wasn't suggested, so nothing goes missing without a word.
    public static func others(_ X: [Photo], _ name: String, picks: [PersonPick], special: [String: String], scores: [String: Double] = [:]) -> [PersonRest] {
        let have = Set(picks.map(\.id)); return X.filter { $0.people.contains(name) && !have.contains($0.id) }.sorted { $0.date > $1.date }.map { x in
            let s = x.face[name] ?? 0; return PersonRest(id: x.id, why: special[x.id] ?? (x.video ? "Videos" : x.screenshot ? "Screenshots" : x.topFace > 0 && x.faceCount > 4 || x.topFace == 0 && x.people.count > 2 ? "Groups of people" : x.topFace > 0 && s < 0.7 * x.topFace ? "Someone else is closer" : "Like a suggested photo"), score: scores[x.id]) }
    }
    /// The photo for someone's tile: one they're large in, liked and smiling if there is one.
    public static func cover(_ X: [Photo], _ name: String) -> String? { X.filter { $0.people.contains(name) && !$0.video && !$0.screenshot }.max { a, b in let f = { (x: Photo) in (main(x, name) ? 2.0 : 0) + (x.faceCount == 1 ? 1.5 : 0) + (x.favorite ? 1 : 0) + 0.5 * x.smile + min(0.5, x.face[name] ?? 0) }; return (f(a), a.date) < (f(b), b.date) }?.id }
    /// The photos worth measuring: about the person, at most three of a moment, and at most `most`, shared fairly between the years.
    public static func candidates(_ X: [Photo], _ name: String, most: Int = 1500) -> [Photo] {
        let l = X.filter { main($0, name) }, near = { (x: Photo) in (x.favorite ? 1.0 : 0) + (x.face[name] ?? 0) }
        let few = Sorter.moments(l).flatMap { m in m.map { l[$0] }.sorted { near($0) > near($1) }.prefix(3) }
        return fair(Dictionary(grouping: few) { cal.component(.year, from: $0.date) }.mapValues { $0.sorted { near($0) > near($1) } }, most)
    }
    /// Takes one from each year in turn, the newest year first, until there are enough.
    static func fair<T>(_ years: [Int: [T]], _ n: Int) -> [T] {
        var out: [T] = [], k = 0; let o = years.keys.sorted(by: >)
        while out.count < n { var any = false; for y in o where years[y]!.count > k && out.count < n { out.append(years[y]![k]); any = true }; if !any { break }; k += 1 }
        return out
    }
    /// The same 0 to 1 score as on the month pages, for every photo that was looked at.
    public static func scores(_ X: [Photo], _ V: [Seen], scale: Scale, taste: Taste, days: Days) -> [String: Double] { let x = Sorter.inputs(X, V, days); return Dictionary(X.indices.map { (X[$0].id, Sorter.shown(taste.score(scale.apply(x[$0])), taste)) }, uniquingKeysWith: { a, _ in a }) }
    /// The folder in Photos for the albums of people. A library that already has a Birthdays folder keeps using it, so nobody's album is split in two.
    nonisolated(unsafe) public static var folder = "People"
    /// Best first, and fair to every year. No two from the same moment, and no two that look alike.
    public static func best(_ X: [Photo], _ V: [Seen], _ name: String, scale: Scale, taste: Taste, days: Days, there: Set<String>, most: Int = 80) -> [PersonPick] {
        let x = Sorter.inputs(X, V, days)
        let s = X.indices.map { i -> Float in (taste.score(scale.apply(x[i])) - taste.bar) / max(0.01, taste.spread) + (X[i].favorite ? 1 : 0) + V[i].bestFace + 0.3 * Float(X[i].smile) + (there.contains(X[i].id) ? 0.3 : 0) }
        var years: [Int: [Int]] = [:], kept: [Int] = []
        for i in X.indices.sorted(by: { (s[$0], X[$0].id) > (s[$1], X[$1].id) }) where !V[i].secret {
            if kept.contains(where: { let t = abs(X[$0].date.timeIntervalSince(X[i].date)); return t < 600 || distance(V[$0].print, V[i].print) < (t < 7200 ? 0.25 : 0.05) }) { continue }      // .05: the same picture saved twice
            kept.append(i); years[cal.component(.year, from: X[i].date), default: []].append(i)
        }
        return fair(years, most).enumerated().map { PersonPick(id: X[$1].id, year: cal.component(.year, from: X[$1].date), on: $0 < 20, there: there.contains(X[$1].id)) }
    }
}
