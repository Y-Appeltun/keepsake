// People: choose a person, check the suggestions from every year, then fill the album.
import SwiftUI

struct PeoplePage: View {
    @EnvironmentObject var e: Engine; @State private var large: String?
    private func picked(_ p: PersonPage) -> Set<String> { Set((p.picks.filter(\.on).map(\.id)) + p.rest.filter(\.on).map(\.id)) }
    private func tops(_ p: PersonPage) -> [PersonPick] { Dictionary(grouping: p.picks, by: \.year).sorted { $0.key > $1.key }.compactMap { $0.value.first { $0.on } ?? $0.value.first } }          // best first in each year
    var body: some View {
        let p = e.person, t = p.map(tops) ?? [], others = p.map { q in q.picks.filter { c in !t.contains { $0.id == c.id } } } ?? [], why = Dictionary(grouping: p?.rest ?? [], by: \.why).sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }, order = p?.added != nil ? [] : (t + others).map(\.id) + (e.showRest ? why.flatMap { $0.value.map(\.id) } : [])
        Page {
            Head(title: "People", sub: "Choose a person, and Keepsake looks through every year for the best photos of them.") { if p != nil && p?.added == nil { Button(e.showScores ? "Hide scores" : "Show scores") { e.showScores.toggle(); e.saveMore() }.buttonStyle(Quiet()) } }
            if p != nil && p?.added == nil && e.showScores { ScoreKey() }
            if e.names.isEmpty { Text("No names were found. In Photos, open People and name the faces, then open Keepsake again. If they already have names, macOS didn’t let the app read them.").foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true).modifier(Panel()) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104, maximum: 130), spacing: 20, alignment: .top)], alignment: .leading, spacing: 20) { ForEach(e.names, id: \.0) { n, c in let on = p?.name == n
                Button { e.showRest = false; e.findPerson(n) } label: { VStack(spacing: 6) { FacePic(id: e.faces[n]).frame(width: 92, height: 92).padding(5).overlay { if on { Circle().strokeBorder(Color.go, lineWidth: 4) } }; Text(n).font(face(16, .semibold)).lineLimit(1); Text("\(c) photo\(c == 1 ? "" : "s")").font(face(14)).foregroundStyle(Color.soft) }.frame(maxWidth: .infinity).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("\(n), \(c) photos").accessibilityAddTraits(on ? .isSelected : []) } }
            if let p { if let a = p.added { done(p, a) } else { picks(p, t, others, why) } }
        }
        .modifier(GridKeys(ids: order, active: large == nil, open: { large = $0 }, act: { e.flipPerson($0) }))
        .overlay { Large(id: $large, all: order, on: p.map(picked) ?? [], flip: { e.flipPerson($0) }) }
    }
    private func done(_ p: PersonPage, _ a: [Added]) -> some View {
        let n = Set(a.flatMap(\.ids)).count
        return HStack(spacing: 20) { VStack(alignment: .leading, spacing: 4) { Text(n == 0 ? "Nothing new to add" : "\(n) photo\(n == 1 ? "" : "s") added to \(p.album)’s album").font(face(24, .bold)).lineLimit(2); Text("You’ll find the album in the Photos app, in the \(People.folder) folder. Photos that were already in it are still there.").foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }; Spacer(); Button("Undo") { e.undoPerson() }.buttonStyle(Quiet()).help("This takes out only the photos that were just added.") }.modifier(Panel())
    }
    @ViewBuilder private func picks(_ p: PersonPage, _ t: [PersonPick], _ others: [PersonPick], _ why: [(key: String, value: [PersonRest])]) -> some View {
        let n = picked(p).count, m = p.tagged - n
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(p.name) through the years").font(face(24, .bold)).lineLimit(3)
                    HStack(spacing: 4) { Text(m == 0 ? "All \(n) photos of \(p.name) are picked." : "\(n) picked. \(m) more photo\(m == 1 ? "" : "s") of \(p.name) \(m == 1 ? "was" : "were") not picked.").foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true); if !p.rest.isEmpty { Button(e.showRest ? "Hide them" : "See them") { e.showRest.toggle() }.buttonStyle(Words_()) } }
                }
                Spacer(); Button("Fill \(p.name.count < 16 ? "\(p.name)’s" : "the") album") { e.fillPerson() }.buttonStyle(Fill()).disabled(p.plan.isEmpty || p.album.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Flow(spacing: 20) {
                HStack(spacing: 4) { Text("Pick the best").foregroundStyle(Color.soft).padding(.trailing, 4); ForEach([5, 10, 20, 40], id: \.self) { k in let on = p.count == k; Button("\(k)") { e.person?.choose(k) }.buttonStyle(.plain).font(face(15, .semibold)).foregroundStyle(on ? Color.goInk : Color.ink).frame(width: 46, height: 36).background(on ? Color.go : Color.card, in: RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle()).accessibilityLabel("Pick the best \(k)").accessibilityAddTraits(on ? .isSelected : []) } }
                HStack(spacing: 8) { Text("Album name").foregroundStyle(Color.soft); TextField("Album name", text: Binding(get: { p.album }, set: { e.person?.album = $0.replacingOccurrences(of: "/", with: "-") })).textFieldStyle(.plain).padding(.horizontal, 12).frame(width: 190, height: 36).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.faint)) }
                Toggle(isOn: Binding(get: { p.short }, set: { e.person?.short = $0 })) { Text("Also make a short album with only these \(n)") }.toggleStyle(Switch()).frame(height: 36)
            }.font(face(15))
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 220), spacing: 16)], alignment: .leading, spacing: 20) { ForEach(t) { c in VStack(alignment: .leading, spacing: 8) { Text(String(c.year)).font(face(16, .bold)); PickTile(id: c.id, on: c.on, note: c.there ? "Already in the album" : "", ratio: 3 / 4, score: c.score, large: $large) { e.flipPerson(c.id) } } } }
        if !others.isEmpty { let on = others.filter(\.on).count; VStack(alignment: .leading, spacing: 14) { VStack(alignment: .leading, spacing: 2) { Text("More of the \(n)").font(face(20, .bold)); Text("\(on) of these \(others.count) are picked. Click a photo to pick it or leave it out, or double-click to see it large.").font(face(14)).foregroundStyle(Color.soft) }
            LazyVGrid(columns: wall, alignment: .leading, spacing: 16) { ForEach(others) { c in PickTile(id: c.id, on: c.on, note: String(c.year) + (c.there ? ", already in the album" : ""), score: c.score, large: $large) { e.flipPerson(c.id) } } } } }
        if e.showRest { VStack(alignment: .leading, spacing: 24) {
            Text("Not picked, and why").font(face(24, .bold))
            ForEach(why, id: \.key) { t, l in VStack(alignment: .leading, spacing: 14) { Text("\(t), \(l.count)").font(face(20, .bold)); LazyVGrid(columns: wall, alignment: .leading, spacing: 16) { ForEach(l) { c in PickTile(id: c.id, on: c.on, note: t, score: c.score, large: $large) { e.flipPerson(c.id) } } } } }
        } }
    }
}
