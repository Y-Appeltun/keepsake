// Looking at photos that are already sorted: one album, or a whole month under the albums it's in. Nothing is changed here.
import SwiftUI

struct ViewTile: View {
    @EnvironmentObject var e: Engine; let id: String, framed: Bool; @Binding var large: String?
    var body: some View {
        let day = e.photo(id)?.date.formatted(date: .long, time: .omitted) ?? ""
        Color.clear.aspectRatio(4 / 3, contentMode: .fit).overlay { Pic(id: id, side: 480) }.clipShape(RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.1))).overlay(alignment: .topLeading) { if e.photo(id)?.video == true { Tag(t: "Video").padding(8) } }.contentShape(Rectangle()).onTapGesture { large = id }
            .modifier(Here(on: framed && e.cursor == id)).modifier(Framed(id: framed ? id : "other-\(id)")).id(framed ? id : "other-\(id)").help(day).accessibilityElement().accessibilityLabel("Photo from \(day)").accessibilityAddTraits(.isButton).accessibilityAction { large = id }
    }
}
struct ShelfPage: View {
    @EnvironmentObject var e: Engine; @State private var large: String?; @State private var sure = false
    var body: some View {
        if let l = e.look {
            let first = l.parts.enumerated().reduce(into: [String: Int]()) { o, p in for id in p.element.ids where o[id] == nil { o[id] = p.offset } }, order = l.parts.enumerated().flatMap { n, p in p.ids.filter { first[$0] == n } }
            Page {
                Button { e.open(l.from) } label: { Label(l.from == .months ? "Months" : "My albums", systemImage: "chevron.left") }.buttonStyle(Quiet())
                Head(title: l.title, sub: "\(order.count) photo\(order.count == 1 ? "" : "s"). Click one to see it large.") { if let m = l.month { actions(m) } }
                if order.isEmpty { Text("There are no photos here.").foregroundStyle(Color.soft) }
                ForEach(Array(l.parts.enumerated()), id: \.offset) { n, p in VStack(alignment: .leading, spacing: 14) {
                    if l.month != nil || !p.name.isEmpty { VStack(alignment: .leading, spacing: 2) { Text(l.month == nil ? "In \(p.name)" : p.name).font(face(l.month == nil ? 15 : 20, .bold)); if l.month != nil { Text("\(p.ids.count) photo\(p.ids.count == 1 ? "" : "s")").font(face(14)).foregroundStyle(Color.soft) } } }
                    LazyVGrid(columns: wall, alignment: .leading, spacing: 16) { ForEach(p.ids, id: \.self) { ViewTile(id: $0, framed: first[$0] == n, large: $large) } }
                } }
            }
            .modifier(GridKeys(ids: order, active: large == nil, open: { large = $0 }, act: { large = $0 }))
            .overlay { Large(id: $large, all: order) }
        }
    }
    @ViewBuilder private func actions(_ m: String) -> some View {
        let n = monthName(m), q = e.months.first { $0.id == m }, d = e.finished[m]
        if d?.added.contains(where: { !$0.ids.isEmpty }) == true {
            Button("Undo what was added") { sure = true }.buttonStyle(Quiet()).help("This takes out the photos that Keepsake added for \(n).").confirmationDialog("Take \(n)’s photos out of the albums again?", isPresented: $sure) { Button("Take them out") { e.undoFill(m); e.open(.months) } } message: { Text("Only what Keepsake added for \(n) is taken out. The photos stay in your library.") }
        }
        if let q { if d == nil { Button("Check \(n)") { e.start(m) }.buttonStyle(Fill()).disabled(e.checking) } else {
            if q.new > 0 && q.new < q.count { Button("Check \(q.new) new") { e.start(m) }.buttonStyle(Fill()).disabled(e.checking) }
            Button("Check \(n) again") { e.again(m) }.buttonStyle(Quiet()).disabled(e.checking).help("Keepsake sorts the whole month again. Photos that are already in an album aren’t added twice.")
        } }
    }
}

/// Every album that's in Photos, one folder at a time.
struct ShelfList: View {
    @EnvironmentObject var e: Engine; @State private var folder = ""; @State private var find = ""
    private static let loose = "Not in a folder"
    private func top(_ s: Shelf) -> String { s.path.count > 1 ? s.path[0] : ShelfList.loose }
    var body: some View {
        let all = e.shelves ?? [], year = { (t: String) in t.count == 4 && Int(t) != nil }
        let tops = Set(all.map(top)).sorted { a, b in let r = { (t: String) in year(t) ? 0 : t == ShelfList.loose ? 2 : 1 }; return r(a) != r(b) ? r(a) < r(b) : year(a) ? a > b : a < b }
        let f = tops.contains(folder) ? folder : tops.first ?? "", q = find.trimmingCharacters(in: .whitespaces)
        let l = all.filter { q.isEmpty ? top($0) == f : $0.path.joined(separator: " ").localizedCaseInsensitiveContains(q) }.sorted { a, b in let x = a.path.dropLast().joined(separator: "/"), y = b.path.dropLast().joined(separator: "/"); return x == y ? a.name.localizedStandardCompare(b.name) == .orderedAscending : x > y }
        VStack(alignment: .leading, spacing: 24) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) { Text("Your albums in Photos").font(face(20, .bold)); Text(e.shelves == nil ? "Reading your albums" : "\(all.count) album\(all.count == 1 ? "" : "s"). Click one to see its photos.").font(face(14)).foregroundStyle(Color.soft) }
                Spacer()
                if tops.count > 1 { Picker("Folder", selection: Binding(get: { f }, set: { folder = $0; find = "" })) { ForEach(tops, id: \.self) { Text($0).tag($0) } }.labelsHidden().frame(width: 170).accessibilityLabel("Folder") }
                HStack(spacing: 8) { Image(systemName: "magnifyingglass").foregroundStyle(Color.soft); TextField("Find an album", text: $find).textFieldStyle(.plain).accessibilityLabel("Find an album") }.padding(.horizontal, 12).frame(width: 190, height: 40).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.faint))
            }
            if e.shelves == nil { ProgressView().controlSize(.small) } else if l.isEmpty { Text(all.isEmpty ? "You don’t have any albums yet. Check a month to make your first ones, or make one from a word above." : "No album has that name.").foregroundStyle(Color.soft) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 280), spacing: 30, alignment: .top)], alignment: .leading, spacing: 30) { ForEach(l) { s in
                let place = s.path.dropLast().dropFirst(q.isEmpty ? 1 : 0).joined(separator: ", "), n = "\(s.count) photo\(s.count == 1 ? "" : "s")"
                Button { e.show(s) } label: { VStack(alignment: .leading, spacing: 2) { Prints(id: s.cover, stack: true).padding(.bottom, 10); Text(s.name).font(face(16, .semibold)).lineLimit(2).multilineTextAlignment(.leading); Text(place.isEmpty ? n : "\(n), \(place)").font(face(14)).foregroundStyle(Color.soft).lineLimit(2).multilineTextAlignment(.leading) }.contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("\(s.name), \(n)")
            } }
        }.task { await e.loadShelves() }
    }
}
