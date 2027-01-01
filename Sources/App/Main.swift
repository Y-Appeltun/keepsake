import SwiftUI

@main struct KeepsakeApp: App {
    @StateObject private var e = Engine(base: Test.base)
    var body: some Scene {
        Window("Keepsake: Photo Curator", id: "main") { Root().environmentObject(e).frame(minWidth: 940, minHeight: 640).onAppear { Test.run(e) }.onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in e.flush() } }
            .defaultSize(width: 1220, height: 820).windowStyle(.hiddenTitleBar)
            .commands {
                CommandGroup(replacing: .newItem) {}
                CommandGroup(replacing: .appSettings) { Button("Settings…") { e.settings = true }.keyboardShortcut(",").disabled(!e.canGo) }
                CommandGroup(after: .sidebar) { Button("Months") { e.open(.months) }.keyboardShortcut("1").disabled(!e.canGo); Button("People") { e.open(.people) }.keyboardShortcut("2").disabled(!e.canGo || !e.makes(.birthdays)); Button("My Albums") { e.open(.albums) }.keyboardShortcut("3").disabled(!e.canGo); Button("Rules") { e.open(.rules) }.keyboardShortcut("4").disabled(!e.canGo) }
                CommandGroup(replacing: .help) { Link("How to use Keepsake", destination: Bundle.main.url(forResource: "Help", withExtension: "html") ?? URL(fileURLWithPath: "/")) }
            }
    }
}
#if !TESTING
enum Test { static let base: URL? = nil; @MainActor static func run(_ e: Engine) {} }
#endif

struct Root: View {
    @EnvironmentObject var e: Engine
    var body: some View {
        ZStack {
            Color.page.ignoresSafeArea()
            switch e.screen {
            case .welcome: Welcome()
            case .loading(let t): Wait(title: t, sub: e.reading.map { "\(Int($0 * 100))% of your library has been read. This step only reads dates, places and the names of people." } ?? (e.step.isEmpty ? "This takes a moment." : e.step), v: e.reading ?? (e.step.isEmpty ? nil : e.progress))
            case .choose: ChoosePage()
            case .judge: Judge()
            case .working: Wait(title: e.step, sub: "This can take a minute. The next page opens by itself when it’s ready.", v: e.progress, stop: e.stop)
            case .filling: Wait(title: "Filling your albums", sub: "Keepsake is adding your photos to albums. It doesn’t remove or change any photo.", v: e.progress)
            case .months, .review, .done, .people, .albums, .rules, .shelf:
                HStack(spacing: 0) {
                    Side().frame(width: 200); Rectangle().fill(Color.faint).frame(width: 1).ignoresSafeArea()
                    Group { switch e.screen { case .review: ReviewPage(); case .done: DonePage(); case .people: PeoplePage(); case .albums: AlbumsPage(); case .shelf: ShelfPage(); case .rules: RulesPage(); default: Months() } }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            if let b = e.big, e.screen == .review { Big(id: b) }
        }
        .foregroundStyle(Color.ink).font(face(16)).tint(Color.go)
        .sheet(isPresented: $e.settings) { Settings().environmentObject(e) }
        .alert("Keepsake", isPresented: Binding(get: { e.trouble != nil }, set: { if !$0 { e.trouble = nil } })) { if ApplePhotos.refused && !e.pretend { Button("Open System Settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Photos")!) } }; Button("OK") {} } message: { Text(e.trouble ?? "") }
    }
}

struct Wait: View {
    var title: String, sub: String, v: Double?; var stop: (() -> Void)? = nil
    var body: some View { VStack(spacing: 18) { Text(title).font(face(32, .bold)).multilineTextAlignment(.center); Text(sub).foregroundStyle(Color.soft).multilineTextAlignment(.center); if let v { Bar(v: v).frame(width: 380) } else { ProgressView().controlSize(.small) }; if let stop { Button("Stop", action: stop).buttonStyle(Quiet()).keyboardShortcut(.cancelAction) } }.padding(40) }
}

/// Stock photos on the welcome page, tilted like prints on a table. Never the person's own.
struct Table: View {
    private static let prints: [(PretendPhotos.Scene, Int, CGFloat, CGFloat, CGFloat, CGFloat)] = [(.mountain, 0, 0.62, 0.02, 0.44, 5), (.snow, 0, 0.04, 0.08, 0.42, -6), (.party, 0, 0.6, 0.38, 0.42, -3), (.dog, 0, 0.03, 0.62, 0.38, -4), (.flower, 0, 0.55, 0.7, 0.42, 4), (.family, 0, 0.13, 0.3, 0.58, 2)]
    var body: some View {
        GeometryReader { g in let w = min(g.size.width, g.size.height * 0.95); ForEach(Array(Table.prints.enumerated()), id: \.offset) { _, p in
            if let im = PretendPhotos.sample(p.0, p.1) { Image(decorative: im, scale: 1).resizable().aspectRatio(4 / 3, contentMode: .fill).frame(width: w * p.4, height: w * p.4 * 0.75).clipped().padding(w * 0.012).background(.white).shadow(color: .black.opacity(0.3), radius: 10, y: 5).rotationEffect(.degrees(p.5)).offset(x: w * p.2, y: w * p.3) }
        } }.accessibilityHidden(true)
    }
}
struct Welcome: View {
    @EnvironmentObject var e: Engine
    private func fact(_ t: String) -> some View { HStack(alignment: .firstTextBaseline, spacing: 12) { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)); Text(t).fixedSize(horizontal: false, vertical: true) } }
    var body: some View {
        HStack(spacing: 36) {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Keepsake").font(face(84, .bold)).tracking(-2).foregroundStyle(Color(red: 0.957, green: 0.753, blue: 0.306)).lineLimit(1).fixedSize()
                    Text("Keep the ones that matter.").font(face(27, .semibold)).fixedSize(horizontal: false, vertical: true)
                }
                Text("Keepsake sorts your photos into albums. You’ll find the albums in Apple’s Photos app.").font(face(17)).opacity(0.88).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 10) { fact("Your photos never leave your Mac, because Keepsake does all of its work there."); fact("You don’t need an account, and no AI company ever sees your photos."); fact("Nothing changes in the Photos app until you say so.") }.padding(.vertical, 4)
                Button("Use my photos") { e.allowPhotos() }.buttonStyle(Fill(color: .white, ink: Color(red: 0.12, green: 0.35, blue: 0.24), big: true)).keyboardShortcut(.defaultAction)
                Text("Your Mac will ask if Keepsake can use your photos. Please choose full access, so it can make albums.").font(face(14)).opacity(0.8).fixedSize(horizontal: false, vertical: true)
            }.frame(width: 420, alignment: .leading)
            Table().frame(minWidth: 340, maxWidth: 640, minHeight: 460, maxHeight: 640)
        }.padding(.horizontal, 56).foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(red: 0.122, green: 0.353, blue: 0.235).ignoresSafeArea())
    }
}

struct Judge: View {
    @EnvironmentObject var e: Engine; @Environment(\.accessibilityReduceMotion) var still; @State private var x: CGFloat = 0; @State private var going = false
    /// The word that shows on the photo while it's dragged.
    private var stamp: some View {
        let yes = x > 0, back: Color = yes ? Color(red: 0.12, green: 0.35, blue: 0.24) : Color.black.opacity(0.75)
        return Text(yes ? "Yes" : "No").font(face(30, .bold)).foregroundStyle(Color.white).padding(.horizontal, 22).padding(.vertical, 8).background(back, in: RoundedRectangle(cornerRadius: 10)).padding(26).opacity(min(1, abs(Double(x)) / 90))
    }
    /// The photo slides away to the side of the answer, then the next one comes.
    private func say(_ yes: Bool) {
        if going || e.judged.count >= e.queue.count { return }; if still { x = 0; e.judge(yes); return }; going = true
        withAnimation(.easeIn(duration: 0.12)) { x = yes ? 900 : -900 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { e.judge(yes); x = 0; going = false } }
    }
    var body: some View {
        let n = e.judged.count, id = n < e.queue.count ? e.queue[n] : nil
        VStack(spacing: 16) {
            Head(title: "Would you put this in an album?", sub: n < Engine.least ? "\(Engine.least - n) more photos to go before you can start. Go with your first thought." : "You can start now, or keep going up to \(Engine.first) photos to make Keepsake more accurate.") { if e.ready { Button("Start sorting") { e.learnFirst() }.buttonStyle(Fill()) } }
            if let id, let p = e.photo(id) {
                Pic(id: id, side: 1400, fit: true).id(id)
                    .overlay(alignment: x > 0 ? .topLeading : .topTrailing) { stamp }
                    .offset(x: x).rotationEffect(.degrees(still ? 0 : max(-8, min(8, x / 45)))).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 6).onChanged { if !going { x = $0.translation.width } }.onEnded { g in let d = abs(g.predictedEndTranslation.width) > abs(g.translation.width) ? g.predictedEndTranslation.width : g.translation.width; if abs(g.translation.width) > 110 || abs(d) > 260 && d * g.translation.width > 0 { say(g.translation.width > 0) } else { withAnimation(.spring(duration: 0.25)) { x = 0 } } })
                    .accessibilityLabel("Photo from \(p.date.formatted(date: .long, time: .omitted))")
                Text(p.date.formatted(date: .long, time: .omitted)).font(face(14)).foregroundStyle(Color.soft)
            } else { Spacer() }
            HStack(spacing: 14) {
                Button { e.unjudge() } label: { Label("Back", systemImage: "arrow.uturn.backward") }.buttonStyle(Quiet()).disabled(n == 0)
                Spacer()
                Button { say(false) } label: { Label("No, leave it out", systemImage: "arrow.left") }.buttonStyle(Quiet())
                Button { say(true) } label: { HStack { Text("Yes, in an album"); Image(systemName: "arrow.right") } }.buttonStyle(Fill())
                Spacer(); Text("\(n) of \(Engine.first)").font(face(15, .semibold)).monospacedDigit().frame(width: 80, alignment: .trailing)
            }
            Bar(v: Double(n) / Double(Engine.first))
            HStack { Text("Drag the photo right for yes or left for no, or use the arrow keys. Press Delete to go back to the last photo."); Spacer(); if !e.step.isEmpty { Text("Getting to know your library, \(Int(e.progress * 100))%").monospacedDigit() } }.font(face(14)).foregroundStyle(Color.soft)
        }.padding(.horizontal, 40).padding(.top, 44).padding(.bottom, 24).clipped()
            .keys { k in switch k { case 124: say(true); case 123: say(false); case 51, 6: if n > 0 { e.unjudge() }; default: return false }; return true }
            .task(id: n) { await Pictures.all.warm(Array(e.queue.dropFirst(n + 1).prefix(5)), 1400, e) }
    }
}

struct Months: View {
    @EnvironmentObject var e: Engine; @State private var year = ""; @State private var look: Engine.Glance?
    var body: some View {
        let all = e.months, next = e.next, years = Array(Set(all.map { String($0.id.prefix(4)) })).sorted(by: >), y = years.contains(year) ? year : next.map { String($0.id.prefix(4)) } ?? years.first ?? "", l = all.filter { $0.id.hasPrefix(y) && $0.id != next?.id }
        Page {
            Head(title: "Your months", sub: "Click a month to see its photos and albums.")
            if let m = next { hero(m) } else { VStack(alignment: .leading, spacing: 6) { Text("Every month is checked").font(face(24, .bold)); Text("When you take new photos, their month shows up here.").foregroundStyle(Color.soft) }.modifier(Panel()) }
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 4) { Text(next?.id.hasPrefix(y) == true ? "More of \(y)" : y).font(face(20, .bold)); Spacer(); if years.count <= 7 { ForEach(years, id: \.self) { q in Button(q) { year = q }.buttonStyle(.plain).font(face(15, .semibold)).foregroundStyle(q == y ? Color.ink : Color.soft).padding(.horizontal, 12).frame(height: 38).background(q == y ? Color.card : .clear, in: RoundedRectangle(cornerRadius: 10)).contentShape(Rectangle()).accessibilityAddTraits(q == y ? .isSelected : []) } } else { Picker("Year", selection: Binding(get: { y }, set: { year = $0 })) { ForEach(years, id: \.self) { Text($0).tag($0) } }.frame(width: 150) } }
                if l.isEmpty { Text("No other months in \(y).").foregroundStyle(Color.soft) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170, maximum: 300), spacing: 30)], alignment: .leading, spacing: 30) { ForEach(l) { m in tile(m) } }
            }
        }
        .task(id: next?.id) { look = nil; if let m = next, m.state == .open { look = await e.glance(m.id) } }
    }
    private func hero(_ m: Engine.Month) -> some View {
        let n = monthName(m.id), open = m.state == .open
        return HStack(spacing: 0) {
            Color.clear.overlay { Cover(id: e.covers[m.id], side: 1200) }.clipped().frame(maxWidth: .infinity).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text(open ? "\(n) is ready" : "Check \(n) next").font(face(24, .bold))
                Text(open ? (look.map { "\($0.picked) photo\($0.picked == 1 ? "" : "s") picked from \($0.of)" + ($0.events > 0 ? ", and \($0.events) event\($0.events == 1 ? "" : "s") found." : ".") } ?? "You started checking it.") + " You can look them over before anything is added to Photos." : "\(m.count) photo\(m.count == 1 ? "" : "s"). Keepsake suggests the good ones, and you make the final choice.").foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                Button(open ? "Carry on with \(n)" : "Check \(n)") { e.start(m.id) }.buttonStyle(Fill()).disabled(e.checking).padding(.top, 8)
            }.padding(28).frame(width: 330, alignment: .leading)
        }.frame(height: 270).background(Color.card).clipShape(RoundedRectangle(cornerRadius: 16))
    }
    private func tile(_ m: Engine.Month) -> some View {
        let d = e.finished[m.id], albums = Set((d?.added ?? []).map { $0.path.joined(separator: "/") }).count, todo = m.state != .done || m.new > 0
        let t = m.state == .open ? "Carry on checking" : m.state == .fresh ? "\(m.count) photo\(m.count == 1 ? "" : "s") to check" : m.new > 0 ? "\(m.new) new to check" : albums == 0 ? "Checked, not filled" : "In \(albums) album\(albums == 1 ? "" : "s")"
        return Button { if m.state == .open { e.start(m.id) } else { e.showMonth(m.id) } } label: {
            VStack(alignment: .leading, spacing: 2) { Prints(id: e.covers[m.id], stack: albums > 0).padding(.bottom, 10); Text(monthName(m.id)).font(face(16, .semibold)); Text(t).font(face(14, todo ? .semibold : .medium)).foregroundStyle(todo ? Color.go : Color.soft).lineLimit(1) }.contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(e.checking).accessibilityLabel("\(monthName(m.id)) \(String(m.id.prefix(4))), \(t)")
    }
}

/// The two things people want to know before they trust the app. Apple says Vision, its photo recognition, runs entirely on the device.
let privacy = "Only you. Keepsake recognizes what’s in a photo with software from Apple that’s built into your Mac, and it runs on the Mac itself. Your photos aren’t sent to Apple, to an AI company or to anyone else, and they’re never used to train someone’s AI."
let learning = "Each time you pick a photo or leave one out, Keepsake notes what those photos have in common, such as people, smiles or a trip. It uses that to score new photos from 0 to 100. What it learns is saved only on this Mac."
struct Settings: View {
    @EnvironmentObject var e: Engine; @Environment(\.dismiss) var close
    @State private var name = ""; @State private var date = Date(); @State private var sure = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text("Settings").font(face(28, .bold)); Spacer(); Button("Done") { close() }.buttonStyle(Fill()).keyboardShortcut(.defaultAction) }.padding(24)
            Steady { VStack(alignment: .leading, spacing: 26) {
                part("Your privacy") {
                    fact("lock", "Who sees your photos", privacy)
                    fact("slider.horizontal.3", "How it learns what you like", learning)
                    fact("icloud", "Photos in iCloud", "Keepsake has no account and never goes online. If a photo is only in your iCloud, the Photos app downloads it to your Mac first, as it always does.")
                }
                part("Birthday parties") {
                    Text("If you add someone’s birthday, photos taken on that day get their own album in that month.").foregroundStyle(Color.soft)
                    ForEach(e.birthdays) { b in HStack { Text("\(b.name), \(cal.monthSymbols[b.month - 1]) \(b.day)").lineLimit(1); Spacer(); Button("Remove") { e.birthdays.removeAll { $0.id == b.id }; e.setDays() }.buttonStyle(Words_()) } }
                    HStack { TextField("Name", text: $name).textFieldStyle(.plain).padding(.horizontal, 12).frame(width: 180, height: 44).background(Color.page, in: RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.faint)); DatePicker("Birthday", selection: $date, displayedComponents: .date).labelsHidden(); Button("Add") { let c = cal.dateComponents([.month, .day], from: date); e.birthdays.append(Birthday(name: name.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "/", with: "-"), month: c.month!, day: c.day!)); name = ""; e.setDays() }.buttonStyle(Quiet()).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty) }
                }
                part("An album for each person") {
                    if e.names.isEmpty { Text("This uses the names you gave faces in Photos. No names were found, or macOS didn’t let the app read them.").foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) } else { Text("Whenever you check a month, its best photos of these people are also added to their albums. To find photos of someone from every year, open People.").foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }
                    ForEach(e.names, id: \.0) { n, c in Toggle(isOn: Binding(get: { e.albumPeople.contains(n) }, set: { if $0 { e.albumPeople.insert(n) } else { e.albumPeople.remove(n) }; e.saveMore() })) { Text("\(n), \(c) photos").lineLimit(1).frame(maxWidth: .infinity, alignment: .leading) }.toggleStyle(Switch()) }
                }
                part("Start over") { Text("This erases your choices, your rules and the months you haven’t finished. Your photos and albums in the Photos app stay as they are.").foregroundStyle(Color.soft); Button("Start over") { sure = true }.buttonStyle(Quiet()).confirmationDialog("Forget everything the app learned?", isPresented: $sure) { Button("Start over", role: .destructive) { close(); e.startOver() } } }
            }.padding(.horizontal, 24).padding(.bottom, 24) }
        }.frame(width: 680, height: 600).background(Color.page).foregroundStyle(Color.ink).font(face(15))
    }
    private func fact(_ i: String, _ t: String, _ s: String) -> some View { HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: i).foregroundStyle(Color.keep).frame(width: 20); Text("\(Text(t).fontWeight(.semibold)). \(s)").fixedSize(horizontal: false, vertical: true) } }
    private func part<V: View>(_ t: String, @ViewBuilder _ v: () -> V) -> some View { VStack(alignment: .leading, spacing: 12) { Text(t).font(face(20, .bold)); VStack(alignment: .leading, spacing: 14) { v() }.modifier(Panel(pad: 18)) } }
}
