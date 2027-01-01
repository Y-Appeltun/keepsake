// Parts more than one screen uses: the sidebar, covers that look like a stack of prints, photo tiles, and choosing several photos.
import SwiftUI
import Vision

struct Side: View {
    @EnvironmentObject var e: Engine
    private func row(_ t: String, _ i: String, _ s: Engine.Screen, _ n: Int = 0) -> some View {
        let on = e.screen == s || s == .months && ([.review, .done].contains(e.screen) || e.screen == .shelf && e.look?.from == .months) || s == .albums && e.screen == .shelf && e.look?.from == .albums
        return Button { e.open(s) } label: { HStack(spacing: 11) { Image(systemName: i).font(.system(size: 15, weight: .medium)).frame(width: 20); Text(t); Spacer(); if n > 0 { Text("\(n)").font(face(13, .bold)).monospacedDigit() } }.font(face(15, .semibold)).foregroundStyle(on ? Color.goInk : Color.ink).padding(.horizontal, 12).frame(height: 42).background(on ? Color.go : .clear, in: RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityLabel(n > 0 ? "\(t), \(n) to decide" : t)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Keepsake").font(face(20, .bold)).padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 14)
            row("Months", "calendar", .months); if e.makes(.birthdays) { row("People", "person", .people) }; row("My albums", "rectangle.stack", .albums); row("Rules", "slider.horizontal.3", .rules, e.brain.asked.count)
            Spacer()
            Button { e.settings = true } label: { HStack(spacing: 11) { Image(systemName: "gearshape").font(.system(size: 15, weight: .medium)).frame(width: 20); Text("Settings") }.font(face(15, .semibold)).padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 42, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain)
            HStack(alignment: .firstTextBaseline, spacing: 11) { Image(systemName: "lock").frame(width: 20); Text(e.pretend ? "Stock photos. Your photos aren’t used." : "Your photos stay on this Mac").fixedSize(horizontal: false, vertical: true) }.font(face(13)).foregroundStyle(Color.soft).padding(.horizontal, 12).padding(.vertical, 10)
        }.padding(12).foregroundStyle(Color.ink).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).background(Color.side.ignoresSafeArea())
    }
}

/// The title of a page, with its main actions on the right.
struct Head<V: View>: View {
    let title: String, sub: String; @ViewBuilder var right: V
    var body: some View { HStack(alignment: .top, spacing: 12) { VStack(alignment: .leading, spacing: 4) { Text(title).font(face(32, .bold)).tracking(-0.4).lineLimit(2); if !sub.isEmpty { Text(sub).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) } }; Spacer(minLength: 12); right } }
}
extension Head where V == EmptyView { init(title: String, sub: String = "") { self.init(title: title, sub: sub) { EmptyView() } } }
struct Panel: ViewModifier { var pad: CGFloat = 24; func body(content: Content) -> some View { content.padding(pad).frame(maxWidth: .infinity, alignment: .leading).background(Color.card, in: RoundedRectangle(cornerRadius: 16)) } }
struct Page<V: View>: View { @ViewBuilder var inside: V; var body: some View { Steady { VStack(alignment: .leading, spacing: 28) { inside }.padding(40).frame(maxWidth: 1400, alignment: .leading).frame(maxWidth: .infinity).coordinateSpace(name: "page") }.background(Color.page) } }
/// A scrolling page whose width never depends on its scroll bar. Otherwise a page that's almost exactly as tall as the window goes back and forth forever: the bar appears, the photos get smaller, the page fits, the bar goes away. macOS stops an app that does that.
struct Steady<V: View>: View {
    @ViewBuilder var inside: V
    var body: some View { GeometryReader { g in ScrollView { inside.frame(width: max(0, g.size.width - (NSScroller.preferredScrollerStyle == .legacy ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0))).frame(maxWidth: .infinity, alignment: .leading) } } }
}

/// A cover photo, or a quiet placeholder.
struct Cover: View { let id: String?; var side = 640; var body: some View { if let id { Pic(id: id, side: side) } else { ZStack { Color.faint; Image(systemName: "photo").font(.title2).foregroundStyle(Color.soft) } } } }
/// A cover on top of two more sheets, when there is an album behind it.
struct Prints: View {
    let id: String?, stack: Bool
    var body: some View { Color.clear.aspectRatio(4 / 3, contentMode: .fit).overlay { Cover(id: id) }.clipShape(RoundedRectangle(cornerRadius: 10))
        .background { if stack { ZStack { RoundedRectangle(cornerRadius: 10).fill(Color.behind).rotationEffect(.degrees(3)); RoundedRectangle(cornerRadius: 10).fill(Color.front).rotationEffect(.degrees(-2.2)) } } } }
}
/// The largest face in a photo, in a circle. Vision finds it on this Mac; without a face it shows the top of the photo.
struct FacePic: View {
    @EnvironmentObject var e: Engine; let id: String?; @State private var im: NSImage?
    var body: some View {
        ZStack { Color.faint; if let im { Image(nsImage: im).resizable().aspectRatio(contentMode: .fill) } else { Image(systemName: "person").font(.title).foregroundStyle(Color.soft) } }.clipShape(Circle()).allowsHitTesting(false)
            .task(id: id) { im = nil; guard let id else { return }; let k = "face-\(e.pretend)-\(id)" as NSString; if let c = Pictures.all.c.object(forKey: k) { im = c; return }; let l = e.lib
                if let g = await Task.detached(operation: { () -> CGImage? in guard let g = await l.picture(id, 1100) else { return nil }; return await Pic.off { FacePic.crop(g) } }).value { let n = NSImage(cgImage: g, size: .zero); Pictures.all.c.setObject(n, forKey: k); if !Task.isCancelled { im = n } } }
    }
    nonisolated static func crop(_ g: CGImage) -> CGImage? {
        let r = VNDetectFaceRectanglesRequest(); try? VNImageRequestHandler(cgImage: g).perform([r]); let W = Double(g.width), H = Double(g.height)
        guard let f = r.results?.max(by: { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height })?.boundingBox else { let s = min(W, H); return g.cropping(to: CGRect(x: (W - s) / 2, y: 0, width: s, height: s)) }
        let s = min(W, H, max(f.width * W, f.height * H) * 1.9), x = min(max(0, f.midX * W - s / 2), W - s), y = min(max(0, (1 - f.midY) * H - s / 2), H - s); return g.cropping(to: CGRect(x: x, y: y, width: s, height: s))
    }
}

/// The mark for a picked photo. It's always there, so one photo can be picked or left out without selecting it.
struct Mark: View { let on: Bool; var size: CGFloat = 26; var body: some View { ZStack { Circle().fill(on ? Color.go : .black.opacity(0.35)); Circle().strokeBorder(on ? Color.goInk.opacity(0.9) : .white, lineWidth: 2); if on { Image(systemName: "checkmark").font(.system(size: size * 0.44, weight: .heavy)).foregroundStyle(Color.goInk) } }.frame(width: size, height: size).shadow(color: .black.opacity(0.35), radius: 2, y: 1).frame(width: size + 14, height: size + 14).contentShape(Rectangle()) } }
/// What the scores mean, with their colors.
struct ScoreKey: View {
    private func chip(_ v: Double, _ n: String, _ t: String) -> some View { HStack(spacing: 7) { Text(n).font(face(13, .semibold)).foregroundStyle(Color.score(v).1).padding(.horizontal, 8).padding(.vertical, 3).background(Color.score(v).0, in: RoundedRectangle(cornerRadius: 7)); Text(t).foregroundStyle(Color.soft) } }
    var body: some View { VStack(alignment: .leading, spacing: 8) { Text("The score shows how much a photo is like the ones you keep. Photos above 50 are picked. Your favorites and your rules always come before the score.").foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true); Flow(spacing: 16) { chip(0.8, "60 to 100", "Like your keepers"); chip(0.5, "40 to 59", "Could go either way"); chip(0.2, "0 to 39", "Not like your keepers") } }.font(face(14)) }
}
struct ScoreTag: View { let v: Double; var body: some View { Text("\(Int((v * 100).rounded()))").font(face(14, .bold)).monospacedDigit().foregroundStyle(Color.score(v).1).padding(.horizontal, 8).padding(.vertical, 3).background(Color.score(v).0, in: RoundedRectangle(cornerRadius: 7)).accessibilityLabel("Score \(Int((v * 100).rounded()))") } }
struct Tag: View { let t: String; var body: some View { Text(t).font(face(13, .semibold)).monospacedDigit().foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 3).background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 7)) } }
/// Where the arrow keys are.
struct Here: ViewModifier { let on: Bool; func body(content: Content) -> some View { content.overlay { if on { RoundedRectangle(cornerRadius: 13).strokeBorder(Color.ink, lineWidth: 2).padding(-5) } } } }

/// A photo to pick or leave out, on the pages where nothing can be moved. A click changes it, a double click opens it.
struct PickTile: View {
    @EnvironmentObject var e: Engine; let id: String, on: Bool, note: String; var ratio: CGFloat = 4 / 3, framed = true, score: Double? = nil; @Binding var large: String?; var flip: () -> Void
    private func click() { if (NSApp.currentEvent?.clickCount ?? 1) >= 2 { flip(); large = id } else { flip() } }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            picture
                .accessibilityElement().accessibilityLabel("Photo from \(day)").accessibilityValue(spoken).accessibilityAddTraits(.isButton).accessibilityAction { flip() }.accessibilityAction(named: "See it large") { large = id }
            if !note.isEmpty { Text(note).font(face(14)).foregroundStyle(Color.soft).lineLimit(2) }
        }.modifier(Framed(id: framed ? id : "other-\(id)")).id(framed ? id : "other-\(id)").help(day)
    }
    private var picture: some View {
        Color.clear.aspectRatio(ratio, contentMode: .fit).overlay { Pic(id: id) }.clipShape(RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.1))).opacity(on ? 1 : 0.5).overlay(alignment: .topTrailing) { Mark(on: on) }.overlay(alignment: .bottomLeading) { if let score, e.showScores { ScoreTag(v: score).padding(8) } }.contentShape(Rectangle()).onTapGesture(perform: click).modifier(Here(on: framed && e.cursor == id))
    }
    private var spoken: String { let t = on ? "Picked" : "Left out"; if e.showScores, let score { return t + ", score \(Int((score * 100).rounded()))" }; return t }
    private var day: String { e.photo(id)?.date.formatted(date: .long, time: .omitted) ?? "" }
}
/// One photo over the whole window, with the arrow keys for the next one.
struct Large: View {
    @Binding var id: String?; var all: [String] = []; var on: Set<String> = []; var flip: ((String) -> Void)? = nil
    private func go(_ d: Int) { if let i = id.flatMap(all.firstIndex(of:)), all.indices.contains(i + d) { id = all[i + d] } }
    var body: some View { if let id { ZStack(alignment: .topLeading) { Color(red: 0.05, green: 0.09, blue: 0.07); Pic(id: id, side: 2000, fit: true).id(id).frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 20)
        HStack { Button { self.id = nil } label: { Label("Back", systemImage: "chevron.left") }.buttonStyle(Quiet()).keyboardShortcut(.cancelAction); Spacer(); if let flip { Button(on.contains(id) ? "Leave out" : "Pick this photo") { flip(id) }.buttonStyle(Fill()) } }.padding(24)
    }.keys { k in switch k { case 123: go(-1); case 124: go(1); case 49: self.id = nil; case 36: if let flip { flip(id) } else { return false }; default: return false }; return true } } }
}
let wall = [GridItem(.adaptive(minimum: 150, maximum: 240), spacing: 16, alignment: .top)]

// MARK: the arrow keys in a grid of photos

/// Arrows move between photos, space opens one large, Return changes it. Tab goes back to the buttons.
struct GridKeys: ViewModifier {
    @EnvironmentObject var e: Engine; let ids: [String], active: Bool, open: (String) -> Void, act: (String) -> Void
    private func step(_ d: Int) { guard !ids.isEmpty else { return }; if let i = (e.cursor ?? e.anchor).flatMap(ids.firstIndex(of:)) { e.cursor = ids[min(ids.count - 1, max(0, i + d))] } else { e.cursor = ids[0] } }
    private func line(_ down: Bool) {
        guard let c = e.cursor ?? e.anchor, let f = Frames.all.at[c], let i = ids.firstIndex(of: c) else { step(down ? 1 : -1); return }
        let l = ids.enumerated().filter { down ? $0.offset > i : $0.offset < i }.compactMap { q in Frames.all.at[q.element].map { (q.element, $0) } }.filter { down ? $0.1.minY >= f.maxY - 4 : $0.1.maxY <= f.minY + 4 }
        if let n = l.min(by: { abs($0.1.midY - f.midY) * 3 + abs($0.1.midX - f.midX) < abs($1.1.midY - f.midY) * 3 + abs($1.1.midX - f.midX) }) { e.cursor = n.0 } else { step(down ? 1 : -1) }
    }
    func body(content: Content) -> some View {
        ScrollViewReader { s in content.onChange(of: e.cursor) { if let c = e.cursor { s.scrollTo(c) } } }
            .keys { k in guard active else { return false }; switch k { case 123: step(-1); case 124: step(1); case 125: line(true); case 126: line(false); case 48: e.cursor = nil; return false
                case 49: guard let c = e.cursor else { return false }; open(c); case 36: guard let c = e.cursor else { return false }; act(c); default: return false }; return true }
    }
}

// MARK: choosing several photos with a box

/// Where every photo on the page is. Kept outside SwiftUI's own state, so scrolling stays quick.
@MainActor final class Frames { static let all = Frames(); var at: [String: CGRect] = [:] }
@MainActor final class Band: ObservableObject { @Published var box: CGRect?; var had: Set<String> = [] }
struct Framed: ViewModifier { let id: String; func body(content: Content) -> some View { content.background { GeometryReader { g in let f = g.frame(in: .named("page")); Color.clear.onAppear { Frames.all.at[id] = f }.onChange(of: f) { Frames.all.at[id] = f }.onDisappear { Frames.all.at[id] = nil } } } } }
struct BandView: View { @ObservedObject var band: Band; var body: some View { if let b = band.box { RoundedRectangle(cornerRadius: 4).fill(Color.pick.opacity(0.16)).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.pick, lineWidth: 2)).frame(width: b.width, height: b.height).offset(x: b.minX, y: b.minY).allowsHitTesting(false) } } }
struct BoxSelect: ViewModifier {
    @EnvironmentObject var e: Engine; @StateObject private var band = Band()
    func body(content: Content) -> some View {
        content.contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 8, coordinateSpace: .named("page")).onChanged { g in
                if band.box == nil { let keep = NSEvent.modifierFlags.contains(.shift) || NSEvent.modifierFlags.contains(.command); band.had = keep ? e.selected : []; e.cursor = nil }
                let b = CGRect(x: min(g.startLocation.x, g.location.x), y: min(g.startLocation.y, g.location.y), width: abs(g.translation.width), height: abs(g.translation.height)); band.box = b
                let hit = band.had.union(Frames.all.at.filter { !$0.key.hasPrefix("other-") && $0.value.intersects(b) }.keys); if hit != e.selected { e.selected = hit }
            }.onEnded { _ in band.box = nil })
            .overlay(alignment: .topLeading) { BandView(band: band) }.coordinateSpace(name: "page")
    }
}

/// What to do with the selected photos.
struct SelectBar: View {
    @EnvironmentObject var e: Engine; @State private var naming = false; @State private var name = ""
    @ViewBuilder private func first(_ n: Int, _ m: String) -> some View {
                    Text("\(n) selected").font(face(16, .bold)).foregroundStyle(Color.pick).monospacedDigit().fixedSize().padding(.trailing, 4)
                    Menu("Move to") {
                        Button("All of \(m)") { e.move(.month) }; ForEach(e.monthAlbums, id: \.self) { a in Button(a) { e.move(.event(a)) } }
                        if e.makes(.memes) || e.makes(.house) || e.makes(.ai) { Divider() }; if e.makes(.memes) { Button("Memes") { e.move(.memes) } }; if e.makes(.house) { Button("House projects") { e.move(.house) } }; if e.makes(.ai) { Button("AI photos") { e.move(.ai) } }
                    }.menuStyle(.borderlessButton).tint(Color.ink).fixedSize().font(face(15, .semibold)).padding(.horizontal, 14).frame(height: 44).background(Color.page, in: RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.faint))
                    Button("New album") { naming = true }.buttonStyle(Fill()).fixedSize().popover(isPresented: $naming, arrowEdge: .top) {
                        VStack(alignment: .leading, spacing: 12) { Text("New album in \(m)").font(face(17, .bold)); TextField("Album name", text: $name).textFieldStyle(.roundedBorder).frame(width: 260).onSubmit(make); Text("The album is made in the Photos app when you fill your albums.").font(face(14)).foregroundStyle(Color.soft); HStack { Spacer(); Button("Move \(n) photo\(n == 1 ? "" : "s") here", action: make).buttonStyle(Fill()).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) } }.padding(20).foregroundStyle(Color.ink).font(face(15))
                    }
    }
    @ViewBuilder private var rest: some View {
                    Button("Leave out") { e.move(.out) }.buttonStyle(Quiet()).fixedSize()
                    Button("Suggest to delete") { e.move(.delete) }.buttonStyle(Quiet()).fixedSize().help("Nothing is deleted yet. You’ll be asked to confirm after you finish the month. Your favorites are never suggested for deletion.")
                    Button("Select similar") { e.selectSimilar() }.buttonStyle(Quiet()).fixedSize().help("This also selects other photos from this month that look like the ones you selected.")
                    Button("Deselect all") { e.selected = [] }.buttonStyle(Words_(color: .ink)).fixedSize().keyboardShortcut(.cancelAction)
    }
    private func make() { let n = name.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "/", with: "-"); if !n.isEmpty { e.move(.event(n)); naming = false; name = "" } }
    var body: some View {
        let n = e.selected.count, m = monthName(e.review?.month ?? "2026-01")
        if n > 0 || !e.moved.isEmpty {
            Group {
                if n > 0 { ViewThatFits(in: .horizontal) { HStack(spacing: 10) { first(n, m); rest }; VStack(alignment: .leading, spacing: 10) { HStack(spacing: 10) { first(n, m) }; HStack(spacing: 10) { rest } } } } else { HStack(spacing: 10) { Text("\(e.moved.count) photo\(e.moved.count == 1 ? "" : "s") moved").font(face(16, .semibold)); Button("Undo") { e.undoMove() }.buttonStyle(Fill()).keyboardShortcut("z"); Button("OK") { e.moved = [] }.buttonStyle(Quiet()) } }
            }.padding(12).background(Color.card, in: RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(n > 0 ? Color.pick : Color.faint, lineWidth: n > 0 ? 2 : 1)).shadow(color: .black.opacity(0.22), radius: 16, y: 6).padding(.bottom, 20).padding(.horizontal, 12)
        }
    }
}

/// Puts small things next to each other and starts a new line when one is full.
struct Flow: Layout {
    var spacing: CGFloat = 8
    private func place(_ w: CGFloat, _ s: Subviews) -> ([CGPoint], CGSize) { var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, o: [CGPoint] = [], most: CGFloat = 0; for v in s { let z = v.sizeThatFits(.unspecified); if x > 0 && x + z.width > w { x = 0; y += row + spacing; row = 0 }; o.append(CGPoint(x: x, y: y)); x += z.width + spacing; row = max(row, z.height); most = max(most, x - spacing) }; return (o, CGSize(width: most, height: y + row)) }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(proposal.width ?? 800, subviews).1 }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { for (p, v) in zip(place(b.width, subviews).0, subviews) { v.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .unspecified) } }
}
