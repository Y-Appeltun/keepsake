// Runs the whole flow and remembers where the person was. Everything is saved in one folder on this Mac.
import SwiftUI
import Photos

@MainActor final class Engine: ObservableObject {
    enum Screen: Equatable { case welcome, loading(String), choose, judge, months, working, review, filling, done, people, albums, rules, shelf }
    @Published var screen: Screen = .welcome
    @Published var brain = Brain()
    @Published var photos: [Photo] = []
    @Published var queue: [String] = []
    @Published var judged: [(id: String, yes: Bool)] = []          // the photos to judge first
    @Published var review: Review?
    @Published var progress = 0.0
    @Published var step = ""
    @Published var finished: [String: Done] = [:]
    @Published var birthdays: [Birthday] = []
    @Published var albumPeople: Set<String> = []
    @Published var person: PersonPage?
    @Published var kinds: Set<Kind>?                                    // the albums to make; nil until the person chose
    @Published var filled = true                                        // false: the last month was finished without filling albums
    func makes(_ k: Kind) -> Bool { (kinds ?? Set(Kind.allCases)).contains(k) }
    var albumNames: [String: String] = [:]                              // a tag in Photos to the album name, when they differ
    @Published var covers: [String: String] = [:]                       // a month to the photo on its tile
    @Published var faces: [String: String] = [:]                        // a person to the photo on their tile
    @Published var showScores = false
    @Published var settings = false
    @Published var showRest = false                                     // the photos that weren't picked, on the birthdays page
    @Published var big: String?                                         // the photo that's open large
    @Published var reading: Double?                                     // how much of the library has been read
    @Published var settled: Set<String> = []                            // photos the person moved: they show where they are now, the rest where they were suggested
    @Published var cursor: String?                                      // the photo the arrow keys are on
    var anchor: String?, shown: [String] = []                           // the last photo clicked, and the order on the page
    @Published var lastFill: [Added]?                                   // what the last fill added, for Undo
    @Published var selected: Set<String> = []                           // photos picked with a box on the review page
    @Published var moved: [(id: String, spot: Spot, touched: Bool)] = []      // where they were before the last move, for Undo
    @Published var wishes: [Wish] = []                                  // the person's own albums, each made from a word
    @Published var wish: WishPage?
    private var best: [String: String] = [:]                            // covers chosen after a month was sorted
    @Published var plan: [(path: [String], ids: [String], new: Bool, have: Int)] = []
    @Published var result: Filled?
    @Published var trouble: String?
    @Published var deleted: Int?
    @Published var checking = false                                     // learning from the last review, in the background
    struct Done: Codable { var ids: Set<String>, added: [Added], date: Date }
    struct Saved: Codable { var birthdays: [Birthday], people: Set<String>, finished: [String: Done], queue: [String], answers: [String: Bool], albumNames: [String: String]?, kinds: Set<Kind>?, covers: [String: String]?, showScores: Bool? }

    private(set) var lib: PhotoLibrary = PretendPhotos()
    private(set) var at: [String: Photo] = [:]
    private var seen: [String: Seen] = [:], days = Days([]), job: Task<Void, Never>?
    var pretend: Bool { lib.pretend }
    let base: URL
    var folder: URL { base.appendingPathComponent(pretend ? "Example" : "My photos") }
    static let first = 100, least = 50

    init(base: URL? = nil) {
        // The folder keeps the app's first name, so answers from before the rename are still found.
        self.base = base ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Photo Sorter")
        if base == nil, ApplePhotos.allowed, FileManager.default.fileExists(atPath: self.base.appendingPathComponent("My photos/brain.plist").path) { open(ApplePhotos()) }
    }

    // MARK: saving
    private func write<T: Encodable>(_ v: T, _ name: String) {
        let e = PropertyListEncoder(); e.outputFormat = .binary; let u = folder.appendingPathComponent(name)
        do { try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]); try e.encode(v).write(to: u, options: .atomic) } catch { trouble = "This couldn’t be saved: \(error.localizedDescription)" }
    }
    private func read<T: Decodable>(_ t: T.Type, _ name: String) -> T? { (try? Data(contentsOf: folder.appendingPathComponent(name))).flatMap { try? PropertyListDecoder().decode(t, from: $0) } }
    func save() { write(brain, "brain.plist"); saveMore() }
    func saveMore() { write(Saved(birthdays: birthdays, people: albumPeople, finished: finished, queue: queue, answers: Dictionary(judged.map { ($0.id, $0.yes) }, uniquingKeysWith: { $1 }), albumNames: albumNames, kinds: kinds, covers: best, showScores: showScores), "state.plist") }
    private let disk = DispatchQueue(label: "reviews"); private var saving: Task<Void, Never>?; private var unsaved: Review?
    /// Saved a moment after the last change, away from the screen, so a large month stays quick. Quitting and leaving the page save at once.
    func saveReview() { guard screen == .review || screen == .working, let r = review else { return }; unsaved = r; saving?.cancel(); saving = Task { try? await Task.sleep(nanoseconds: 300_000_000); if !Task.isCancelled { flush(false) } } }
    func flush(_ now: Bool = true) {
        saving?.cancel(); if let r = unsaved { unsaved = nil; let u = folder.appendingPathComponent("reviews/\(r.month).plist"); disk.async { let p = PropertyListEncoder(); p.outputFormat = .binary; try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try? p.encode(r).write(to: u, options: .atomic) } }
        if now { disk.sync {} }
    }
    private func dropReview(_ m: String) { saving?.cancel(); unsaved = nil; disk.sync { try? FileManager.default.removeItem(at: folder.appendingPathComponent("reviews/\(m).plist")) } }

    // MARK: starting
    func allowPhotos() { Task { if await ApplePhotos.ask() { open(ApplePhotos()) } else { trouble = "Keepsake needs full access to Photos. In System Settings, open Privacy & Security, then Photos, and choose Full Access for Keepsake." } } }
    #if TESTING
    func tryExample() { open(PretendPhotos()) }
    #endif
    func open(_ l: PhotoLibrary) {
        lib = l; knowsFolder = false; brain = read(Brain.self, "brain.plist") ?? Brain(); seen = [:]; review = nil; let s = read(Saved.self, "state.plist")
        birthdays = s?.birthdays ?? []; albumPeople = s?.people ?? []; albumNames = s?.albumNames ?? [:]; kinds = s?.kinds; person = nil; best = s?.covers ?? [:]; showScores = s?.showScores ?? false; selected = []; moved = []; wish = nil; wishes = read([Wish].self, "wishes.plist") ?? []; brain.asked.removeAll(where: \.written); brain.rules.removeAll(where: \.written); finished = s?.finished ?? [:]; queue = s?.queue ?? []; judged = queue.compactMap { q in s?.answers[q].map { (q, $0) } }
        screen = .loading("Reading your library"); reading = 0
        Task {
            await refresh(); reading = nil; if photos.count < 60 { trouble = "There are only \(photos.count) photos here, which is too few to learn from."; screen = .welcome; return }
            if kinds == nil { screen = .choose } else { await go() }
        }
    }
    private func go() async { if brain.taste != nil { screen = .months } else { screen = .loading("Choosing photos to start with"); await prepare() } }
    func choose(_ k: Set<Kind>) { kinds = k; saveMore(); Task { await go() } }
    /// Leaves out the kinds of album the person doesn't want. A photo that would go in one of them stays in the library, in no album.
    private func wanted(_ r: Review) -> Review {
        var r = r; let off: [(Kind, Spot, String)] = [(.memes, .memes, "Looks like a meme"), (.house, .house, "Looks like a house project"), (.ai, .ai, "Looks like an AI picture")]
        for (k, s, w) in off where !makes(k) { for i in r.cards.indices where r.cards[i].spot == s { r.cards[i].spot = .out; r.cards[i].first = .out; r.cards[i].why = w } }
        if !makes(.events) { r.events = [] }; r.useBest = makes(.best); r.usePrint = makes(.print); return r
    }
    func refresh() async { photos = await lib.photos { v in Task { @MainActor in if self.reading != nil { self.reading = v } } }; at = Dictionary(photos.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }); let p = photos, b = birthdays; days = await Task.detached { Days(p, birthdays: b) }.value
        let mine = best, names = names.map(\.0); (covers, faces) = await Task.detached { (Engine.covers(p).merging(mine) { $1 }, Dictionary(uniqueKeysWithValues: names.compactMap { n in People.cover(p, n).map { (n, $0) } })) }.value
    }
    /// A face for every month: a liked photo with smiling people if there is one. Never a screenshot.
    nonisolated static func covers(_ X: [Photo]) -> [String: String] {
        func f(_ x: Photo) -> Double { (x.favorite ? 3 : 0) + (x.people.isEmpty ? 0 : 1) + (x.faceCount > 0 && x.faceCount <= 5 ? 1 : 0) + x.smile + (x.edited ? 0.3 : 0) + (x.video ? -4 : 0) }
        return Dictionary(grouping: X.filter { !$0.screenshot }) { monthKey($0.date) }.compactMapValues { l in l.max { (f($0), $0.date) < (f($1), $1.date) }?.id }
    }
    func startOver() { job?.cancel(); saving?.cancel(); unsaved = nil; disk.sync {}; try? FileManager.default.removeItem(at: folder); brain = Brain(); queue = []; judged = []; finished = [:]; review = nil; kinds = nil; best = [:]; wishes = []; wish = nil; screen = .welcome }

    /// Measures pictures, a few at a time. What was measured is kept, so nothing is done twice.
    private func measure(_ ids: [String], _ say: @escaping (Double) -> Void) async -> Int {
        let todo = ids.filter { seen[$0] == nil }, lib = lib; var n = 0, bad = 0
        await withTaskGroup(of: (String, Seen?).self) { g in
            var it = todo.makeIterator(); func next() { if let id = it.next(), !Task.isCancelled { g.addTask(priority: .userInitiated) { guard let im = await lib.picture(id, 512) else { return (id, nil) }; return (id, Look.at(im)) } } }
            for _ in 0..<6 { next() }
            for await (id, v) in g { n += 1; if let v { seen[id] = v } else { bad += 1 }; say(Double(n) / Double(max(1, todo.count))); next() }
        }
        return bad
    }
    /// A random sample of the library: what "normal" looks like here, and the photos to judge.
    private func prepare() async {
        let p = photos, known = queue
        let (sample, ask) = await Task.detached { () -> ([String], [String]) in
            var g = SystemRandomNumberGenerator(); let m = Sorter.moments(p).shuffled(using: &g); var s: [String] = [], q: [String] = []
            for l in m { let start = Int.random(in: 0..<l.count), part = l[max(0, min(start, l.count - 8))..<min(l.count, max(0, min(start, l.count - 8)) + 8)]; s += part.map { p[$0].id }; if q.count < 130, !p[l[start]].video { q.append(p[l[start]].id) }; if s.count >= 400 && q.count >= 130 { break } }
            s += Sorter.moments(p).filter { $0.contains { p[$0].favorite } }.shuffled(using: &g).prefix(60).flatMap { $0.prefix(8).map { p[$0].id } }; return (Array(Set(s)), q)
        }.value
        if known.isEmpty { queue = ask }; screen = .judge; saveMore()
        job = Task { step = "Getting to know your library"; _ = await measure(Array(Set(sample + queue))) { self.progress = $0 }; step = ""; progress = 1 }
    }
    var ready: Bool { judged.count >= Engine.least }
    func judge(_ yes: Bool) { guard judged.count < queue.count else { return }; judged.append((queue[judged.count], yes)); saveMore(); if judged.count >= Engine.first { learnFirst() } }
    func unjudge() { if !judged.isEmpty { judged.removeLast(); saveMore() } }
    func learnFirst() {
        screen = .loading("Learning what you like")
        Task {
            await job?.value; let said = Dictionary(judged.map { ($0.id, $0.yes) }, uniquingKeysWith: { $1 })
            guard Set(said.values).count == 2 else { trouble = "You made the same choice for every photo, so there is nothing to learn from yet. Use Back to change a few."; screen = .judge; if judged.count >= Engine.first { judged.removeLast() }; return }
            let X = photos.filter { seen[$0.id] != nil }, V = X.map { seen[$0.id]! }, d = days; var b = brain
            b = await Task.detached { [b] in
                var b = b; let x = Sorter.inputs(X, V, d); b.scale = Scale(x); b.library = Array(x.shuffled().prefix(400)); b.answers = []
                for (i, p) in X.enumerated() { if let y = said[p.id] { b.answers.append(Answer(id: p.id, month: monthKey(p.date), yes: y, x: x[i], weight: 1, source: "judged")) } else if p.favorite { b.answers.append(Answer(id: p.id, month: monthKey(p.date), yes: true, x: x[i], weight: 0.3, source: "favorite")) } }
                b.start(); return b
            }.value
            brain = b; seen = [:]; save(); screen = .months
        }
    }

    // MARK: a month
    struct Month: Identifiable { var id: String, count: Int, new: Int, state: State; enum State { case fresh, open, done } }
    var months: [Month] {
        Dictionary(grouping: photos, by: { monthKey($0.date) }).map { m, l in
            let d = finished[m]; return Month(id: m, count: l.count, new: l.filter { !(d?.ids.contains($0.id) ?? false) }.count, state: FileManager.default.fileExists(atPath: folder.appendingPathComponent("reviews/\(m).plist").path) ? .open : d == nil ? .fresh : .done)
        }.sorted { $0.id > $1.id }
    }
    func start(_ m: String) { back = .months
        seen = looks("seen/\(m).plist") ?? [:]; selected = []; moved = []; settled = []; big = nil; cursor = nil; anchor = nil
        if let r = read(Review.self, "reviews/\(m).plist") { review = expect(r); settled = Set(r.cards.filter { $0.touched && $0.spot != $0.first }.map(\.id)); screen = .review; recheck(m); return }
        screen = .working; progress = 0; step = "Looking at your photos"
        job = Task {
            let old = finished[m]?.ids ?? [], X = photos.filter { monthKey($0.date) == m && !old.contains($0.id) }
            let bad = await measure(X.map(\.id)) { self.progress = $0 }; if Task.isCancelled { return }
            await findFolder()
            let Y = X.filter { seen[$0.id] != nil }, V = Y.map { seen[$0.id]! }; write(seen, "seen/\(m).plist")
            guard let scale = brain.scale, let taste = brain.taste, !Y.isEmpty else { trouble = "None of these photos could be opened. If they are in iCloud, check the connection and try again."; screen = .months; return }
            step = "Choosing"; let s = Sorter(scale: scale, taste: taste, rules: brain.rules, days: days, evergreens: brain.evergreens)
            let r = await Task.detached { s.sort(m, Y, V) }.value
            if Task.isCancelled { return }
            if bad > 0 { trouble = "\(bad) photos couldn’t be opened or checked for private papers, so they were skipped. They’ll be offered again next time." }
            review = offer(expect(wanted(r)), Y); cover(review!); saveReview(); screen = .review
        }
    }
    var back: Screen = .months
    func stop() { job?.cancel(); screen = back; back = .months }
    /// The month's tile shows its strongest photo, a liked one first.
    private func cover(_ r: Review) { if let c = r.cards.filter({ $0.spot.good && !$0.hidden && at[$0.id]?.video != true }).max(by: { ((at[$0.id]?.favorite ?? false) ? 1 : 0, $0.score) < ((at[$1.id]?.favorite ?? false) ? 1 : 0, $1.score) }) { best[r.month] = c.id; covers[r.month] = c.id; saveMore() } }

    // MARK: reviewing
    private func edit(_ id: String, _ f: (inout Card) -> Void) { guard let i = review?.cards.firstIndex(where: { $0.id == id }) else { return }; f(&review!.cards[i]); review!.cards[i].touched = true; saveReview() }
    /// Trips and holidays start as albums, and the person can turn them down. A busy day is only a guess, so the app asks.
    /// What was seen in a month's photos, without the ones whose text was never really read. Those are looked at again.
    private func looks(_ name: String) -> [String: Seen]? { read([String: Seen].self, name)?.filter { $0.value.sure } }
    /// Photos in an unfinished review whose text was never really read: private papers are hidden, and what can't be read stays out of the albums.
    private func recheck(_ m: String) { guard let r = review, r.month == m else { return }; let ids = r.cards.map(\.id).filter { seen[$0] == nil && at[$0] != nil }; if ids.isEmpty { return }
        job = Task { _ = await measure(ids) { _ in }; if Task.isCancelled || review?.month != m { return }; let there = Set(ids); write(seen, "seen/\(m).plist")
            for i in review!.cards.indices where there.contains(review!.cards[i].id) { let v = seen[review!.cards[i].id]; if v?.secret == true { review!.cards[i].hidden = true; review!.cards[i].spot = .out; review!.cards[i].why = "Looks like a private paper or a password" } else if v == nil && review!.cards[i].spot.inAlbum { review!.cards[i].spot = .out; review!.cards[i].why = "The text in this photo couldn’t be checked" } }
            saveReview() } }
    private func expect(_ r: Review) -> Review { var r = r; for i in r.events.indices where r.events[i].sure && r.events[i].say == nil { r.events[i].say = .yes }; return r }
    var allName: String { "All of \(monthName(review?.month ?? "2026-01"))" }
    /// "All of December" chosen for a photo from an event's day means only the month, not the event.
    private func exact(_ s: Spot, _ id: String) -> Spot { if s == .month, let p = at[id], review?.event(dayKey(p.date))?.say == .yes { return .event(allName) }; return s }
    func put(_ id: String, _ s: Spot) { let s = exact(s, id); edit(id) { $0.spot = s }; settled.insert(id) }
    /// Moves every selected photo at once. A favorite is never suggested for deletion, and a private paper never goes in an album.
    func move(_ s: Spot) {
        guard var r = review else { return }; moved = []
        for i in r.cards.indices where selected.contains(r.cards[i].id) && !r.cards[i].hidden && !(s == .delete && at[r.cards[i].id]?.favorite == true) { moved.append((r.cards[i].id, r.cards[i].spot, r.cards[i].touched)); r.cards[i].spot = exact(s, r.cards[i].id); r.cards[i].touched = true }
        settled.formUnion(moved.map(\.id)); review = r; selected = []; saveReview()
    }
    func undoMove() { guard var r = review else { return }; let was = Dictionary(moved.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }); for i in r.cards.indices { if let w = was[r.cards[i].id] { r.cards[i].spot = w.spot; r.cards[i].touched = w.touched; if w.spot == r.cards[i].first { settled.remove(w.id) } } }; review = r; moved = []; saveReview() }
    /// Adds photos of this month that look like the selected ones.
    func selectSimilar() {
        let from = selected.compactMap { seen[$0]?.print }; guard !from.isEmpty, let r = review else { return }
        for c in r.cards where !c.hidden { if let v = seen[c.id], from.contains(where: { distance($0, v.print) < 0.75 }) { selected.insert(c.id) } }
    }
    /// The album names a photo can move to this month: events with a yes, and names the person made up.
    var monthAlbums: [String] { guard let r = review else { return [] }; var o = r.events.filter { $0.say == .yes }.map(\.name); for c in r.cards { if case .event(let n) = c.spot, n != allName, !o.contains(n) { o.append(n) } }; return o }
    /// Photos of this month that show a word or a person, with the best matches first.
    func find(_ t: String) -> [Card] {
        let q = t.trimmingCharacters(in: .whitespaces).lowercased(), L = Words.match(q).labels
        return (review?.cards ?? []).filter { !$0.hidden }.compactMap { c -> (Card, Float)? in let who = at[c.id]?.people.contains { $0.lowercased().contains(q) } ?? false, v = seen[c.id]?.has(L) ?? 0; return who || v >= 0.2 ? (c, who ? 2 : v) : nil }.sorted { $0.1 > $1.1 }.map(\.0)
    }
    func reasons(_ c: Card) -> [(name: String, push: Float)] { brain.reasons(c.x) }
    func saw(_ id: String) -> [(String, Float)] { (seen[id]?.labels ?? [:]).filter { $0.value >= 0.2 }.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(6).map { (Words.plain($0.key), $0.value) } }
    func flipMore(_ name: String, _ id: String) { guard review?.more?[name] != nil else { return }; if review!.more![name]!.on.remove(id) == nil { review!.more![name]!.on.insert(id) }; saveReview() }
    func toggle(_ id: String) { edit(id) { $0.spot = $0.spot.inAlbum ? ($0.first == .delete ? .delete : .out) : ($0.first.inAlbum ? $0.first : .month) } }
    func note(_ id: String, _ n: Card.Note) { edit(id) { $0.note = n } }
    func apart(_ id: String) { let g = (review?.cards.map(\.group).max() ?? 0) + 1; edit(id) { $0.group = g; if $0.why.hasPrefix("A better photo") || $0.why.hasPrefix("A weaker shot") { $0.spot = .month } } }
    func together(_ id: String) {                       // joins the group of the photo before it
        guard let c = review?.cards, let i = c.firstIndex(where: { $0.id == id }), i > 0 else { return }; edit(id) { $0.group = c[i - 1].group }
    }
    func event(_ id: Int, _ f: (inout EventCard) -> Void) { guard let i = review?.events.firstIndex(where: { $0.id == id }) else { return }; f(&review!.events[i]); saveReview() }
    func work(_ id: Int) {                              // a work trip: its photos come out of the albums
        event(id) { $0.say = .work }; guard let e = review?.events.first(where: { $0.id == id }) else { return }
        for c in review!.cards where c.spot.inAlbum && !(at[c.id]?.favorite ?? false) && e.days.contains(dayKey(at[c.id]?.date ?? .distantPast)) { edit(c.id) { $0.spot = .out } }
    }
    func notWork(_ id: Int) { event(id) { $0.say = .yes }; guard let v = review?.events.first(where: { $0.id == id }) else { return }; for c in review!.cards where c.first.inAlbum && c.spot == .out && v.days.contains(dayKey(at[c.id]?.date ?? .distantPast)) { edit(c.id) { $0.spot = $0.first } } }
    func suggestions(_ kind: WritableKeyPath<Review, Bool>, _ on: Bool) { review?[keyPath: kind] = on; saveReview() }
    func flip(_ kind: WritableKeyPath<Review, Set<String>>, _ id: String) { if review?[keyPath: kind].remove(id) == nil { review?[keyPath: kind].insert(id) }; saveReview() }
    func keepAll() { for c in review?.cards ?? [] where c.spot == .delete { edit(c.id) { $0.spot = .out } } }
    func photo(_ id: String) -> Photo? { at[id] }
    func labels(_ id: String) -> [String] { (seen[id]?.labels ?? [:]).filter { $0.value >= 0.3 && !Words.wideLabel($0.key) }.sorted { $0.value > $1.value }.prefix(5).map(\.key) }

    /// Once per library: does it have a Birthdays folder from an earlier version?
    private var knowsFolder = false
    func findFolder() async { if knowsFolder { return }; let l = await lib.albums(); knowsFolder = true; People.folder = l.contains { $0.path.count > 1 && $0.path[0] == "Birthdays" } && !l.contains { $0.path.count > 1 && $0.path[0] == "People" } ? "Birthdays" : "People" }
    func makePlan() async { guard let r = review else { return }; await findFolder(); var o: [(path: [String], ids: [String], new: Bool, have: Int)] = []; for p in albumPlan(r, at, people: Dictionary(uniqueKeysWithValues: (makes(.birthdays) ? albumPeople : []).map { ($0, albumNames[$0] ?? $0) })) { let there = await lib.inAlbum(p.path); o.append((p.path, p.ids, !(await lib.albumExists(p.path)), p.ids.filter(there.contains).count)) }; plan = o }
    /// Ends the review without touching Photos. The app still learns from it.
    func finishOnly() {
        guard let r = review else { return }; filled = false; lastFill = nil; result = nil; deleted = nil; plan = []; var d = finished[r.month] ?? Done(ids: [], added: [], date: Date()); d.ids.formUnion(r.cards.map(\.id)); d.date = Date(); finished[r.month] = d
        saveMore(); dropReview(r.month); screen = .done; learn(r)
    }
    func forget(_ m: String) { finished[m] = nil; saveMore() }          // to go through the month again
    func fill() {
        guard let r = review else { return }; screen = .filling; progress = 0
        Task {
            do {
                let (f, log) = try await lib.fill(plan.map { ($0.path, $0.ids) }) { p in Task { @MainActor in self.progress = p } }
                result = f; filled = true; deleted = nil; lastFill = log; var d = finished[r.month] ?? Done(ids: [], added: [], date: Date()); d.ids.formUnion(r.cards.map(\.id)); d.added += log; d.date = Date(); finished[r.month] = d
                saveMore(); dropReview(r.month); screen = .done; learn(r)
            } catch { trouble = error.localizedDescription; screen = .review }
        }
    }
    func useAgain(_ src: String) { let b = brain; checking = true; Task { brain = await Task.detached { var b = b; b.useAgain(src); return b }.value; checking = false; save() } }
    func addRule(_ k: Rule.Kind) { guard !brain.rules.contains(where: { $0.kind == k }) else { return }; brain.refused.removeAll { $0 == k }; brain.answer(Rule(kind: k, why: "You added this rule.", from: "you"), yes: true); save() }
    private var brainBefore: Brain?                                     // from before the last month was learned, so Undo takes that back too
    private func learn(_ r: Review) { brainBefore = brain; learnWishes(r); checking = true; let b = brain, a = at, s = seen; Task { let n = await Task.detached { var b = b; b.learn(r, a) { s[$0] }; return b }.value; brain = n; checking = false; save() } }
    var toDelete: [String] { review?.cards.filter { $0.spot == .delete && !(at[$0.id]?.favorite ?? true) }.map(\.id) ?? [] }
    func deleteNow() { let l = toDelete; Task { do { if try await lib.delete(l) { await refresh(); deleted = l.count } } catch { trouble = "Photos didn’t delete them: \(error.localizedDescription)" } } }
    func undoFill(_ m: String) { guard let d = finished[m] else { return }; Task { do { try await lib.unfill(d.added); finished[m] = nil; saveMore(); trouble = "The photos were taken out of the albums again. They are all still in your library." } catch { trouble = error.localizedDescription } } }
    /// Takes out only what the last fill added, and opens the month again with every choice as it was.
    func undoLastFill() {
        guard let log = lastFill, var r = review else { return }
        Task { do {
            try await lib.unfill(log); lastFill = nil; let gone = Set(log.map { $0.path.joined(separator: "/") + $0.ids.joined() })
            if var d = finished[r.month] { d.added.removeAll { gone.contains($0.path.joined(separator: "/") + $0.ids.joined()) }; d.ids.subtract(r.cards.map(\.id)); finished[r.month] = d.ids.isEmpty && d.added.isEmpty ? nil : d }
            if let b = brainBefore, b.rules.map(\.id) == brain.rules.map(\.id), b.refused == brain.refused { brain = b; save() }; brainBefore = nil
            r.cards.removeAll { at[$0.id] == nil }; review = r; result = nil; plan = []; selected = []; moved = []; screen = .review; saveReview(); flush(); saveMore()
        } catch { trouble = error.localizedDescription } }
    }
    func useAsCover(_ id: String) { guard let p = at[id] else { return }; best[monthKey(p.date)] = id; covers[monthKey(p.date)] = id; saveMore() }
    /// The next month to check: one that was started, or else the newest that wasn't.
    var next: Month? { let l = months; return l.first { $0.state == .open } ?? l.first { $0.state == .fresh } }
    struct Glance: Equatable { var picked: Int, of: Int, events: Int }
    func glance(_ m: String) async -> Glance? { let u = folder.appendingPathComponent("reviews/\(m).plist"); return await Task.detached { guard let d = try? Data(contentsOf: u), let r = try? PropertyListDecoder().decode(Review.self, from: d) else { return nil }; return Glance(picked: r.cards.filter { $0.spot.inAlbum && !$0.hidden }.count, of: r.cards.count, events: r.events.filter { $0.say != .no }.count) }.value }
    // MARK: looking at albums that are already in Photos
    /// A page of photos to look at: one album, or a whole month by album.
    struct Look_: Equatable { struct Part: Equatable, Identifiable { var id: String { name }; var name: String, ids: [String] }; var title: String, month: String?, parts: [Part], from: Screen }
    @Published var shelves: [Shelf]?; @Published var look: Look_?
    func loadShelves() async { shelves = await lib.albums() }
    func show(_ s: Shelf) { Task { let l = await lib.inside(s.id).filter { at[$0] != nil }; look = Look_(title: s.name, month: nil, parts: [.init(name: s.path.dropLast().joined(separator: ", "), ids: l)], from: .albums); open(.shelf) } }
    /// Every photo of a month, under the albums it's in. Works for months that were never checked here, too.
    func showMonth(_ m: String) { Task {
        await loadShelves(); let here = photos.filter { monthKey($0.date) == m && !$0.screenshot }.map(\.id), mine = Set(here); var used = Set<String>(), parts: [Look_.Part] = []
        let made = Set((finished[m]?.added ?? []).map(\.path)), l = (shelves ?? []).filter { s in made.contains(s.path) || s.path.contains { $0.hasPrefix(m) } }.sorted { ($0.name.hasPrefix("All of") ? 1 : 0, $0.name) < ($1.name.hasPrefix("All of") ? 1 : 0, $1.name) }
        for s in l { let x = await lib.inside(s.id).filter { mine.contains($0) }; if !x.isEmpty { used.formUnion(x); let same = parts.contains { $0.name == s.name }; parts.append(.init(name: same ? s.path.suffix(2).joined(separator: ", ") : s.name, ids: x)) } }
        let rest = here.filter { !used.contains($0) }; if !rest.isEmpty { parts.append(.init(name: parts.isEmpty ? "All photos" : "Not in an album for this month", ids: rest)) }
        look = Look_(title: "\(monthName(m)) \(String(m.prefix(4)))", month: m, parts: parts, from: .months); open(.shelf)
    } }
    /// Goes through a month again. What was added before stays in its albums and can still be taken out.
    func again(_ m: String) { if finished[m] != nil { finished[m]!.ids = []; saveMore() }; start(m) }
    func count(_ w: Wish) async -> Int { await lib.inAlbum([w.name]).count }
    func open(_ s: Screen) { flush(); big = nil; selected = []; cursor = nil; moved = []; screen = s }
    /// Can the person go to another page now? Not while something is being filled or learned first.
    var canGo: Bool { [.shelf, .months, .review, .people, .albums, .rules, .done].contains(screen) }
    func answer(_ q: Rule, _ yes: Bool) { brain.answer(q, yes: yes); save() }
    func remove(_ q: Rule) { brain.remove(q); save() }
    func undoLearning() { let b = brain; checking = true; Task { brain = await Task.detached { var b = b; b.undo(); return b }.value; checking = false; save() } }
    var names: [(String, Int)] { Dictionary(photos.flatMap(\.people).map { ($0, 1) }, uniquingKeysWith: +).sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(40).map { ($0.key, $0.value) } }
    // MARK: birthday albums
    func findPerson(_ n: String) {
        guard let scale = brain.scale, let taste = brain.taste else { return }
        let X = People.candidates(photos, n), all = photos.filter { $0.people.contains(n) }.count, name = albumNames[n] ?? n.replacingOccurrences(of: "/", with: "-"), d = days
        person = nil; screen = .working; progress = 0; step = "Looking for \(n) in every year"
        job = Task {
            let months = Dictionary(grouping: X) { monthKey($0.date) }; seen = [:]; for m in months.keys { seen.merge(looks("seen/\(m).plist") ?? [:]) { a, _ in a } }; let had = Set(seen.keys)
            _ = await measure(X.map(\.id)) { self.progress = $0 }
            for (m, l) in months where l.contains(where: { !had.contains($0.id) && seen[$0.id] != nil }) { write((looks("seen/\(m).plist") ?? [:]).merging(l.compactMap { p in seen[p.id].map { (p.id, $0) } }) { a, _ in a }, "seen/\(m).plist") }
            if Task.isCancelled { return }
            let Y = X.filter { seen[$0.id] != nil }, V = Y.map { seen[$0.id]! }, there = await lib.inAlbum([People.folder, name])
            let (l, marks) = await Task.detached { let s = People.scores(Y, V, scale: scale, taste: taste, days: d); return (People.best(Y, V, n, scale: scale, taste: taste, days: d, there: there).map { p in var p = p; p.score = s[p.id]; return p }, s) }.value
            if Task.isCancelled { return }
            var special: [String: String] = [:]; for x in X { if let v = seen[x.id] { if v.secret { special[x.id] = "Looks like a private paper" } } else { special[x.id] = "Couldn’t be opened" } }
            var q = PersonPage(name: n, album: name, picks: l, looked: Y.count, tagged: all, short: !there.isEmpty); q.rest = People.others(photos, n, picks: l, special: special, scores: marks); person = q; screen = .people
        }
    }
    func flipPerson(_ id: String) { if let i = person?.picks.firstIndex(where: { $0.id == id }) { person!.picks[i].on.toggle() } else if let i = person?.rest.firstIndex(where: { $0.id == id }) { person!.rest[i].on.toggle() } }
    func fillPerson() {
        guard var p = person else { return }; p.album = p.album.trimmingCharacters(in: .whitespaces); screen = .filling; progress = 0
        Task { do { let (_, log) = try await lib.fill(p.plan) { v in Task { @MainActor in self.progress = v } }; p.added = log; albumNames[p.name] = p.album; saveMore(); person = p } catch { trouble = error.localizedDescription }; screen = .people }
    }
    func undoPerson() { guard let a = person?.added else { return }; Task { do { try await lib.unfill(a); person?.added = nil } catch { trouble = error.localizedDescription } } }
    // MARK: albums from a word
    struct WishPage { enum Stage { case ask, picks, done }; var wish: Wish, stage = Stage.ask, ask: [String] = [], on: Set<String> = [], picks: [String] = [], looked = 0, added: [Added]? = nil }
    private func saveWishes() { write(wishes, "wishes.plist") }
    private func loadSeen() async { let u = folder.appendingPathComponent("seen"); seen = await Task.detached { var o: [String: Seen] = [:]; for f in (try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: nil)) ?? [] { if let d = try? Data(contentsOf: f), let s = try? PropertyListDecoder().decode([String: Seen].self, from: d) { o.merge(s.filter { $0.value.sure }) { a, _ in a } } }; return o }.value }
    private func keepSeen(_ ids: [String]) { for (m, l) in Dictionary(grouping: ids.compactMap { at[$0] }, by: { monthKey($0.date) }) { let n = l.compactMap { p in seen[p.id].map { (p.id, $0) } }; if !n.isEmpty { write((looks("seen/\(m).plist") ?? [:]).merging(n) { a, _ in a }, "seen/\(m).plist") } } }
    private var still: [String: Seen] { seen.filter { at[$0.key].map { !$0.screenshot && !$0.video } ?? false } }
    var unseen: Int { photos.filter { !$0.screenshot && !$0.video && seen[$0.id] == nil }.count }
    /// Starts an album: looks through enough photos to have some to ask about.
    func startWish(_ name: String, _ labels: [String]) {
        guard let scale = brain.scale, !labels.isEmpty else { return }; let w = Wish(name: name.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "/", with: "-"), labels: labels, scale: scale); back = .albums; screen = .working; progress = 0; step = "Looking for \(w.name)"
        job = Task {
            await loadSeen(); let todo = Sorter.moments(photos).compactMap { m in m.map { photos[$0] }.first { !$0.screenshot && !$0.video && seen[$0.id] == nil }?.id }.shuffled().prefix(1500); var k = 0; let l = Array(todo)
            while k < l.count, still.values.filter({ w.show($0) >= 0.3 }).count < 30 { let part = Array(l[k..<min(l.count, k + 100)]); _ = await measure(part) { p in self.progress = (Double(k) + 100 * p) / Double(l.count) }; if Task.isCancelled { keepSeen(part); return }; keepSeen(part); k += 100 }
            var w = w; let V = still; w.away = V.values.filter { w.show($0) == 0 && !$0.secret }.shuffled().prefix(200).map(\.print)
            let ask = await Task.detached { [w] in w.first(V) }.value; if Task.isCancelled { return }
            if ask.count < 5 { trouble = "Only \(ask.count) photos here look like \(w.name), which is too few to learn from. Try another word."; screen = .albums; return }
            wish = WishPage(wish: w, ask: ask, on: Set(ask.filter { V[$0].map { w.show($0) >= 0.3 } ?? false }), looked: V.count); screen = .albums
        }
    }
    func openWish(_ w: Wish) { back = .albums; screen = .working; progress = 0; step = "Opening \(w.name)"; job = Task { await loadSeen(); if Task.isCancelled { return }; wish = WishPage(wish: w, stage: .picks); await suggestWish(); screen = .albums } }
    func flipWish(_ id: String) { if wish?.on.remove(id) == nil { wish?.on.insert(id) } }
    /// Learns from the answers on the page, then shows what fits.
    func teachWish() {
        guard var p = wish else { return }; let V = seen; p.wish.add(p.ask.map { ($0, p.on.contains($0)) }) { V[$0] }
        Task { let w = await Task.detached { [w = p.wish] in var w = w; w.learn(); return w }.value; guard w.ready else { trouble = "Fewer than 3 photos fit so far, which is too few to learn from. Try other labels or another word."; return }; p.wish = w; await suggestWish(p) }
    }
    /// Finds what fits, and only then shows the page, so it never shows an older list.
    private func suggestWish(_ q: WishPage? = nil) async {
        guard var p = q ?? wish else { return }; let V = still, w = p.wish, there = await lib.inAlbum([w.name]), no = Set(w.examples.filter { !$0.yes }.map(\.id)), yes = Set(w.examples.filter(\.yes).map(\.id))
        let l = await Task.detached { V.filter { !no.contains($0.key) && !there.contains($0.key) && (yes.contains($0.key) && !$0.value.secret || w.takes($0.value)) }.map { ($0.key, w.score($0.value) + (yes.contains($0.key) ? 100 : 0)) }.sorted { ($0.1, $0.0) > ($1.1, $1.0) }.prefix(600).map(\.0) }.value
        p.picks = l; p.on = Set(l); p.looked = V.count; p.stage = .picks; if wish?.wish.id == p.wish.id { wish = p }
    }
    /// 24 more, the ones closest to the line. What was changed on the page counts as answers too.
    func askMore() { guard var p = wish else { return }; let V = still; p.wish.add(p.picks.filter { !p.on.contains($0) }.map { ($0, false) }) { V[$0] }; let w = p.wish; Task { let a = await Task.detached { w.closest(V) }.value; p.ask = a; p.on = Set(a.filter { V[$0].map(w.takes) ?? false }); p.stage = .ask; wish = p } }
    /// Goes through the photos the app hasn't looked at yet, newest month first. Stop keeps what was done.
    func lookFurther() {
        back = .albums; screen = .working; progress = 0; step = "Looking through the rest of your library"; let todo = photos.filter { !$0.screenshot && !$0.video && seen[$0.id] == nil }.reversed().map(\.id)
        job = Task { var k = 0; let t = Date(); while k < todo.count { let part = Array(todo[k..<min(todo.count, k + 200)]); _ = await measure(part) { p in self.progress = (Double(k) + Double(part.count) * p) / Double(todo.count) }; keepSeen(part); k += part.count; if Task.isCancelled { break }; let left = Date().timeIntervalSince(t) / Double(k) * Double(todo.count - k) / 60; step = left < 1 ? "Less than a minute left" : "About \(Int(left.rounded(.up))) minutes left" }; await suggestWish(); if !Task.isCancelled { screen = .albums; back = .months } }
    }
    func fillWish() {
        guard var p = wish else { return }; let V = seen, l = p.picks.filter(p.on.contains); p.wish.add(p.picks.filter { !p.on.contains($0) }.map { ($0, false) } + l.prefix(60).map { ($0, true) }) { V[$0] }; screen = .filling; progress = 0
        Task { do {
            let w = await Task.detached { [w = p.wish] in var w = w; w.learn(); return w }.value; if w.ready { p.wish = w }; p.wish.cover = l.first { at[$0]?.favorite == true } ?? l.first
            let (_, log) = try await lib.fill([([p.wish.name], l)]) { v in Task { @MainActor in self.progress = v } }; p.added = log; p.stage = .done; wishes.removeAll { $0.id == p.wish.id }; wishes.append(p.wish); saveWishes(); wish = p
        } catch { trouble = error.localizedDescription }; screen = .albums }
    }
    func undoWish() { guard let a = wish?.added else { return }; Task { do { try await lib.unfill(a); wish?.added = nil; await suggestWish() } catch { trouble = error.localizedDescription } } }
    func forgetWish(_ w: Wish) { wishes.removeAll { $0.id == w.id }; if wish?.wish.id == w.id { wish = nil }; saveWishes() }
    private func offer(_ r: Review, _ Y: [Photo]) -> Review {          // the month's photos that fit the person's own albums
        var r = r, o: [String: Review.More] = [:]; for w in wishes { let l = Y.filter { p in !p.screenshot && !p.video && seen[p.id].map(w.takes) ?? false }.sorted { w.score(seen[$0.id]!) > w.score(seen[$1.id]!) }.map(\.id); if !l.isEmpty { o[w.name] = Review.More(offered: l, on: Set(l)) } }; r.more = o.isEmpty ? nil : o; return r
    }
    private func learnWishes(_ r: Review) {
        guard let more = r.more else { return }; let V = seen; var all = wishes
        for i in all.indices { if let m = more[all[i].name] { all[i].add(m.offered.map { ($0, m.on.contains($0)) }) { V[$0] } } }
        Task { let l = await Task.detached { [all] in all.map { w in var w = w; w.learn(); return w } }.value; for w in l where w.ready { if let i = wishes.firstIndex(where: { $0.id == w.id }) { wishes[i] = w } }; saveWishes() }
    }
    func setDays() { saveMore(); let p = photos, b = birthdays; Task { days = await Task.detached { Days(p, birthdays: b) }.value } }
}
