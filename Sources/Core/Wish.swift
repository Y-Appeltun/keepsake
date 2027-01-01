// An album from a word. The word is matched to what Apple's Vision model can name, the person says yes or no to about 24 photos, and a small classifier learns what they mean.
import Foundation
import Accelerate
import NaturalLanguage
import Vision

public struct Wish: Codable, Identifiable, Sendable {
    public struct Example: Codable, Sendable { public var id: String, print: [Float], show: Float, yes: Bool }
    public var id = UUID(), name: String, labels: [String], examples: [Example] = [], away: [[Float]] = [], scale: Scale, cover: String?
    public var w: [Float] = [], b: Float = 0, bar: Float = 0
    public init(name: String, labels: [String], scale: Scale) { self.name = name; self.labels = labels; self.scale = scale }

    /// How surely Vision named one of the labels, 0 to 1.
    public func show(_ v: Seen) -> Float { max(v.has(labels), v.pets > 0 && labels.contains { ["dog", "cat", "animal", "canine", "feline"].contains($0) } ? 0.5 : 0) }
    private func plain(_ p: [Float]) -> [Float] { let k = 2 * Scale.facts; return p.indices.map { (p[$0] * 27.712813 - scale.mean[k + $0]) * scale.mul[k + $0] } }
    private static func dot(_ a: [Float], _ c: [Float]) -> Float { var r: Float = 0; vDSP_dotpr(a, 1, c, 1, &r, vDSP_Length(a.count)); return r }
    public var ready: Bool { !w.isEmpty }
    public func score(_ v: Seen) -> Float { Wish.dot(plain(v.print), w) + b + 3 * show(v).squareRoot() }
    public func takes(_ v: Seen) -> Bool { ready && !v.secret && score(v) >= bar }

    /// Learns from the answers, next to photos that show nothing like it. The bar comes from answers each part of the model hasn't seen.
    public mutating func learn() {
        let E = examples, yes = E.filter(\.yes).count; guard yes >= 3 else { w = []; return }
        let X = E.map { plain($0.print) } + away.map(plain), Y = E.map(\.yes) + away.map { _ in false }, up = max(1, Float(E.count - yes) / Float(yes)), W = E.map { $0.yes ? up : Float(1) } + away.map { _ in Float(0.1) }
        let m = Learner.fit(X, Y, W, C: 0.3), held = Box([Float](repeating: 0, count: E.count)), lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: 5) { f in
            let k = X.indices.filter { $0 >= E.count || $0 % 5 != f }; let q = Learner.fit(k.map { X[$0] }, k.map { Y[$0] }, k.map { W[$0] }, C: 0.3)
            let s = E.indices.filter { $0 % 5 == f }.map { ($0, Wish.dot(X[$0], q.w) + q.b + 3 * E[$0].show.squareRoot()) }; lock.withLock { for (i, v) in s { held.value[i] = v } }
        }
        let h = held.value; var best: (Float, Float) = (-1, 0)
        for t in E.indices.filter({ E[$0].yes }).map({ h[$0] }).sorted() { let inn = E.indices.filter { h[$0] >= t }, f = 2 * Float(inn.filter { E[$0].yes }.count) / Float(inn.count + yes); if f > best.0 { best = (f, t) } }
        w = m.w; b = m.b; bar = best.1
    }
    public mutating func add(_ l: [(id: String, yes: Bool)], _ V: (String) -> Seen?) {
        for (id, yes) in l { if let v = V(id) { examples.removeAll { $0.id == id }; examples.append(Example(id: id, print: v.print, show: show(v), yes: yes)) } }; if examples.count > 400 { examples.removeFirst(examples.count - 400) }
    }
    /// The first photos to ask about: mostly clear matches, and some where Vision was less sure.
    public func first(_ V: [String: Seen]) -> [String] {
        let l = V.filter { !$0.value.secret }.map { ($0.key, show($0.value)) }; var sure = l.filter { $0.1 >= 0.3 }.shuffled(); if sure.count < 12 { sure = Array(l.filter { $0.1 > 0 }.sorted { ($0.1, $0.0) > ($1.1, $1.0) }.prefix(24)) }
        let a = fill(apart(sure.map(\.0), V, 16), sure.map(\.0), 12), near = apart(l.filter { $0.1 > 0 && $0.1 < 0.3 }.map(\.0).filter { !a.contains($0) }.shuffled(), V, 24 - a.count); return a + near
    }
    /// The next ones to ask about: those closest to the line.
    public func closest(_ V: [String: Seen]) -> [String] {
        let known = Set(examples.map(\.id)), s = V.filter { !known.contains($0.key) && !$0.value.secret }.map { ($0.key, score($0.value)) }.sorted { $0.1 > $1.1 }.prefix(400)
        let l = s.sorted { abs($0.1 - bar) < abs($1.1 - bar) }.map(\.0); return fill(apart(l, V, 24), l, 12)
    }
    /// Near copies are better than too few photos.
    private func fill(_ a: [String], _ l: [String], _ n: Int) -> [String] { a.count >= n ? a : a + l.filter { !a.contains($0) }.prefix(n - a.count) }
    /// Leaves out near copies, so no answer is asked for twice.
    private func apart(_ l: [String], _ V: [String: Seen], _ n: Int) -> [String] { var o: [String] = []; for i in l { if o.count >= n { break }; if !o.contains(where: { distance(V[$0]!.print, V[i]!.print) < 0.3 }) { o.append(i) } }; return o }
}

public extension Words {
    /// Everything Apple's Vision model can name in a photo.
    static let all: [String] = ((try? VNClassifyImageRequest().supportedIdentifiers()) ?? []).sorted()
    private static let same: [String: [String]] = [
        "scenery": ["mountain", "beach", "sunset_sunrise", "waterfall", "canyon", "river", "lake", "hill", "cliff", "forest", "ocean", "island", "desert"], "landscape": ["mountain", "beach", "sunset_sunrise", "waterfall", "canyon", "river", "lake", "hill", "cliff", "forest", "ocean"], "nature": ["mountain", "forest", "river", "waterfall", "lake", "flower", "trail"],
        "pet": ["dog", "cat", "hamster", "rabbit", "fish", "bird"], "yard": ["garden", "lawn", "patio", "backyard", "grass", "shrub"], "backyard": ["garden", "lawn", "patio", "grass"], "garden": ["garden", "flower", "shrub", "vegetable_garden"], "sunset": ["sunset_sunrise"], "sunrise": ["sunset_sunrise"],
        "car": ["car"], "truck": ["truck", "semi_truck"], "bike": ["bicycle"], "biking": ["bicycle", "cycling"], "sea": ["ocean", "beach"], "ocean": ["ocean", "beach"], "swim": ["swimming", "pool"], "swimming": ["swimming", "pool"], "boat": ["boat", "sailboat", "speedboat", "motorboat", "rowboat", "ship"], "sport": ["sport", "soccer", "baseball", "basketball", "tennis", "football", "volleyball"],
        "baking": ["baked_goods", "cake", "cookie", "bread"], "meal": ["food"], "dinner": ["food"], "cooking": ["food", "cookware", "kitchen"], "plane": ["airplane"], "fireworks": ["fireworks"], "concert": ["concert", "stage"], "wedding": ["wedding", "wedding_dress", "bride"], "art": ["painting", "sculpture", "drawing"], "snow": ["snow", "snowman", "snowboarding", "skiing", "sledding"], "winter": ["snow", "snowman", "skiing"], "ski": ["skiing", "ski_equipment"]]
    /// The labels that fit what someone typed. `close` is true when nothing matched exactly and these are only near in meaning.
    static func match(_ typed: String, _ L: [String] = Words.all) -> (labels: [String], close: Bool) {
        let skip: Set<String> = ["my", "our", "the", "a", "an", "of", "in", "at", "on", "and", "with", "photos", "photo", "pictures", "picture", "pics", "all", "best", "family"], have = Set(L)
        let t = typed.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty && !skip.contains($0) }; guard !t.isEmpty else { return ([], false) }
        func forms(_ w: String) -> [String] { var o = [w]; if w.hasSuffix("ies") { o.append(w.dropLast(3) + "y") }; if w.hasSuffix("es") { o.append(String(w.dropLast(2))) }; if w.hasSuffix("s") { o.append(String(w.dropLast())) }; return o }
        for f in forms(t.joined(separator: "_")) + forms(t.joined()) where have.contains(f) && same[f] == nil { return ([f], false) }
        var out: [String] = []
        for w in t { let f = forms(w); if let k = f.first(where: { same[$0] != nil }) { out += same[k]!.filter(have.contains) } else { let whole = f.filter(have.contains); out += whole.isEmpty ? L.filter { l in !Set(l.split(separator: "_").map(String.init)).isDisjoint(with: f) } : whole } }
        let narrow = out.filter { !wide.contains($0) && !(t.count > 1 && $0 == "water") }; if !out.isEmpty { var s = Set<String>(); return (Array((narrow.isEmpty ? out : narrow).filter { s.insert($0).inserted }.prefix(14)), false) }
        guard let e = NLEmbedding.wordEmbedding(for: .english) else { return ([], true) }
        let near = L.filter { !wide.contains($0) }.map { l in (l, t.map { w in l.split(separator: "_").map { e.distance(between: w, and: String($0)) }.min() ?? 2 }.min() ?? 2) }.filter { $0.1 < 0.86 }.sorted { ($0.1, $0.0) < ($1.1, $1.0) }; return (near.prefix(8).map(\.0), true)
    }
}
