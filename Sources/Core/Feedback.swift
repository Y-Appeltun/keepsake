// The loop: what a review teaches. Every photo the person saw becomes an example, and their comments become rules they say yes or no to.
import Foundation

public struct Version: Codable, Identifiable, Sendable {
    public var id = UUID()
    public var date = Date()
    public var what: String
    public var sources: [String]
    public var rules: [Rule]
    public var before: Double?
    public var after: Double?
    public var kept: Bool
    public var examples: Int
}
public struct Score: Codable, Sendable { public var month: String, right: Int, of: Int, added: Int, removed: Int
    public var percent: Int { Int((100 * Double(right) / Double(max(1, of))).rounded()) } }

public struct Brain: Codable, Sendable {
    public var answers: [Answer] = [], use: [String] = ["judged", "favorite"], rules: [Rule] = [], asked: [Rule] = [], refused: [Rule.Kind] = [], versions: [Version] = [], scores: [Score] = [], comments: [String] = []
    public var scale: Scale?, library: [[Float]] = [], taste: Taste?, evergreens: [String: [[Float]]] = [:]
    public init() {}
    public var active: [Answer] { answers.filter { use.contains($0.source) } }
    public var judged: Int { answers.filter { $0.source == "judged" }.count }

    /// Learns from the first judged photos.
    public mutating func start() {
        guard let scale else { return }; let a = active; taste = Learner.learn(a, scale, library)
        versions = [Version(what: "Your first \(judged) photos", sources: use, rules: rules, before: nil, after: nil, kept: true, examples: a.count)]
    }
    /// How the month went, worked out before anything is learned from it.
    public static func score(_ r: Review) -> Score {
        let c = r.cards.filter { !$0.hidden }, same = c.filter { $0.first.inAlbum == $0.spot.inAlbum }.count
        return Score(month: r.month, right: same, of: c.count, added: c.filter { !$0.first.inAlbum && $0.spot.inAlbum }.count, removed: c.filter { $0.first.inAlbum && !$0.spot.inAlbum }.count)
    }
    /// After a review. The new version is used only if it does at least as well on answers it hasn't seen.
    public mutating func learn(_ r: Review, _ X: [String: Photo], _ V: (String) -> Seen?) {
        guard let scale else { return }; let src = "review \(r.month)", old = active.filter { $0.source != src }
        scores.removeAll { $0.month == r.month }; scores.append(Brain.score(r)); scores.sort { $0.month < $1.month }
        answers.removeAll { $0.source == src }; use.removeAll { $0 == src }
        answers += r.cards.filter { !$0.hidden && $0.spot.evergreen == nil }.map { Answer(id: $0.id, month: r.month, yes: $0.spot.good, x: $0.x, weight: 1, source: src) }
        for c in r.cards { if let e = c.spot.evergreen, let v = V(c.id) { evergreens[e, default: []].append(v.print); evergreens[e] = evergreens[e]!.suffix(60) } }
        let new = old + answers.filter { $0.source == src }, t = Learner.compare(old: old, new: new, scale, library), keep = t.new >= t.old
        if keep { use.append(src); taste = Learner.learn(active, scale, library) }
        versions.append(Version(what: "\(monthName(r.month)) \(r.month.prefix(4)) review", sources: use, rules: rules, before: t.old, after: t.new, kept: keep, examples: new.count))
        for q in Brain.propose(r, X, V) where !rules.contains(where: { $0.kind == q.kind }) && !asked.contains(where: { $0.kind == q.kind }) && !refused.contains(q.kind) { asked.append(q) }
    }
    /// One clear choice makes a rule to ask about; a habit needs to show up twice.
    public static func propose(_ r: Review, _ X: [String: Photo], _ V: (String) -> Seen?) -> [Rule] {
        var out: [Rule] = []; let m = monthName(r.month); func add(_ k: Rule.Kind, _ why: String) { if !out.contains(where: { $0.kind == k }) { out.append(Rule(kind: k, why: why, from: r.month)) } }
        for c in r.cards {
            if let l = c.note.label { if c.note.pick == .never { add(.leaveOut(label: l), "You asked for this on a photo in \(m).") } else if c.note.pick == .always { add(.putIn(label: l), "You asked for this on a photo in \(m).") } }
            if c.note.pick == .place, let a = X[c.id]?.lat, let o = X[c.id]?.lon { add(.place(lat: a, lon: o, name: "the place of your \(cal.component(.day, from: X[c.id]!.date)) \(m) photo"), "You asked for this on a photo in \(m).") }
        }
        for e in r.events where e.say == .work { if let c = r.cards.first(where: { c in X[c.id].map { e.days.contains(dayKey($0.date)) && $0.lat != nil } ?? false }), let p = X[c.id] { add(.place(lat: p.lat!, lon: p.lon!, name: "the work trip “\(e.name)”"), "You said this was a work trip.") } }
        let similar = r.cards.filter { $0.note.pick == .similar }.count, both = r.cards.filter { $0.note.pick == .both }.count
        if similar >= 2 { add(.keepOne, "You said \(similar) photos were too similar to another.") } else if both >= 2 { add(.keepTwo, "You kept both photos \(both) times.") }
        if r.cards.filter({ X[$0.id]?.screenshot == true && $0.first == .out && $0.spot == .delete }).count >= 2 { add(.deleteScreenshots, "You marked recent screenshots for deletion.") }
        // the same kind of photo taken out, or added, again and again
        for (yes, l) in [(false, r.cards.filter { $0.first.good && !$0.spot.inAlbum }), (true, r.cards.filter { !$0.first.inAlbum && $0.spot.good })] where l.count >= 3 {
            var n: [String: Int] = [:]; for c in l { for (k, v) in V(c.id)?.labels ?? [:] where v >= 0.5 && !Words.wide.contains(k) { n[k, default: 0] += 1 } }
            if let top = n.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }), top.value >= 3 {
                let other = r.cards.filter { $0.spot.good != yes && (V($0.id)?.labels[top.key] ?? 0) >= 0.5 }.count
                if other * 5 <= top.value { add(yes ? .putIn(label: top.key) : .leaveOut(label: top.key), "You \(yes ? "added" : "took out") \(top.value) photos of \(Words.plain(top.key)) in \(m).") }
            }
        }
        return out
    }
    public mutating func answer(_ q: Rule, yes: Bool) {
        asked.removeAll { $0.id == q.id }; if !yes { refused.append(q.kind); return }
        if q.kind == .keepOne { rules.removeAll { $0.kind == .keepTwo } }; if q.kind == .keepTwo { rules.removeAll { $0.kind == .keepOne } }
        rules.append(q); versions.append(Version(what: "Rule: \(q.text)", sources: use, rules: rules, before: nil, after: nil, kept: true, examples: active.count))
    }
    public mutating func remove(_ q: Rule) { rules.removeAll { $0.id == q.id }; versions.append(Version(what: "Removed: \(q.text)", sources: use, rules: rules, before: nil, after: nil, kept: true, examples: active.count)) }
    /// Months that were reviewed but aren't used, because of "undo" or because they did worse.
    public var unused: [String] { Set(answers.map(\.source)).filter { $0.hasPrefix("review ") && !use.contains($0) }.sorted() }
    public mutating func useAgain(_ src: String) {
        guard let scale, !use.contains(src) else { return }; let old = active; use.append(src); let t = Learner.compare(old: old, new: active, scale, library); taste = Learner.learn(active, scale, library); let m = String(src.dropFirst(7))
        versions.append(Version(what: "\(monthName(m)) \(m.prefix(4)) review, used again", sources: use, rules: rules, before: t.old, after: t.new, kept: true, examples: active.count))
    }
    /// How much each plain fact pushes a photo towards an album, strongest first.
    public var leanings: [(name: String, push: Float)] { guard let t = taste else { return [] }; return Brain.facts.enumerated().map { ($1, t.w[$0] + t.w[$0 + Scale.facts]) }.sorted { abs($0.1) > abs($1.1) } }
    /// Why one photo got its score: each fact's share, and the picture's own 768 numbers together.
    public func reasons(_ x: [Float]) -> [(name: String, push: Float)] {
        guard let t = taste, let scale, x.count == t.w.count else { return [] }; let s = scale.apply(x), f = Scale.facts; var o = Brain.facts.indices.map { (name: x[$0] > 0.02 ? Brain.facts[$0] : Brain.without[$0], push: (t.w[$0] * s[$0] + t.w[$0 + f] * s[$0 + f]) / t.spread) }
        o.append((name: "How the picture looks", push: (2 * f..<x.count).reduce(Float(0)) { $0 + t.w[$1] * s[$1] } / t.spread)); return o.sorted { abs($0.push) > abs($1.push) }
    }
    public static let facts = ["Your favorites", "On a trip", "On a holiday", "On a busy day", "Someone in it", "A pet", "Food", "A paper or receipt", "A screenshot", "A video", "A selfie", "Edited in Photos", "The only shot of its moment", "Many shots of the moment", "People you named", "Smiles", "Several faces", "Sharp, well-lit faces", "A large face", "Photo quality", "Everyday useful pictures", "Words in the picture", "Animals found"]
    private static let without = ["Not a favorite", "Not on a trip", "Not on a holiday", "Not on a busy day", "No one in it", "No pet", "No food", "Not a paper", "Not a screenshot", "Not a video", "Not a selfie", "Not edited in Photos", "One of several shots", "Few shots of the moment", "No one you named", "No smile", "No faces", "No clear face", "No large face", "Lower photo quality", "Not an everyday useful picture", "No words in it", "No animal found"]
    public var canUndo: Bool { versions.count > 1 }
    /// One step back. Answers are kept, so nothing is lost; they are just not used.
    public mutating func undo() { guard canUndo, let scale else { return }; versions.removeLast(); use = versions.last!.sources; rules = versions.last!.rules; taste = Learner.learn(active, scale, library) }
}
