// Everything that decides where a photo goes: the albums to make, rules that are always on, the person's own rules, and what the app learned.
import SwiftUI

struct RuleRow: View {
    @EnvironmentObject var e: Engine; let q: Rule
    var body: some View { HStack(alignment: .center, spacing: 12) { VStack(alignment: .leading, spacing: 2) { Text(q.text).font(face(16, .semibold)).fixedSize(horizontal: false, vertical: true); Text(q.why).font(face(14)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }; Spacer(minLength: 8); Button("No") { e.answer(q, false) }.buttonStyle(Quiet()).fixedSize(); Button("Yes, use it") { e.answer(q, true) }.buttonStyle(Fill()).fixedSize() } }
}
struct RulesPage: View {
    @EnvironmentObject var e: Engine; @State private var word = ""; @State private var out = true; @State private var label = ""; @State private var sure = false; @State private var deep = false
    private static let fixed = ["Your favorites always go in an album, and Keepsake never suggests deleting them.", "When several photos look alike, Keepsake picks the best one. On trips and holidays it picks the best two.", "The albums for the best of each year and for print picks never include look-alikes, and they use at most three photos from any one day.", "Screenshots, papers and receipts stay out of your albums. When they’re more than 30 days old, Keepsake suggests deleting them.", "Photos that look like an ID, a medical or bank paper, or a password are hidden and stay out of every album."]
    var body: some View {
        Page {
            Head(title: "Rules", sub: "Choose which albums Keepsake makes, and see what it has learned from you.")
            if !e.brain.asked.isEmpty { part("Is this right?", "Keepsake noticed these patterns in your changes. It only uses the ones you say yes to.") { ForEach(e.brain.asked) { RuleRow(q: $0) } } }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 30) { left.frame(minWidth: 380, idealWidth: 400, maxWidth: .infinity); right.frame(minWidth: 380, idealWidth: 400, maxWidth: .infinity) }
                VStack(alignment: .leading, spacing: 28) { left; right }
            }
            if !e.brain.unused.isEmpty { part("Not in use", "You went back a step, or these made the results worse, so Keepsake isn’t learning from them now.") { ForEach(e.brain.unused, id: \.self) { s in let m = String(s.dropFirst(7)); HStack { Text("Your \(monthName(m)) \(String(m.prefix(4))) review"); Spacer(); Button("Use it") { e.useAgain(s) }.buttonStyle(Fill()).disabled(e.checking) } } } }
            if !e.brain.scores.isEmpty { part("How each month went", nil) { ForEach(e.brain.scores, id: \.month) { s in HStack(spacing: 14) { Text("\(monthName(s.month)) \(String(s.month.prefix(4)))").frame(width: 130, alignment: .leading); Bar(v: Double(s.right) / Double(max(1, s.of))); Text("\(s.percent)% correct, \(s.added) added, \(s.removed) taken out").font(face(14)).frame(width: 260, alignment: .leading) } } } }
            part("How it works", nil) {
                HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: "lock").frame(width: 20); Text("\(Text("Who sees your photos").fontWeight(.semibold)). \(privacy)").fixedSize(horizontal: false, vertical: true) }
                HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: "slider.horizontal.3").frame(width: 20); Text("\(Text("How it learns what you like").fontWeight(.semibold)). \(learning) Your rules always come before the score, and you have the last word.").fixedSize(horizontal: false, vertical: true) }
                Button(deep ? "Hide the details" : "Show what it has learned") { deep.toggle() }.buttonStyle(Quiet())
                if deep { let l = e.brain.leanings.prefix(10), top = l.map { abs($0.push) }.max() ?? 1
                    Text("This comes from \(e.brain.active.count) of your choices. A bar to the right means a photo is more likely to go in an album, and a bar to the left means it’s less likely.").font(face(14)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(l), id: \.name) { q in HStack(spacing: 14) { Text(q.name).frame(width: 230, alignment: .leading); Push(v: Double(q.push / max(top, 0.001))) } }
                    Text("It also uses 768 numbers that describe how each picture looks. They have no names, but together they let it find photos like the ones you keep.").font(face(14)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
            if !e.brain.versions.isEmpty { part("Steps it learned in", nil) {
                ForEach(e.brain.versions.reversed()) { v in HStack(alignment: .firstTextBaseline) { Image(systemName: v.kept ? "checkmark" : "xmark").foregroundStyle(v.kept ? Color.keep : Color.soft); VStack(alignment: .leading) { Text(v.what); Text(note(v)).font(face(14)).foregroundStyle(Color.soft) }; Spacer(); Text(v.date.formatted(date: .abbreviated, time: .omitted)).font(face(14)).foregroundStyle(Color.soft) } }
                if e.brain.canUndo { Button("Undo the last step") { sure = true }.buttonStyle(Quiet()).disabled(e.checking).confirmationDialog("Undo “\(e.brain.versions.last?.what ?? "")”?", isPresented: $sure) { Button("Undo it") { e.undoLearning() } } message: { Text("Keepsake stops using it. Your choices are kept, and you can switch a month back on here.") } }
            } }
        }
    }
    private var left: some View { part("Albums to make", "Every month always gets its own album. These are the other albums Keepsake can make.") { KindList(on: Binding(get: { e.kinds ?? Kind.start }, set: { e.kinds = $0; e.saveMore() })) } }
    private var right: some View {
        let found = Words.match(word).labels
        return VStack(alignment: .leading, spacing: 28) {
            part("Learned from you", nil) {
                if e.brain.rules.isEmpty { Text("You don’t have any rules yet. You can add one here, or comment on a photo while you check a month.").foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }
                ForEach(e.brain.rules) { q in HStack { Text(q.text).fixedSize(horizontal: false, vertical: true); Spacer(); Button("Remove") { e.remove(q) }.buttonStyle(Words_()).accessibilityLabel("Remove: \(q.text)") } }
                Divider()
                HStack(spacing: 10) { Picker("Rule", selection: $out) { Text("Keep out of my albums").tag(true); Text("Always put in my albums").tag(false) }.labelsHidden().frame(width: 200); TextField("Photos of food", text: $word).textFieldStyle(.plain).padding(.horizontal, 12).frame(height: 36).background(Color.page, in: RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.faint)).accessibilityLabel("A word for the rule") }
                HStack(spacing: 10) { if !found.isEmpty { Picker("It shows", selection: Binding(get: { found.contains(label) ? label : found[0] }, set: { label = $0 })) { ForEach(found, id: \.self) { Text(Words.plain($0)).tag($0) } }.labelsHidden() }; Spacer(minLength: 0); Button("Add rule") { let l = found.contains(label) ? label : found[0]; e.addRule(out ? .leaveOut(label: l) : .putIn(label: l)); word = "" }.buttonStyle(Fill()).fixedSize().disabled(found.isEmpty) }
            }
            part("Always on", nil) { ForEach(RulesPage.fixed, id: \.self) { t in HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: "lock").font(.system(size: 13)).foregroundStyle(Color.soft).accessibilityHidden(true); Text(t).fixedSize(horizontal: false, vertical: true) } } }
        }
    }
    private func note(_ v: Version) -> String { guard let b = v.before, let a = v.after, a > 0 else { return "\(v.examples) examples" }; return v.kept ? "Keepsake is using this. On photos it hadn’t seen, it was \(Int(a.rounded()))% correct, compared with \(Int(b.rounded()))% before." : "Keepsake isn’t using this, because it was \(Int(a.rounded()))% correct, compared with \(Int(b.rounded()))% before." }
    private func part<V: View>(_ t: String, _ s: String?, @ViewBuilder _ v: () -> V) -> some View { VStack(alignment: .leading, spacing: 12) { VStack(alignment: .leading, spacing: 2) { Text(t).font(face(20, .bold)); if let s { Text(s).font(face(14)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) } }; VStack(alignment: .leading, spacing: 14) { v() }.font(face(15)).modifier(Panel(pad: 20)) } }
}
/// A bar that goes right for yes and left for no.
struct Push: View { let v: Double; var body: some View { GeometryReader { g in let h = g.size.width / 2, w = max(3, h * min(1, abs(v))); ZStack(alignment: .leading) { Capsule().fill(Color.faint); Capsule().fill(v >= 0 ? Color.ring : Color.drop).frame(width: w).offset(x: v >= 0 ? h : h - w) } }.frame(height: 8).accessibilityElement().accessibilityLabel(v >= 0 ? "More likely" : "Less likely") } }
