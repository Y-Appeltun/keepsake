// Albums from a word: type what you want, say yes or no to a few photos, and the app finds the rest.
import SwiftUI

struct AlbumsPage: View {
    @EnvironmentObject var e: Engine; @State private var large: String?; @State private var typed = ""; @State private var labels: [String] = []; @State private var off: Set<String> = []; @State private var close = false; @State private var looked = false; @State private var more = ""; @State private var counts: [UUID: Int] = [:]
    private func look() { guard !typed.trimmingCharacters(in: .whitespaces).isEmpty else { return }; let m = Words.match(typed); labels = m.labels; close = m.close; off = []; looked = true }
    private var order: [String] { guard let p = e.wish else { return [] }; return p.stage == .ask ? p.ask : p.stage == .picks ? p.picks : [] }
    var body: some View {
        Page { if let p = e.wish { page(p) } else { start } }.id(e.wish?.stage)
            .modifier(GridKeys(ids: order, active: large == nil, open: { large = $0 }, act: { e.flipWish($0) }))
            .overlay { Large(id: $large, all: order, on: e.wish?.on ?? [], flip: { e.flipWish($0) }) }
    }
    @ViewBuilder private var start: some View {
        Head(title: "My albums")
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) { Text("Make an album from a word").font(face(24, .bold)); Text("Type something you can see in a photo, then say yes or no to a few examples. Keepsake finds the rest in your library, and suggests more each time you check a month.").foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 12) { TextField("Beach", text: $typed).textFieldStyle(.plain).font(face(17, .medium)).padding(.horizontal, 16).frame(height: 48).background(Color.page, in: RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.faint)).onSubmit(look).onChange(of: typed) { looked = false }.accessibilityLabel("What the album is about"); Button("Find photos", action: look).buttonStyle(Fill(big: true)).disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty) }
            if looked {
                if labels.isEmpty { Text("Keepsake doesn’t know that word. Try a simpler one for something you can see, like “bicycle” or “snow”.").foregroundStyle(Color.soft) } else {
                    Text(close ? "Keepsake doesn’t know that exact word, but it knows these similar ones. Switch off any that you don’t mean." : "Keepsake will look for photos that match these words. Switch off any that you don’t mean.").foregroundStyle(Color.soft)
                    Flow(spacing: 8) { ForEach(labels, id: \.self) { l in let on = !off.contains(l); Button { if on { off.insert(l) } else { off.remove(l) } } label: { HStack(spacing: 6) { Image(systemName: on ? "checkmark" : "plus"); Text(Words.plain(l)) } }.buttonStyle(Fill(color: on ? .go : .faint, ink: on ? .goInk : .ink)).accessibilityAddTraits(on ? .isSelected : []) } }
                    HStack(spacing: 10) { TextField("Add another word", text: $more).textFieldStyle(.plain).padding(.horizontal, 12).frame(width: 200, height: 44).background(Color.page, in: RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.faint)).onSubmit(add); Button("Add", action: add).buttonStyle(Quiet()); Spacer(); Button("Show me some photos") { e.startWish(typed, labels.filter { !off.contains($0) }); typed = ""; looked = false }.buttonStyle(Fill()).disabled(labels.allSatisfy(off.contains)) }
                }
            } else { HStack(spacing: 4) { Text("Or try").foregroundStyle(Color.soft); ForEach(["Beach", "Car", "Pool", "Hiking"], id: \.self) { w in Button(w) { typed = w; DispatchQueue.main.async(execute: look) }.buttonStyle(Words_()) } } }
        }.modifier(Panel(pad: 28))
        ShelfList()
        if !e.wishes.isEmpty {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 2) { Text("Albums that keep growing"); Text("You made these albums from a word. Open one to find more photos for it.").font(face(14)).foregroundStyle(Color.soft) }.font(face(20, .bold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 300), spacing: 30)], alignment: .leading, spacing: 30) { ForEach(e.wishes) { w in let n = counts[w.id]
                    Button { e.openWish(w) } label: { VStack(alignment: .leading, spacing: 2) { Prints(id: w.cover, stack: true).padding(.bottom, 10); Text(w.name).font(face(16, .semibold)).lineLimit(1); Text(n.map { "\($0) photo\($0 == 1 ? "" : "s")" } ?? " ").font(face(14)).foregroundStyle(Color.soft) }.contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("\(w.name), \(n ?? 0) photos")
                        .contextMenu { Button("Stop adding to this album") { e.forgetWish(w) } }
                } }
            }.task(id: e.wishes.map(\.id)) { for w in e.wishes { counts[w.id] = await e.count(w) } }
        }
    }
    private func add() { let m = Words.match(more).labels; for l in m where !labels.contains(l) { labels.append(l) }; for l in m { off.remove(l) }; more = "" }
    @ViewBuilder private func page(_ p: Engine.WishPage) -> some View {
        Button { e.wish = nil } label: { Label("My albums", systemImage: "chevron.left") }.buttonStyle(Quiet())
        switch p.stage {
        case .ask:
            Head(title: "Which belong in \(p.wish.name)?", sub: "A check mark means the photo belongs in this album. Click a photo to change your choice, so Keepsake learns what you mean.") { Button("That’s right, find more") { e.teachWish() }.buttonStyle(Fill()) }
            grid(p.ask, p.on)
            Button("That’s right, find more") { e.teachWish() }.buttonStyle(Fill())
        case .picks:
            Head(title: p.wish.name, sub: "\(p.on.count) photo\(p.on.count == 1 ? "" : "s") to add, with the best matches first. Keepsake has looked at \(p.looked) photos" + (e.unseen > 0 ? " and has \(e.unseen) to go." : ", which is all of them.")) { Button("Fill the album") { e.fillWish() }.buttonStyle(Fill()).disabled(p.on.isEmpty) }
            Flow(spacing: 10) { Button("Ask me 24 more") { e.askMore() }.buttonStyle(Quiet()).help("The more choices you make, the better the matches get."); if e.unseen > 0 { Button("Look through the rest of my library") { e.lookFurther() }.buttonStyle(Quiet()).help("You can stop at any time.") }; Button("Stop adding to this album") { e.forgetWish(p.wish) }.buttonStyle(Words_()).frame(height: 44).opacity(e.wishes.contains { $0.id == p.wish.id } ? 1 : 0).disabled(!e.wishes.contains { $0.id == p.wish.id }).help("The album stays in Photos.") }
            if p.picks.isEmpty { Text("Keepsake didn’t find any new photos for this album. It can look through more of your library, or you can say yes or no to a few more photos.").foregroundStyle(Color.soft) }
            grid(p.picks, p.on)
        case .done:
            let n = Set((p.added ?? []).flatMap(\.ids)).count
            HStack(spacing: 20) { VStack(alignment: .leading, spacing: 4) { Text(p.added == nil ? "Taken out again" : n == 0 ? "Nothing new to add" : "\(n) photo\(n == 1 ? "" : "s") added to \(p.wish.name)").font(face(24, .bold)).lineLimit(2); Text("You’ll find the album in the Photos app. Each time you check a month, Keepsake suggests new photos for it.").foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }; Spacer(); if p.added != nil { Button("Undo") { e.undoWish() }.buttonStyle(Quiet()).help("This takes out only the photos that were just added.") } }.modifier(Panel())
        }
    }
    private func grid(_ l: [String], _ on: Set<String>) -> some View { LazyVGrid(columns: wall, alignment: .leading, spacing: 16) { ForEach(l, id: \.self) { id in PickTile(id: id, on: on.contains(id), note: "", large: $large) { e.flipWish(id) } } } }
}
