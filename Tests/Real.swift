// A check on the person's own library. It reads photos on this Mac and prints counts only: no names, dates, places, album titles or pictures.
// Filling, undoing and deleting happen in memory. The real library object is private here and its changing functions are never called.
#if TESTING
import SwiftUI
import Photos

final class LookOnly: PhotoLibrary, @unchecked Sendable {
    let pretend = false
    private let real = ApplePhotos(), lock = NSLock(); private var mine: [String: [String]] = [:], gone = Set<String>()
    var held: [String: [String]] { lock.withLock { mine } }; var deleted: Int { lock.withLock { gone.count } }
    func photos(_ say: @escaping @Sendable (Double) -> Void) async -> [Photo] { let l = await real.photos(say), g = lock.withLock { gone }; return l.filter { !g.contains($0.id) } }
    func picture(_ id: String, _ side: Int) async -> CGImage? { await real.picture(id, side) }
    func albumExists(_ path: [String]) async -> Bool { if lock.withLock({ mine[path.joined(separator: "/")] != nil }) { return true }; return await real.albumExists(path) }
    func inAlbum(_ path: [String]) async -> Set<String> { await real.inAlbum(path).union(lock.withLock { mine[path.joined(separator: "/")] ?? [] }) }
    func albums() async -> [Shelf] { await real.albums() + lock.withLock { mine.filter { !$0.value.isEmpty }.map { Shelf(id: "mine/" + $0.key, path: $0.key.components(separatedBy: "/"), count: $0.value.count, cover: $0.value.first) } } }
    func inside(_ a: String) async -> [String] { a.hasPrefix("mine/") ? lock.withLock { mine[String(a.dropFirst(5))] ?? [] } : await real.inside(a) }
    func fill(_ plan: [(path: [String], ids: [String])], _ say: @escaping @Sendable (Double) -> Void) async throws -> (Filled, [Added]) {
        var r = Filled(), log: [Added] = []
        for (path, ids) in plan { let n = path.joined(separator: "/"), have = await inAlbum(path), new = ids.filter { !have.contains($0) }; lock.withLock { mine[n, default: []] += new }; log.append(Added(album: n, path: path, ids: new, made: false)); r.photos += new.count; r.already += ids.count - new.count }
        say(1); return (r, log)
    }
    func unfill(_ a: [Added]) async throws { lock.withLock { for q in a { let s = Set(q.ids); mine[q.album]?.removeAll { s.contains($0) } } } }
    func delete(_ ids: [String]) async throws -> Bool { lock.withLock { gone.formUnion(ids) }; return true }
}

enum Test {
    static let base: URL? = URL(fileURLWithPath: ProcessInfo.processInfo.environment["WORK"]!)
    @MainActor static var bad = 0, started = false
    @MainActor static func say(_ t: String) { print(t) }
    @MainActor static func check(_ ok: Bool, _ t: String) { say((ok ? "ok    " : "FAIL  ") + t); if !ok { bad += 1 } }
    @MainActor static func wait(_ s: @escaping () -> Bool, _ what: String, _ sec: Double) async -> Bool { let t = Date(); while !s() { if Date().timeIntervalSince(t) > sec { check(false, "waited too long: " + what); return false }; try? await Task.sleep(nanoseconds: 50_000_000) }; return true }
    @MainActor static func quiet(_ e: Engine) -> Bool { let b = e.trouble != nil; e.trouble = nil; return b }          // messages can hold names, so only whether there was one
    static func counts() -> [Int] { let u = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil); var n = 0; u.enumerateObjects { c, _, _ in n += PHAsset.fetchAssets(in: c, options: nil).count }; return [PHAsset.fetchAssets(with: nil).count, u.count, PHCollectionList.fetchCollectionLists(with: .folder, subtype: .any, options: nil).count, n] }
    @MainActor static func run(_ e: Engine) {
        if started { return }; started = true; setvbuf(stdout, nil, _IONBF, 0)
        Task {
            say("asking for Photos access"); guard await ApplePhotos.ask() else { say("NO ACCESS"); exit(2) }
            let before = counts(); say("library: \(before[0]) photos and videos, \(before[1]) albums, \(before[2]) folders")
            await walk(e); let after = counts(); check(before == after, "the real library is unchanged: the same number of photos, albums, folders and photos in albums")
            say(bad == 0 ? "ALL GOOD" : "\(bad) FAILED"); exit(bad == 0 ? 0 : 1)
        }
    }
    @MainActor static func walk(_ e: Engine) async {
        let l = LookOnly(); var t = Date(); func took() -> String { let s = Date().timeIntervalSince(t); t = Date(); return String(format: "%.1f s", s) }
        e.open(l); guard await wait({ e.screen == .months || e.screen == .choose || e.screen == .judge }, "opening the library", 120) else { return }
        say("      opened in \(took()): \(e.photos.count) photos in \(e.months.count) months, \(e.names.count) people with names")
        check(e.brain.judged > 0 && e.brain.taste != nil, "the saved answers open (\(e.brain.answers.count) answers, \(e.brain.active.count) in use, \(e.brain.rules.count) rules, \(e.finished.count) months finished)"); guard e.brain.taste != nil else { return }
        if e.screen == .choose { e.choose(Set(Kind.allCases)); _ = await wait({ e.screen == .months }, "choosing albums", 30) }; e.kinds = Set(Kind.allCases)
        // covers
        check(e.months.allSatisfy { m in e.covers[m.id].map { e.photo($0).map { monthKey($0.date) == m.id && !$0.screenshot } ?? false } ?? true }, "each cover comes from its own month and is no screenshot (\(e.covers.count) of \(e.months.count) months have one)")
        check(e.names.allSatisfy { e.faces[$0.0] != nil }, "every person has a face picture")
        // the months that aren't in use
        for s in e.brain.unused { let n = e.brain.active.count; e.useAgain(s); _ = await wait({ !e.checking }, "using a month again", 60); check(e.brain.use.contains(s) && e.brain.active.count > n, "a review that wasn't in use can be used again (\(n) to \(e.brain.active.count) answers)"); if let v = e.brain.versions.last, let b = v.before, let a = v.after { say(String(format: "      on unseen answers: %.0f%% before, %.0f%% after", b, a)) } }
        // the next two months
        for round in 0..<2 {
            guard let m = round == 0 ? e.next : e.months.first(where: { $0.state == .fresh && $0.count >= 40 && $0.id != e.review?.month }) else { break }
            e.screen = .months; _ = took(); e.start(m.id); guard await wait({ e.screen == .review }, "sorting a month", 400) else { return }; let r = e.review!; let note = quiet(e)
            say("      month \(round + 1): \(r.cards.count) of \(m.count) photos sorted in \(took()), \(r.cards.filter { $0.spot.inAlbum && !$0.hidden }.count) picked, \(r.cards.filter(\.unsure).count) close calls, \(r.events.count) events, \(r.cards.filter { $0.spot == .delete }.count) suggested to delete, \(r.cards.filter(\.hidden).count) hidden papers" + (note ? ", some photos couldn't be opened" : ""))
            check(!r.cards.contains { $0.spot == .delete && e.photo($0.id)?.favorite == true }, "no favorite is suggested for deletion"); check(r.cards.allSatisfy { (0...1).contains($0.score) } && !e.reasons(r.cards[0]).isEmpty, "every photo has a score, and reasons")
            check(r.cards.allSatisfy { e.photo($0.id).map { monthKey($0.date) == m.id } ?? false }, "only photos of that month are in it")
            try? await Task.sleep(nanoseconds: 1_500_000_000); let vis = r.cards.filter { !$0.hidden }; check(Set(e.shown) == Set(vis.map(\.id)) && e.shown.count == vis.count, "every photo is on the page exactly once (\(e.shown.count))")
            if round == 0 {
                let start = r.cards.map(\.spot), some = Array(vis.filter { $0.spot == .out }.prefix(4)).map(\.id); e.selected = Set(some); e.move(.event("Keepsake check")); await e.makePlan(); check(!some.isEmpty && Set(e.plan.first { $0.path.last == "Keepsake check" }?.ids ?? []) == Set(some), "\(some.count) photos move into a new album together"); e.undoMove(); check(e.review!.cards.map(\.spot) == start, "and one Undo puts them back")
                e.selected = Set(vis.prefix(1).map(\.id)); e.selectSimilar(); say("      Select similar: 1 photo became \(e.selected.count) of \(vis.count)"); e.selected = []; e.moved = []
                if let n = e.names.first(where: { q in vis.contains { e.photo($0.id)!.people.contains(q.0) } })?.0 { let f = e.find(n); check(!f.isEmpty && f.allSatisfy { e.photo($0.id)!.people.contains(n) }, "finding a person by name works (\(f.count) photos)") }
                if let w = NSApp.windows.first(where: \.isVisible) { func sv(_ v: NSView) -> NSScrollView? { if let s = v as? NSScrollView, s.documentView!.frame.height > 900 { return s }; return v.subviews.lazy.compactMap(sv).first }
                    if let s = w.contentView.flatMap(sv) { var worst = 0.0, sum = 0.0; let k = Int(min(120, (s.documentView!.frame.height - s.contentView.bounds.height) / 60)); for i in 0..<max(1, k) { let t = Date(); s.contentView.scroll(to: NSPoint(x: 0, y: CGFloat(i * 60))); s.reflectScrolledClipView(s.contentView); w.contentView?.layoutSubtreeIfNeeded(); w.displayIfNeeded(); try? await Task.sleep(nanoseconds: 1_000_000); let d = Date().timeIntervalSince(t) * 1000; worst = max(worst, d); sum += d }; say(String(format: "      scrolling: %.0f ms a step, slowest %.0f ms", sum / Double(max(1, k)), worst)); check(sum / Double(max(1, k)) < 34, "scrolling keeps up with real photos") } }
                // fill, undo, fill again, in memory
                if let one = vis.first(where: { $0.spot == .out }) { e.toggle(one.id) }; e.albumPeople = Set(e.names.prefix(2).map(\.0)); await e.makePlan(); let spots = e.review!.cards.map(\.spot), want = Set(e.plan.flatMap(\.ids)); e.fill(); guard await wait({ e.screen == .done && !e.checking }, "filling", 90) else { return }; _ = quiet(e)
                let full = l.held.mapValues(Set.init); check(full.values.reduce(Set()) { $0.union($1) }.isSubset(of: want) && !r.cards.contains { $0.hidden && want.contains($0.id) }, "filling adds only approved photos and no private paper (\(want.count) photos, \(e.plan.count) albums)")
                e.undoLastFill(); _ = await wait({ e.screen == .review }, "undoing", 30); check(l.held.values.allSatisfy(\.isEmpty) && e.review!.cards.map(\.spot) == spots, "Undo takes them all out and keeps every choice"); await e.makePlan(); e.fill(); _ = await wait({ e.screen == .done && !e.checking }, "filling again", 90); check(l.held.mapValues(Set.init) == full && l.held.values.allSatisfy { Set($0).count == $0.count }, "filling again gives the same albums, nothing twice")
                let del = e.toDelete.count, n = e.photos.count; if del > 0 { e.deleteNow(); _ = await wait({ e.deleted != nil }, "deleting in memory", 90); check(l.deleted == del && e.photos.count == n - del, "deleting takes only the \(del) confirmed photos (in memory)") }
            } else {
                let had = l.held.mapValues(Set.init), know = e.brain.scores.count; e.finishOnly(); _ = await wait({ !e.checking }, "finishing without filling", 90); check(l.held.mapValues(Set.init) == had && e.brain.scores.count > know, "finishing without filling changes no album, and it still learns")
            }
        }
        // the albums that are there, and looking at a month without sorting it
        await e.loadShelves(); let real = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil).count; say("      albums listed: \(e.shelves!.count), Photos counts \(real), in \(took())"); check(e.shelves!.count >= real * 95 / 100 && e.shelves!.contains { $0.count > 0 && $0.cover != nil }, "My albums lists the albums in Photos")
        if let s = e.shelves!.filter({ !$0.id.hasPrefix("mine/") }).max(by: { $0.count < $1.count }) { _ = took(); e.show(s); _ = await wait({ e.screen == .shelf }, "opening the largest album", 60); say("      the largest album: \(e.look!.parts.flatMap(\.ids).count) of \(s.count) photos shown in \(took())"); try? await Task.sleep(nanoseconds: 1_000_000_000) }
        let oct = "2026-10"; e.look = nil; _ = took(); e.showMonth(oct); _ = await wait({ e.look?.month == oct }, "opening October", 60); say("      October opens in \(took()) with \(e.look!.parts.count) parts, \(Set(e.look!.parts.flatMap(\.ids)).count) photos"); check(e.look!.parts.count > 1, "October's photos show under their albums")
        // October from the start, by a version that hasn't seen the person's October answers
        let src = "review \(oct)", truth = Dictionary(e.brain.answers.filter { $0.source == src }.map { ($0.id, $0.yes) }, uniquingKeysWith: { $1 })
        if truth.isEmpty { say("      no October answers are saved, so there is nothing to compare with") } else {
            let keep = e.brain; if e.brain.use.contains(src) { e.brain.use.removeAll { $0 == src }; e.brain.taste = Learner.learn(e.brain.active, e.brain.scale!, e.brain.library) }; e.finished[oct] = nil; try? FileManager.default.removeItem(at: e.folder.appendingPathComponent("reviews/\(oct).plist")); _ = took(); e.start(oct); guard await wait({ e.screen == .review && e.review?.month == oct }, "sorting October", 400) else { return }; _ = quiet(e)
            let c = e.review!.cards.filter { !$0.hidden && truth[$0.id] != nil }, ok = c.filter { $0.spot.inAlbum == truth[$0.id]! }.count, sure = c.filter { !$0.unsure }, okSure = sure.filter { $0.spot.inAlbum == truth[$0.id]! }.count
            say("      October: \(e.review!.cards.count) photos sorted in \(took()), \(c.count) have the person's answer: \(100 * ok / max(1, c.count))% correct, \(100 * okSure / max(1, sure.count))% without the close calls. Added by the person: \(c.filter { !$0.spot.inAlbum && truth[$0.id]! }.count), taken out: \(c.filter { $0.spot.inAlbum && !truth[$0.id]! }.count). Saved for 0.8: \(keep.scores.first { $0.month == oct }?.percent ?? -1)%"); check(c.count > 20, "October was compared with the person's own choices"); e.brain = keep
        }
        for m in ["2026-10", "2026-11", "2026-12"] {
            e.finished[m] = nil; try? FileManager.default.removeItem(at: e.folder.appendingPathComponent("reviews/\(m).plist")); e.start(m); guard await wait({ e.screen == .review && e.review?.month == m }, "sorting \(m)", 400) else { return }; _ = quiet(e); let r = e.review!, B = r.best.compactMap { e.photo($0) }, most = Dictionary(grouping: B) { dayKey($0.date) }.values.map(\.count).max() ?? 0
            let g = r.cards.filter { $0.spot.good && !$0.hidden }.sorted { $0.score > $1.score }, was = g.prefix(Int((Double(g.count) * 0.25).rounded())).compactMap { e.photo($0.id) }, mostWas = Dictionary(grouping: was) { dayKey($0.date) }.values.map(\.count).max() ?? 0
            say("      Best of, \(m): \(B.count) photos, at most \(most) from one day. Before: \(was.count), at most \(mostWas)"); check(most <= 3, "Best of isn't crowded by one day")
        }
        // birthdays: the people with the most, the middle and the fewest photos
        let N = e.names, pick = N.isEmpty ? [] : Array(Set([0, N.count / 2, N.count - 1])).sorted()
        for (k, i) in pick.enumerated() { e.screen = .people; _ = took(); e.findPerson(N[i].0); guard await wait({ e.screen == .people && e.person != nil }, "a birthday album", 500) else { return }; _ = quiet(e); let p = e.person!, all = Set(p.picks.map(\.id) + p.rest.map(\.id))
            say("      person \(k + 1): \(p.tagged) photos, \(p.looked) looked at, \(p.picks.count) suggested, \(p.rest.count) not, in \(took())"); check(all.count == p.tagged && p.picks.count + p.rest.count == p.tagged && N[i].1 == p.tagged && p.rest.allSatisfy { !$0.why.isEmpty }, "all their photos are on the page once, and the number under the face matches"); check(p.picks.allSatisfy { e.photo($0.id)!.people.contains(p.name) }, "they are tagged in every suggested photo"); check(p.picks.allSatisfy { $0.score != nil }, "every suggested photo has a score") }
        // albums from a word
        for (k, word) in ["beach", "dog"].enumerated() {
            e.screen = .albums; e.wish = nil; _ = took(); let f = Words.match(word); e.startWish("Keepsake check \(k)", f.labels); guard await wait({ e.screen == .albums }, "looking for a word", 500) else { return }; if quiet(e) || e.wish == nil { say("      word \(k + 1): too few photos to learn from"); continue }
            let asked = e.wish!.ask.count; e.teachWish(); guard await wait({ e.wish?.stage == .picks || e.trouble != nil }, "learning a word", 90) else { return }; if quiet(e) { say("      word \(k + 1): too few to learn from"); continue }
            let on = e.wish!.on; say("      word \(k + 1): asked about \(asked), looked at \(e.wish!.looked), \(e.wish!.picks.count) suggested, in \(took())"); if on.isEmpty { continue }; e.fillWish(); _ = await wait({ e.wish?.stage == .done && e.screen == .albums }, "filling a word album", 90); check(Set(l.held["Keepsake check \(k)"] ?? []) == on, "exactly the picked photos go in the album"); e.undoWish(); _ = await wait({ e.wish?.added == nil }, "undoing", 90); check((l.held["Keepsake check \(k)"] ?? []).isEmpty, "and Undo takes them out")
        }
    }
}
#endif
