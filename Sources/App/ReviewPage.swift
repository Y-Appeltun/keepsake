// Checking a month: photos in the albums they'd go to. Full color means picked, faded means left out, blue means selected.
import SwiftUI

struct Group_: Identifiable { enum Kind { case calls, event(EventCard), month, named, out, delete }; var id: String, kind: Kind, cards: [Card] }

struct ReviewPage: View {
    @EnvironmentObject var e: Engine; @State private var ask = false; @State private var find = ""
    /// Each photo is in one group. It stays where it was suggested when it's picked or left out, and goes along when it's moved.
    private func groups(_ r: Review) -> [Group_] {
        var by: [String: [Card]] = [:]; let all = e.allName
        for c in r.cards where !c.hidden {
            let moved = e.settled.contains(c.id), s = moved ? c.spot : c.first; var k = "month"
            if !moved && c.unsure { k = "calls" } else { switch s {
                case .delete: k = "delete"; case .out: k = "out"; case .memes, .house, .ai: k = "named-\(s.evergreen!)"
                case .event(let n): k = n == all ? "month" : r.events.first { $0.name == n && $0.say == .yes }.map { "event-\($0.id)" } ?? "named-\(n)"
                case .month: if let p = e.photo(c.id), let v = r.event(dayKey(p.date)), v.say != .no { k = "event-\(v.id)" } } }
            by[k, default: []].append(c)
        }
        func g(_ k: String, _ t: Group_.Kind) -> Group_? { by[k].map { l in Group_(id: k, kind: t, cards: l.sorted { e.showScores ? ($0.score, $0.id) > ($1.score, $1.id) : (e.photo($0.id)?.date ?? .distantPast, $0.id) < (e.photo($1.id)?.date ?? .distantPast, $1.id) }) } }
        return [g("calls", .calls)].compactMap { $0 } + r.events.sorted { $0.days[0] < $1.days[0] }.filter { $0.say != .no }.map { v in g("event-\(v.id)", .event(v)) ?? Group_(id: "event-\(v.id)", kind: .event(v), cards: []) } + by.keys.filter { $0.hasPrefix("named-") }.sorted().compactMap { g($0, .named) } + [g("month", .month), g("out", .out), g("delete", .delete)].compactMap { $0 }
    }
    var body: some View {
        if let r = e.review {
            let G = groups(r), n = r.cards.filter { $0.spot.inAlbum && !$0.hidden }.count, looking = find.trimmingCharacters(in: .whitespaces).count > 1, found = looking ? e.find(find) : [], order = looking ? found.map(\.id) : G.flatMap { $0.cards.map(\.id) }, no = r.events.filter { $0.say == .no }, sizes = Dictionary(grouping: r.cards.filter { !$0.hidden }, by: \.group).mapValues(\.count)
            VStack(spacing: 0) {
                Head(title: "\(monthName(r.month)) \(String(r.month.prefix(4)))", sub: "\(n) going in albums, \(r.cards.count - n) left out") {
                    Button(e.showScores ? "Hide scores" : "Show scores") { e.showScores.toggle(); e.saveMore() }.buttonStyle(Quiet()).help("How much each photo is like the ones you keep, from 0 to 100.")
                    Button("Fill my albums") { Task { await e.makePlan(); ask = true } }.buttonStyle(Fill())
                }.padding(.horizontal, 40).padding(.top, 28).padding(.bottom, 14)
                Steady { LazyVStack(alignment: .leading, spacing: 30) {
                    HStack(alignment: .center, spacing: 18) {
                        HStack(spacing: 10) { Image(systemName: "magnifyingglass").foregroundStyle(Color.soft); TextField("Find a dog, a beach or a name", text: $find).textFieldStyle(.plain); if !find.isEmpty { Button("Clear") { find = "" }.buttonStyle(Words_()) } }.padding(.horizontal, 14).frame(width: 300, height: 44).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.faint))
                        Text("Click photos to select them, or drag a box around several. Double-click a photo to see it large.").font(face(14)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                    }
                    if e.showScores { ScoreKey() }
                    if looking { section("“\(find)” in \(monthName(r.month))", found.isEmpty ? "Keepsake didn’t find any photos for that. Try another word." : "\(found.count) photo\(found.count == 1 ? "" : "s"), with the best matches first", all: found) { EmptyView() } } else {
                        if !e.brain.asked.isEmpty { VStack(alignment: .leading, spacing: 16) { title("Is this right?", "Keepsake noticed this in the last month you checked. It only becomes a rule if you say yes."); ForEach(e.brain.asked) { RuleRow(q: $0) } }.modifier(Panel()) }
                        ForEach(G) { g in group(g, r, sizes) }
                        if !no.isEmpty { HStack(spacing: 4) { Text("Not events:").foregroundStyle(Color.soft); ForEach(no) { v in Button("Put back \(v.name)") { e.event(v.id) { $0.say = .yes } }.buttonStyle(Words_()) } }.font(face(14)) }
                        if !r.best.isEmpty && e.makes(.best) { Picks(name: "Best of \(r.month.prefix(4))", on: \.useBest, set: \.best) }; if !r.print.isEmpty && e.makes(.print) { Picks(name: "Family print picks \(r.month.prefix(4))", on: \.usePrint, set: \.print) }
                        ForEach((r.more ?? [:]).keys.sorted(), id: \.self) { MorePicks(name: $0) }
                        if r.cards.contains(where: \.hidden) { Text("\(r.cards.filter(\.hidden).count) photo\(r.cards.filter(\.hidden).count == 1 ? " looks" : "s look") like a private paper or a password. \(r.cards.filter(\.hidden).count == 1 ? "It stays" : "They stay") out of every album.").foregroundStyle(Color.soft) }
                    }
                }.padding(.horizontal, 40).padding(.top, 6).padding(.bottom, 110).modifier(BoxSelect()) }.modifier(GridKeys(ids: order, active: e.big == nil && !ask, open: { e.big = $0 }, act: { id in if e.selected.remove(id) == nil { e.selected.insert(id) } }))
            }
            .overlay(alignment: .bottom) { SelectBar() }
            .onAppear { e.shown = order }.onChange(of: order) { e.shown = order }
            .sheet(isPresented: $ask) { Confirm().environmentObject(e) }
        }
    }
    private func title(_ t: String, _ s: String) -> some View { VStack(alignment: .leading, spacing: 2) { Text(t).font(face(20, .bold)); Text(s).font(face(14)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) } }
    @ViewBuilder private func group(_ g: Group_, _ r: Review, _ sizes: [Int: Int]) -> some View {
        let on = g.cards.filter(\.spot.inAlbum).count, many = "\(on) photo\(on == 1 ? "" : "s")"
        switch g.kind {
        case .calls: section("Close calls", "\(g.cards.count) photo\(g.cards.count == 1 ? "" : "s") that could go either way. Your choices here teach Keepsake the most.", all: g.cards, sizes, why: true) { EmptyView() }
        case .event(let v): EventGroup(v: v, cards: g.cards, above: r.cards.filter { c in c.unsure && !c.hidden && !e.settled.contains(c.id) && c.spot.good && e.photo(c.id).map { v.days.contains(dayKey($0.date)) } == true }.count) { grid(g.cards, sizes, why: false) }
        case .named: section(String(g.id.dropFirst(6)), many, all: g.cards, sizes) { EmptyView() }
        case .month: section(e.allName, r.events.contains { $0.say == .yes } ? "\(many) that aren’t part of an event. Photos from the events are added to this album too." : many, all: g.cards, sizes) { EmptyView() }
        case .out: section("Left out", "\(g.cards.count - on) photo\(g.cards.count - on == 1 ? "" : "s"). They stay in your library.", all: g.cards, sizes) { EmptyView() }
        case .delete: section("Suggested to delete", "Nothing is deleted on this page. After your albums are filled, you choose whether to delete these photos, and your Mac asks you once more.", all: g.cards, sizes, why: true) { Button("Keep them all") { e.keepAll() }.buttonStyle(Words_()) }
        }
    }
    private func section<V: View>(_ t: String, _ s: String, all: [Card], _ sizes: [Int: Int] = [:], why: Bool = false, @ViewBuilder _ v: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 14) { HStack(alignment: .bottom, spacing: 6) { title(t, s); Spacer(); v(); if !all.isEmpty { SelectAll(ids: all.map(\.id), name: t) } }; grid(all, sizes, why: why) }
    }
    private func grid(_ l: [Card], _ sizes: [Int: Int], why: Bool) -> some View { LazyVGrid(columns: wall, alignment: .leading, spacing: 16) { ForEach(l) { Tile(c: $0, like: sizes[$0.group] ?? 1, why: why || e.showScores) } } }
}

/// Selects a whole group, or lets go of it when it's all selected.
struct SelectAll: View { @EnvironmentObject var e: Engine; let ids: [String], name: String; var body: some View { let on = ids.allSatisfy(e.selected.contains); Button(on ? "Deselect all" : "Select all") { if on { e.selected.subtract(ids) } else { e.selected.formUnion(ids) }; e.moved = [] }.buttonStyle(Words_()).accessibilityLabel("\(on ? "Deselect" : "Select") all in \(name)") } }
/// A trip, a holiday or a busy day. Its name can be changed in place.
struct EventGroup<V: View>: View {
    @EnvironmentObject var e: Engine; let v: EventCard, cards: [Card], above: Int; @ViewBuilder var photos: V
    var body: some View {
        let on = cards.filter(\.spot.inAlbum).count + above, a = dayDate(v.days.min()!), b = dayDate(v.days.max()!), f = Date.FormatStyle.dateTime.month(.wide).day(), when = a == b ? a.formatted(f) : "\(a.formatted(f)) to \(cal.component(.day, from: b))"
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .bottom, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) { TextField("Album name", text: Binding(get: { v.name }, set: { t in e.event(v.id) { $0.name = t } })).textFieldStyle(.plain).font(face(20, .bold)).fixedSize(horizontal: v.name.count < 34, vertical: false).help("Click to change the name"); Image(systemName: "pencil").font(.system(size: 13)).foregroundStyle(Color.soft).accessibilityHidden(true) }
                    Text(v.say == .work ? "This was a work trip, \(when). Only your favorites from it go in albums." : v.say == nil ? "\(when) was a busy day. Should it get its own album?" : "\(on) photo\(on == 1 ? "" : "s"). \(when)" + (above > 0 ? ". \(above) of them \(above == 1 ? "is a close call" : "are close calls"), shown above" : "")).font(face(14)).foregroundStyle(Color.soft)
                }
                Spacer()
                if v.say == nil { Button("Yes, make an album") { e.event(v.id) { $0.say = .yes } }.buttonStyle(Words_()) }
                if v.say == .work { Button("Not a work trip") { e.notWork(v.id) }.buttonStyle(Words_()) } else { if v.name.hasPrefix("Trip") { Button("Work trip") { e.work(v.id) }.buttonStyle(Words_()).help("This leaves the photos from this trip out of your albums, except for your favorites.") }; Button(v.say == nil ? "No" : "Not an event") { e.event(v.id) { $0.say = .no } }.buttonStyle(Words_()).help("This event won’t get its own album. Its photos only go in \(e.allName).") }
                if !cards.isEmpty { SelectAll(ids: cards.map(\.id), name: v.name) }
            }
            photos
        }
    }
}

struct Tile: View {
    @EnvironmentObject var e: Engine; let c: Card, like: Int, why: Bool; @State private var say = false; @State private var over = false
    private func click() {
        let n = NSApp.currentEvent?.clickCount ?? 1; func flip() { if e.selected.remove(c.id) == nil { e.selected.insert(c.id) } }; e.cursor = nil
        if n >= 2 { if n == 2 { flip() }; e.big = c.id; return }
        if NSEvent.modifierFlags.contains(.shift), let a = e.anchor.flatMap(e.shown.firstIndex(of:)), let b = e.shown.firstIndex(of: c.id) { e.selected.formUnion(e.shown[min(a, b)...max(a, b)]) } else { flip() }; e.anchor = c.id; e.moved = []
    }
    var body: some View {
        let on = c.spot.inAlbum, p = e.photo(c.id), picked = e.selected.contains(c.id)
        VStack(alignment: .leading, spacing: 6) {
            Color.clear.aspectRatio(4 / 3, contentMode: .fit).overlay { Pic(id: c.id) }.clipShape(RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.1))).opacity(on ? 1 : 0.45)
                .overlay(alignment: .topLeading) { HStack(spacing: 6) { if p?.video == true { Tag(t: "Video") }; if p?.favorite == true { Tag(t: "♥").accessibilityLabel("Favorite") } }.padding(8) }
                .overlay(alignment: .bottomLeading) { HStack(spacing: 6) { if e.showScores { ScoreTag(v: c.score) } else if like > 1 && on { Tag(t: "Best of \(like)") } }.padding(8) }
                .overlay { if picked { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.pick, lineWidth: 4).padding(-4) } }
                .contentShape(Rectangle()).onTapGesture(perform: click)
                .overlay(alignment: .topTrailing) { Button { e.toggle(c.id) } label: { Mark(on: on) }.buttonStyle(.plain).help(on ? "Picked. Click to leave it out." : "Left out. Click to pick it.").accessibilityLabel(on ? "Picked. Leave it out" : "Left out. Pick it") }
                .overlay(alignment: .bottomTrailing) { if over || c.note != Card.Note() { Menu { Tile.places(c, e); Divider(); Tile.toss(c, e); Button("Comment…") { say = true } } label: { Image(systemName: c.note == Card.Note() ? "ellipsis" : "text.bubble.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(.white) }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(.horizontal, 8).frame(height: 26).background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 7)).padding(8).accessibilityLabel("More choices") } }
                .popover(isPresented: $say) { Comment(c: c).environmentObject(e) }
                .modifier(Here(on: e.cursor == c.id)).onHover { over = $0 }
                .contextMenu { Button("See it large") { e.big = c.id }; Divider(); Tile.places(c, e); Divider(); Tile.toss(c, e); Button("Comment…") { say = true } }
                .help("\(Tile.name(c, e)). \(c.why).")
                .accessibilityElement(children: .contain).accessibilityLabel("Photo from \(p?.date.formatted(date: .long, time: .shortened) ?? ""), \(Tile.name(c, e))").accessibilityAddTraits(picked ? .isSelected : []).accessibilityAction(named: "Select") { click() }.accessibilityAction(named: "See it large") { e.big = c.id }
            if why { Text(c.touched && c.spot != c.first ? "You changed this" : c.why).font(face(13)).foregroundStyle(Color.soft).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
        }.modifier(Framed(id: c.id)).id(c.id)
    }
    @MainActor static func name(_ c: Card, _ e: Engine) -> String {
        switch c.spot { case .month: if let p = e.photo(c.id), let v = e.review?.event(dayKey(p.date)), v.say == .yes { return v.name }; return e.allName; case .event(let n): return n; case .memes: return "Memes"; case .house: return "House projects"; case .ai: return "AI photos"; case .out: return "Left out"; case .delete: return "Suggested to delete" }
    }
    @MainActor @ViewBuilder static func toss(_ c: Card, _ e: Engine) -> some View { if c.spot == .delete { Button("Don’t delete") { e.put(c.id, .out) } } else if e.photo(c.id)?.favorite != true { Button("Suggest to delete") { e.put(c.id, .delete) } } }
    @MainActor @ViewBuilder static func places(_ c: Card, _ e: Engine) -> some View {
        Button(e.allName) { e.put(c.id, .month) }
        ForEach(e.monthAlbums, id: \.self) { n in Button(n) { e.put(c.id, .event(n)) } }
        if e.makes(.memes) { Button("Memes") { e.put(c.id, .memes) } }; if e.makes(.house) { Button("House projects") { e.put(c.id, .house) } }; if e.makes(.ai) { Button("AI photos") { e.put(c.id, .ai) } }
        Divider(); Button("Leave out") { e.put(c.id, .out) }; 
        Divider(); Button("Doesn’t belong with its look-alikes") { e.apart(c.id) }; Button("Looks like the photo before it") { e.together(c.id) }
    }
}

extension Card.Pick { var say: String { switch self { case .never: return "Keep photos like this out of my albums"; case .always: return "Always put photos like this in my albums"; case .place: return "Keep photos from this place out of my albums"; default: return rawValue } } }
/// Simple choices the app can act on.
struct Comment: View {
    @EnvironmentObject var e: Engine; let c: Card; @State private var n = Card.Note(); @Environment(\.dismiss) var close
    var body: some View {
        let l = e.labels(c.id)
        VStack(alignment: .leading, spacing: 10) {
            Text("What should Keepsake learn from this photo?").font(face(17, .bold)).fixedSize(horizontal: false, vertical: true)
            ForEach(Card.Pick.allCases.filter { ($0 != .never && $0 != .always || !l.isEmpty) && ($0 != .place || e.photo(c.id)?.lat != nil) }, id: \.self) { p in Button { n.pick = n.pick == p ? nil : p; n.label = [.never, .always].contains(n.pick) ? n.label ?? l.first : nil } label: { HStack { Image(systemName: n.pick == p ? "largecircle.fill.circle" : "circle").foregroundStyle(Color.keep); Text(p.say) }.contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(n.pick == p ? .isSelected : []) }
            if n.pick == .never || n.pick == .always { Picker("It shows", selection: Binding(get: { n.label ?? l.first ?? "" }, set: { n.label = $0 })) { ForEach(l, id: \.self) { Text(Words.plain($0)).tag($0) } }.frame(width: 260) }
            Text("When you finish the month, Keepsake asks you before it turns this into a rule.").font(face(13)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
            HStack { Spacer(); Button("Save") { e.note(c.id, n); close() }.buttonStyle(Fill()).keyboardShortcut(.defaultAction) }
        }.padding(20).frame(width: 340).font(face(15)).foregroundStyle(Color.ink).onAppear { n = c.note }
    }
}

/// This month's photos for one of the person's own albums.
struct MorePicks: View {
    @EnvironmentObject var e: Engine; let name: String
    var body: some View { if let m = e.review?.more?[name] { VStack(alignment: .leading, spacing: 14) {
        VStack(alignment: .leading, spacing: 2) { Text(name).font(face(20, .bold)).lineLimit(1); Text("\(m.on.count) of \(m.offered.count) will be added to the album you made. Click a photo to pick it or leave it out.").font(face(14)).foregroundStyle(Color.soft) }
        LazyVGrid(columns: wall, alignment: .leading, spacing: 16) { ForEach(m.offered, id: \.self) { id in PickTile(id: id, on: m.on.contains(id), note: "", framed: false, large: $e.big) { e.flipMore(name, id) } } }
    } } }
}

struct Picks: View {
    @EnvironmentObject var e: Engine; let name: String, on: WritableKeyPath<Review, Bool>, set: WritableKeyPath<Review, Set<String>>
    var body: some View {
        if let r = e.review { let l = r.cards.filter { $0.spot.good && !$0.hidden }, yes = r[keyPath: on]
            VStack(alignment: .leading, spacing: 14) {
                Toggle(isOn: Binding(get: { yes }, set: { e.suggestions(on, $0) })) { VStack(alignment: .leading, spacing: 2) { Text(name).font(face(20, .bold)); Text(yes ? "\({ $0 == 1 ? "1 photo is" : "\($0) photos are" }(l.filter { r[keyPath: set].contains($0.id) }.count)) picked. Click a photo to pick it or leave it out." : "Switch this on to add the strongest photos of the month.").font(face(14)).foregroundStyle(Color.soft) }.frame(maxWidth: .infinity, alignment: .leading) }.toggleStyle(Switch())
                if yes { LazyVGrid(columns: [GridItem(.adaptive(minimum: 120, maximum: 180), spacing: 12)], alignment: .leading, spacing: 12) { ForEach(l) { c in PickTile(id: c.id, on: r[keyPath: set].contains(c.id), note: "", framed: false, large: $e.big) { e.flip(set, c.id) }.id("\(name)-\(c.id)") } } }
            } }
    }
}

/// One photo large: why it was picked or left out, and the shots that look like it.
struct Big: View {
    @EnvironmentObject var e: Engine; let id: String; @State private var say = false; @State private var more = false
    private func go(_ d: Int) { if let i = e.shown.firstIndex(of: id), e.shown.indices.contains(i + d) { e.big = e.shown[i + d] } }
    private func reasons(_ c: Card, _ p: Photo) -> [(String, String)] {
        let on = c.spot.inAlbum, icons = ["favorite": "heart", "trip": "suitcase", "holiday": "gift", "one in it": "person", "named": "person", "face": "person", "mile": "face.smiling", "shot": "square.stack", "quality": "camera", "looks": "photo", "pet": "pawprint", "nimal": "pawprint", " food": "fork.knife", "Food": "fork.knife", "moment": "square.stack", "paper": "doc", "ords": "text.alignleft"]
        var o: [String] = []; if p.favorite { o.append("You marked it as a favorite in Photos") }; if c.touched && c.spot != c.first { o.append(on ? "You picked it" : "You left it out") }; if !["Like photos you keep", "Not like photos you keep"].contains(c.why) && !(p.favorite && c.why.lowercased().contains("favorite")) { o.append(c.why) }
        for q in e.reasons(c) where (q.push > 0) == on && abs(q.push) > 0.05 && o.count < 4 { let n = q.name == "How the picture looks" ? (on ? "It looks like photos you keep" : "It doesn’t look like photos you keep") : q.name; if !(p.favorite && q.name == "Your favorites") { o.append(n) } }
        return o.map { t in (icons.first { t.contains($0.key) }?.value ?? (on ? "checkmark" : "minus"), t) }
    }
    var body: some View {
        if let c = e.review?.cards.first(where: { $0.id == id }), let p = e.photo(id) {
            let on = c.spot.inAlbum, l = (e.review?.cards ?? []).filter { $0.group == c.group && !$0.hidden }, m = monthName(e.review!.month), cover = e.covers[monthKey(p.date)] == id
            HStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    Color(red: 0.05, green: 0.09, blue: 0.07).ignoresSafeArea(); Pic(id: id, side: 2000, fit: true).id(id).frame(maxWidth: .infinity, maxHeight: .infinity)
                    Button { e.big = nil } label: { Label(m, systemImage: "chevron.left") }.buttonStyle(Quiet()).keyboardShortcut(.cancelAction).padding(24).padding(.top, 8)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Steady { VStack(alignment: .leading, spacing: 20) {
                        HStack(alignment: .top) { VStack(alignment: .leading, spacing: 2) { Text(Tile.name(c, e)).font(face(24, .bold)).lineLimit(3); Text(p.date.formatted(date: .long, time: .shortened)).font(face(14)).foregroundStyle(Color.soft) }; Spacer(); arrow("chevron.left", "Photo before", -1); arrow("chevron.right", "Next photo", 1) }
                        VStack(alignment: .leading, spacing: 8) { HStack(alignment: .firstTextBaseline, spacing: 8) { Text("\(Int((c.score * 100).rounded()))").font(face(38, .bold)).monospacedDigit(); Text("out of 100. This shows how much it’s like the photos you keep. Photos above 50 are picked.").font(face(14)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }; Bar(v: c.score, color: Color.score(c.score).0) }
                        VStack(alignment: .leading, spacing: 10) { Text(on ? "Why it was picked" : "Why it was left out").font(face(16, .bold)); ForEach(Array(reasons(c, p).enumerated()), id: \.offset) { _, q in HStack(alignment: .firstTextBaseline, spacing: 12) { Image(systemName: q.0).frame(width: 20); Text(q.1).fixedSize(horizontal: false, vertical: true) }.font(face(15)) } }
                        if l.count > 1 { VStack(alignment: .leading, spacing: 10) { Text("\(l.count) shots of that moment").font(face(16, .bold)); LazyVGrid(columns: [GridItem(.adaptive(minimum: 78, maximum: 100), spacing: 10)], alignment: .leading, spacing: 10) { ForEach(l) { q in Button { e.big = q.id } label: { VStack(alignment: .leading, spacing: 5) { Color.clear.aspectRatio(1, contentMode: .fit).overlay { Pic(id: q.id, side: 320) }.clipShape(RoundedRectangle(cornerRadius: 9)).opacity(q.spot.inAlbum ? 1 : 0.5).overlay { if q.id == id { RoundedRectangle(cornerRadius: 11).strokeBorder(Color.ink, lineWidth: 2).padding(-4) } }; Text(q.spot.inAlbum ? "Kept" : "Left out").font(face(13)).foregroundStyle(Color.soft) } }.buttonStyle(.plain) } } } }
                        DisclosureGroup("What the score is made of", isExpanded: $more) { Specs(c: c, p: p).padding(.top, 10) }.font(face(14, .semibold))
                    }.padding(24).padding(.top, 8) }
                    VStack(spacing: 10) {
                        HStack(spacing: 10) { Button { e.toggle(id) } label: { Text(on ? "Leave out" : "Pick this photo").frame(maxWidth: .infinity) }.buttonStyle(Fill()); Button { e.useAsCover(id) } label: { Text(cover ? "\(m)’s cover" : "Use as cover").frame(maxWidth: .infinity) }.buttonStyle(Quiet()).disabled(cover) }
                        HStack(spacing: 10) { Menu("Move to") { Tile.places(c, e) }.menuStyle(.borderlessButton).tint(Color.ink).font(face(15, .semibold)).padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 44).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.faint)); Button { say = true } label: { Text("Comment").frame(maxWidth: .infinity) }.buttonStyle(Quiet()).popover(isPresented: $say) { Comment(c: c).environmentObject(e) } }
                        if c.spot == .delete || p.favorite != true { Button { e.put(id, c.spot == .delete ? .out : .delete) } label: { Text(c.spot == .delete ? "Don’t delete" : "Suggest to delete").frame(maxWidth: .infinity) }.buttonStyle(Quiet()) }
                        Text("Use the arrow keys to see the next photo, Return to pick it or leave it out, and Space to go back.").font(face(13)).foregroundStyle(Color.soft).frame(maxWidth: .infinity)
                    }.padding(20).background(Color.page)
                }.frame(width: 350).background(Color.page.ignoresSafeArea())
            }.keys { k in switch k { case 123: go(-1); case 124: go(1); case 36: e.toggle(id); case 49, 53: e.big = nil; default: return false }; return true }.onChange(of: id) { e.cursor = id }.onAppear { e.cursor = id }
        }
    }
    private func arrow(_ i: String, _ t: String, _ d: Int) -> some View { Button { go(d) } label: { Image(systemName: i).font(.system(size: 14, weight: .bold)).frame(width: 30, height: 32).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(t) }
}
/// The parts of a score, for anyone who wants to know.
struct Specs: View {
    @EnvironmentObject var e: Engine; let c: Card, p: Photo
    var body: some View {
        let why = Array(e.reasons(c).prefix(6)), top = why.map { abs($0.push) }.max() ?? 1, saw = e.saw(c.id)
        VStack(alignment: .leading, spacing: 14) {
            ForEach(why, id: \.name) { q in VStack(alignment: .leading, spacing: 3) { Text(q.name); Push(v: Double(q.push / max(top, 0.001))) } }
            if !saw.isEmpty { VStack(alignment: .leading, spacing: 3) { Text("What Keepsake recognized").font(face(14, .bold)); ForEach(saw, id: \.0) { Text("\($0.0), \(Int($0.1 * 100))% sure").foregroundStyle(Color.soft) } } }
            if !p.people.isEmpty { VStack(alignment: .leading, spacing: 3) { Text("People").font(face(14, .bold)); Text(p.people.joined(separator: ", ")).foregroundStyle(Color.soft) } }
        }.font(face(13)).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Confirm: View {
    @EnvironmentObject var e: Engine; @Environment(\.dismiss) var close
    var body: some View {
        let open = (e.review?.events ?? []).filter { $0.say == nil }
        VStack(alignment: .leading, spacing: 18) {
            Text("Fill these albums?").font(face(28, .bold)); Text("Only photos that aren’t in the album yet are added, so there are no duplicates. Nothing is removed, and you can undo it. If you’re only trying Keepsake, choose Finish without filling. Your albums stay as they are, and Keepsake still learns from your choices.").foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
            Steady { VStack(alignment: .leading, spacing: 12) { ForEach(Array(e.plan.enumerated()), id: \.offset) { _, p in HStack(spacing: 14) { Cover(id: p.ids.first { e.photo($0)?.favorite == true } ?? p.ids.first, side: 200).frame(width: 64, height: 48).clipShape(RoundedRectangle(cornerRadius: 9)); VStack(alignment: .leading) { Text(p.path.last ?? "").font(face(16, .semibold)).lineLimit(1); if p.path.count > 1 { Text("in " + p.path.dropLast().joined(separator: ", ")).font(face(14)).foregroundStyle(Color.soft).lineLimit(1) } }; Spacer(); VStack(alignment: .trailing, spacing: 1) { Text(p.ids.count == p.have ? "Nothing to add" : "\(p.ids.count - p.have) to add").monospacedDigit().fontWeight(.semibold); Text(p.new ? "New album" : p.have > 0 ? "\(p.have) already in it" : "Album you have").font(face(14)).foregroundStyle(Color.soft) }.fixedSize() } }; if e.plan.isEmpty { Text("You haven’t picked any photos, so no album will be made.").foregroundStyle(Color.soft) } }.padding(16) }.background(Color.card, in: RoundedRectangle(cornerRadius: 16))
            if !open.isEmpty { Text("\(open.count) busy day\(open.count == 1 ? " has" : "s have") no answer yet, so \(open.count == 1 ? "it gets" : "they get") no album of \(open.count == 1 ? "its" : "their") own.").font(face(14)).foregroundStyle(Color.warn) }
            HStack { Button("Go back") { close() }.buttonStyle(Quiet()).keyboardShortcut(.cancelAction); Spacer(); Button("Finish without filling") { close(); e.finishOnly() }.buttonStyle(Quiet()).help("Nothing is added to the Photos app, but Keepsake still learns from your answers."); Button("Fill my albums") { close(); e.fill() }.buttonStyle(Fill()).keyboardShortcut(.defaultAction).disabled(e.plan.isEmpty) }
        }.padding(26).frame(width: 620, height: 540).background(Color.page).foregroundStyle(Color.ink).font(face(15))
    }
}

struct DonePage: View {
    @EnvironmentObject var e: Engine; @State private var ask = false
    var body: some View {
        let del = e.toDelete, m = e.review?.month ?? "2026-01", log = e.lastFill ?? [], n = Set(log.flatMap(\.ids)).count, a = log.filter { !$0.ids.isEmpty }.count
        Page {
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 6) { Text(!e.filled ? "\(monthName(m)) is checked" : n == 0 ? "Nothing new to add" : "\(n) photo\(n == 1 ? "" : "s") added to \(a) album\(a == 1 ? "" : "s")").font(face(32, .bold)); Text(!e.filled ? "No albums were filled, and nothing changed in the Photos app." : (n == 0 ? "These photos were already in their albums." : "\(monthName(m)) is ready to look at in the Photos app.") + ((e.result?.missing ?? 0) > 0 ? " \(e.result!.missing) weren’t found in Photos." : "")).opacity(0.9) }
                Spacer(); if e.lastFill != nil && n > 0 { Button("Undo") { e.undoLastFill() }.buttonStyle(Fill(color: .white, ink: Color(red: 0.12, green: 0.35, blue: 0.24))).disabled(e.checking).help("This takes out only the photos that were just added.") }
            }.foregroundStyle(.white).padding(32).frame(maxWidth: .infinity, alignment: .leading).background(Color(red: 0.122, green: 0.353, blue: 0.235), in: RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 10) {
                Text("What Keepsake learned").font(face(20, .bold))
                if e.checking { HStack { ProgressView().controlSize(.small); Text("Learning from your changes") } } else {
                    if let s = e.brain.scores.first(where: { $0.month == m }) { Text("\(s.percent)% of the suggestions were right. You added \(s.added) and took out \(s.removed).") }
                    if let v = e.brain.versions.last(where: { $0.before != nil }), v.what.hasPrefix(monthName(m)) { Text(v.kept ? "Keepsake will use what you changed when it suggests photos for the next month." : "Learning from this month made the suggestions worse, so Keepsake isn’t using it. You can switch it on in Rules.").foregroundStyle(Color.soft) }
                    ForEach(e.brain.asked) { RuleRow(q: $0) }
                }
            }.modifier(Panel())
            if let n = e.deleted { Text("\(n) photos are in Recently Deleted. You can get them back there for 30 days.").font(face(16, .semibold)) } else if !del.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Delete \(del.count) photo\(del.count == 1 ? "" : "s")?").font(face(20, .bold)).foregroundStyle(Color.drop); Text("The photos move to Recently Deleted, where you can get them back for 30 days. Your Mac will ask you once more before it happens.").foregroundStyle(Color.soft)
                    LazyVGrid(columns: wall, alignment: .leading, spacing: 16) { ForEach(del, id: \.self) { id in Color.clear.aspectRatio(4 / 3, contentMode: .fit).overlay { Pic(id: id, side: 320) }.clipShape(RoundedRectangle(cornerRadius: 10)).overlay(alignment: .bottomTrailing) { Button("Keep") { e.put(id, .out) }.buttonStyle(Fill(color: .black.opacity(0.7), ink: .white)).padding(8) } } }
                    Button("Confirm all \(del.count) deletions") { if e.pretend { ask = true } else { e.deleteNow() } }.buttonStyle(Fill(color: .drop, ink: .page)).confirmationDialog("Delete \(del.count) stock photos?", isPresented: $ask) { Button("Delete", role: .destructive) { e.deleteNow() } } message: { Text("With your own photos, macOS asks this question.") }
                }
            }
            Button("Check another month") { e.open(.months) }.buttonStyle(Fill()).disabled(e.checking)
        }
    }
}
