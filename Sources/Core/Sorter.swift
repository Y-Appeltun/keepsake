// Turns one month of photos into suggestions: which go in an album, which are close calls, which days look like an event, and what could be deleted.
// It only suggests. Nothing changes in Photos until the person presses Fill my albums.
import Foundation

public struct Card: Codable, Identifiable, Sendable {
    public var id: String, group: Int, spot: Spot, first: Spot, why: String, score: Double
    public var unsure = false, touched = false, hidden = false          // hidden: a private paper, never shown large or put in an album
    public var note = Note(), x: [Float]
    public struct Note: Codable, Sendable, Equatable { public var pick: Pick?; public var label: String?; public var text = ""; public init() {} }
    public enum Pick: String, Codable, CaseIterable, Sendable { case similar = "Too similar to another photo", both = "Both of these are worth keeping", never = "Leave out photos like this", always = "Always include photos like this", place = "Leave out photos from this place", bad = "Just a bad photo" }
}
public struct EventCard: Codable, Identifiable, Sendable {
    public enum Say: String, Codable, Sendable { case yes, no, work }
    public var id: Int, name: String, days: [Int], sure: Bool, say: Say?
}
public struct Review: Codable, Sendable {
    public var month: String, cards: [Card], events: [EventCard], best: Set<String>, print: Set<String>, useBest = false, usePrint = false
    public struct More: Codable, Sendable { public var offered: [String], on: Set<String>; public init(offered: [String], on: Set<String>) { self.offered = offered; self.on = on } }
    public var made = Date(), more: [String: More]?                    // the person's own ongoing albums: what was suggested for each, and what goes in
    public func event(_ day: Int) -> EventCard? { events.first { $0.days.contains(day) } }
}

public struct Sorter {
    public let scale: Scale, taste: Taste, rules: [Rule], days: Days, evergreens: [String: [[Float]]]
    public init(scale: Scale, taste: Taste, rules: [Rule], days: Days, evergreens: [String: [[Float]]]) { self.scale = scale; self.taste = taste; self.rules = rules; self.days = days; self.evergreens = evergreens }

    public static func person(_ v: Seen) -> Bool { v.faces > 0 || v.has(["people"]) >= 0.3 }
    public static func pet(_ v: Seen) -> Float { max(v.has(Words.pets), v.pets > 0 ? 0.9 : 0) }
    public static func paper(_ x: Photo, _ v: Seen) -> Bool { x.screenshot || (v.has(Words.paper) >= 0.5 && v.faces == 0) || (v.textLines > 12 && v.faces == 0) }

    /// Shots taken within three minutes of each other are one moment.
    public static func moments(_ X: [Photo]) -> [[Int]] {
        let o = X.indices.sorted { (X[$0].date, X[$0].id) < (X[$1].date, X[$1].id) }; var out: [[Int]] = []
        for i in o { if let l = out.last?.last, X[i].date.timeIntervalSince(X[l].date) <= 180 { out[out.count - 1].append(i) } else { out.append([i]) } }
        return out
    }
    /// One photo as numbers: 23 facts, how they differ from the other shots of the moment, then the same for the picture.
    public static func inputs(_ X: [Photo], _ V: [Seen], _ days: Days) -> [[Float]] {
        var out = [[Float]](repeating: [], count: X.count); let on: (Bool) -> Float = { $0 ? 1 : 0 }
        for m in moments(X) {
            let f = m.map { i -> [Float] in
                let x = X[i], v = V[i], k = days.kind(dayKey(x.date)); var hol = false; if case .holiday = k { hol = true }
                return [on(x.favorite), on(k == .trip), on(hol), on(k == .busy), on(person(v)), pet(v), v.has(Words.food), on(paper(x, v)), on(x.screenshot), on(x.video), on(x.selfie), on(x.edited), on(m.count == 1), Float(min(m.count, 12)) / 12,
                        Float(min(x.people.count, 4)) / 4, Float(x.smile), Float(min(v.faces, 5)) / 5, v.bestFace, min(v.bigFace, 0.2) * 5, v.beauty, on(v.utility), Float(min(v.textLines, 20)) / 20, Float(min(v.pets, 2)) / 2]
            }
            let p = m.map { i in V[i].print.map { $0 * 27.712813 } }
            func diff(_ r: [[Float]]) -> [[Float]] { let n = Float(r.count); var a = [Float](repeating: 0, count: r[0].count); for q in r { for j in a.indices { a[j] += q[j] / n } }; return r.map { q in zip(q, a).map { $0 - $1 } } }
            let df = diff(f), dp = diff(p); for (k, i) in m.enumerated() { out[i] = f[k] + df[k] + p[k] + dp[k] }
        }
        return out
    }
    /// Look-alikes: every photo in a group matches every other one, so there are no chains.
    public static func groups(_ X: [Photo], _ V: [Seen]) -> [[Int]] {
        let o = X.indices.sorted { (X[$0].date, X[$0].id) < (X[$1].date, X[$1].id) }; var G: [[Int]] = []
        func alike(_ a: Int, _ b: Int) -> Bool { let t = abs(X[a].date.timeIntervalSince(X[b].date)); guard t <= 7200 else { return false }; let d = distance(V[a].print, V[b].print); return d <= (t <= 30 ? 0.93 : 0.25) }
        for i in o { if let g = G.indices.suffix(12).reversed().first(where: { k in G[k].allSatisfy { alike($0, i) } }) { G[g].append(i) } else { G.append([i]) } }
        return G
    }

    /// The strongest photos without repeats: none from the same ten minutes, none that look alike on the same day, and at most three from one day.
    public static func varied(_ strong: [Int], _ n: Int, _ X: [Photo], _ V: [Seen]) -> [Int] {
        var out: [Int] = [], day: [Int: Int] = [:]
        for i in strong where out.count < n {
            let d = dayKey(X[i].date); if (day[d] ?? 0) >= 3 { continue }
            if out.contains(where: { k in let t = abs(X[k].date.timeIntervalSince(X[i].date)), a = distance(V[k].print, V[i].print); return t < 600 || a < (dayKey(X[k].date) == d ? 0.7 : 0.25) }) { continue }
            out.append(i); day[d, default: 0] += 1
        }
        return out
    }
    /// The score people see: 0 to 1, where 0.5 is the line for going in an album.
    public static func shown(_ s: Float, _ t: Taste) -> Double { Double(1 / (1 + expf(-1.7 * (s - t.bar) / t.spread))) }

    public func sort(_ month: String, _ X: [Photo], _ V: [Seen], today: Date = Date()) -> Review {
        let x = Sorter.inputs(X, V, days); let s = x.map { taste.score(scale.apply($0)) }; let G = Sorter.groups(X, V), bar = taste.bar
        var why = [String](repeating: "", count: X.count), fixed = [Spot?](repeating: nil, count: X.count), hide = [Bool](repeating: false, count: X.count)
        let kind = X.map { days.kind(dayKey($0.date)) }, plain = X.indices.map { kind[$0] == .ordinary || kind[$0] == .busy }
        let old = X.map { today.timeIntervalSince($0.date) > 30 * 86400 }, allShots = rules.contains { $0.kind == .deleteScreenshots }
        for i in X.indices {                                             // 1. what plain rules settle
            let p = X[i], v = V[i], someone = Sorter.person(v) || Sorter.pet(v) >= 0.5
            if v.secret { fixed[i] = .out; hide[i] = true; why[i] = "Looks like a private paper or a password"; continue }
            for r in rules where !p.favorite {
                switch r.kind {
                case .leaveOut(let l) where (v.labels[l] ?? 0) >= 0.5: fixed[i] = .out; why[i] = "Your rule: \(r.text.lowercased())"
                case .putIn(let l) where (v.labels[l] ?? 0) >= 0.5: fixed[i] = .month; why[i] = "Your rule: \(r.text.lowercased())"
                case .place(let a, let o, _): if let la = p.lat, let lo = p.lon, km((a, o), (la, lo)) <= 0.3 { fixed[i] = .out; why[i] = "Your rule: \(r.text.lowercased())" }
                default: break
                }
            }
            if fixed[i] != nil { continue }
            if p.favorite { fixed[i] = .month; why[i] = "One of your favorites"; continue }
            if p.video || !plain[i] && !p.screenshot { continue }
            if p.screenshot { let meme = v.has(Words.drawn) >= 0.5; if !meme { fixed[i] = old[i] || allShots ? .delete : .out; why[i] = old[i] ? "A screenshot, over 30 days old" : "A screenshot" } }
            else if !someone && v.has(["document", "receipt"]) >= 0.5 { fixed[i] = old[i] ? .delete : .out; why[i] = old[i] ? "A paper or receipt, over 30 days old" : "A paper or receipt" }
            else if !someone && v.beauty < -0.6 { fixed[i] = .delete; why[i] = "A very weak photo with nobody in it" }
        }
        let open = X.indices.filter { fixed[$0] == nil }, close = { (q: [Float]) in Set(open.sorted { abs(q[$0] - bar) < abs(q[$1] - bar) }.prefix(max(open.isEmpty ? 0 : 1, Int((Double(X.count) * 0.1).rounded())))) }
        let unsure = close(s); var spot = X.indices.map { fixed[$0] ?? (s[$0] >= bar ? Spot.month : .out) }
        for i in open { why[i] = spot[i] == .month ? "Like photos you keep" : "Not like photos you keep" }
        for i in open {                                                  // 2. Memes, House projects, AI photos: from what the person put there before
            let near = evergreens.flatMap { n, l in l.map { (n, distance($0, V[i].print)) } }.min { $0.1 < $1.1 }
            if let near, near.1 < 0.55, !Sorter.person(V[i]) { spot[i] = near.0 == "Memes" ? .memes : near.0 == "House projects" ? .house : .ai; why[i] = "Like photos in your \(near.0) album" }
            else if V[i].has(Words.drawn) >= 0.5 && V[i].textLines > 0 && V[i].faces == 0 { spot[i] = .memes; why[i] = "A drawn picture with words, maybe a meme" }
        }
        let most = rules.contains { $0.kind == .keepTwo } ? 2 : 1, one = rules.contains { $0.kind == .keepOne }
        for g in G where g.count > 1 {                                    // 3. the best of each look-alike group stays, two on a trip or a holiday
            let l = g.filter { spot[$0].good }.sorted { (X[$0].favorite ? 1 : 0, s[$0]) > (X[$1].favorite ? 1 : 0, s[$1]) }; guard let top = l.first else { continue }
            let n = one ? 1 : max(most, plain[top] ? 1 : 2)
            for (k, i) in l.enumerated() where k >= n && !X[i].favorite { spot[i] = .out; why[i] = "A better photo of this moment stays" }
            for i in g where spot[i] == .out && !X[i].favorite && !X[i].video && !hide[i] && plain[i] && distance(V[i].print, V[top].print) < 0.35 && s[i] < bar - 0.5 * taste.spread { spot[i] = .delete; why[i] = "A weaker shot of a photo you’re keeping" }
        }
        var events: [EventCard] = [], run: [Int] = []                     // 4. trips, holidays, and busy days that may be an event
        let picked = Dictionary(grouping: X.indices.filter { spot[$0].good }, by: { dayKey(X[$0].date) }), all = Set(X.map { dayKey($0.date) }).sorted()
        func name(_ d: [Int], _ what: String) -> String { let a = dayDate(d.first!), b = dayDate(d.last!); return "\(what), \(monthName(month)) \(cal.component(.day, from: a))" + (d.count > 1 ? " to \(cal.component(.day, from: b))" : "") }
        func finish(_ l: [Int]) { if l.flatMap({ picked[$0] ?? [] }).count >= 2 { events.append(EventCard(id: l[0], name: name(l, "Trip"), days: l, sure: true, say: nil)) } }
        for d in all where days.kind(d) == .trip { if let l = run.last, dayDate(d).timeIntervalSince(dayDate(l)) > 2.5 * 86400 { finish(run); run = [] }; run.append(d) }
        if !run.isEmpty { finish(run) }
        var hol: [String: [Int]] = [:]
        for d in all { switch days.kind(d) {
            case .holiday(let h) where (picked[d]?.count ?? 0) >= 2: hol[h, default: []].append(d)
            case .busy where (picked[d]?.count ?? 0) >= 3: let w = cal.weekdaySymbols[cal.component(.weekday, from: dayDate(d)) - 1]; events.append(EventCard(id: d, name: name([d], w), days: [d], sure: false, say: nil))
            default: break } }
        for (h, d) in hol { events.append(EventCard(id: d[0], name: h, days: d, sure: true, say: nil)) }
        let of = Dictionary(uniqueKeysWithValues: G.enumerated().flatMap { g, l in l.map { ($0, g) } }), strong = X.indices.filter { spot[$0].good }.sorted { s[$0] > s[$1] }
        let cards = X.indices.sorted { (X[$0].date, X[$0].id) < (X[$1].date, X[$1].id) }.map { i -> Card in
            var c = Card(id: X[i].id, group: of[i]!, spot: spot[i], first: spot[i], why: why[i], score: Sorter.shown(s[i], taste), x: x[i]); c.unsure = unsure.contains(i) && (spot[i] == .month || spot[i] == .out); c.hidden = hide[i]; return c }
        return Review(month: month, cards: cards, events: events.sorted { $0.id < $1.id }, best: Set(Sorter.varied(strong, Int((Double(strong.count) * 0.25).rounded()), X, V).map { X[$0].id }), print: Set(Sorter.varied(strong.filter { Sorter.person(V[$0]) }, Int((Double(strong.count) * 0.1).rounded()), X, V).map { X[$0].id }))
    }
}

/// The albums a finished review fills: path to photos. "2026/2026-12 December/All of December".
public func albumPlan(_ r: Review, _ X: [String: Photo], people: [String: String]) -> [(path: [String], ids: [String])] {
    let y = String(r.month.prefix(4)), m = "\(r.month) \(monthName(r.month))"; var out: [String: [String]] = [:]; func put(_ p: [String], _ id: String) { out[p.joined(separator: "\t"), default: []].append(id) }
    for c in r.cards where c.spot.inAlbum && !c.hidden {
        guard let x = X[c.id] else { continue }
        if let e = c.spot.evergreen { put([e], c.id); continue }
        put([y, m, "All of \(monthName(r.month))"], c.id)
        if case .event(let n) = c.spot, n == "All of \(monthName(r.month))" { /* only in the month, not in the day's event */ } else if case .event(let n) = c.spot { put([y, m, n.replacingOccurrences(of: "/", with: "-")], c.id) } else if let e = r.event(dayKey(x.date)), e.say == .yes { put([y, m, e.name.replacingOccurrences(of: "/", with: "-")], c.id) }
        if r.useBest && r.best.contains(c.id) { put([y, "Best of \(y)"], c.id) }
        if r.usePrint && r.print.contains(c.id) { put([y, "Family print picks \(y)"], c.id) }
        for (p, name) in people where People.main(x, p) { put([People.folder, name], c.id) }
    }
    let fine = Set(r.cards.filter { !$0.hidden && $0.spot != .delete }.map(\.id)); for (n, a) in r.more ?? [:] { for id in a.offered where a.on.contains(id) && fine.contains(id) { put([n], id) } }
    return out.map { ($0.key.components(separatedBy: "\t"), $0.value) }.sorted { ($0.path.count == 3 ? 0 : 1, $0.path.joined()) < ($1.path.count == 3 ? 0 : 1, $1.path.joined()) }
}
