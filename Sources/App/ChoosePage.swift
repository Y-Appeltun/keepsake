// Which albums the app makes. Asked once, before the first photos, and again in Settings.
import SwiftUI

enum Kind: String, Codable, CaseIterable, Identifiable {
    case events, best, print, birthdays, memes, house, ai
    var id: String { rawValue }
    var name: String { switch self { case .events: return "Trips, holidays and events"; case .best: return "Best of each year"; case .print: return "Family print picks for each year"; case .birthdays: return "An album for each person"; case .memes: return "Memes"; case .house: return "House projects"; case .ai: return "AI photos" } }
    var about: String { switch self {
        case .events: return "Keepsake finds trips, holidays and busy days in each month. You decide which ones get their own album."
        case .best: return "Your strongest photos from every month are collected in one album for the year, without near-identical shots."
        case .print: return "The best photos with people in them are collected in one album for the year, so they’re easy to find when you want to print some."
        case .birthdays: return "You choose someone you’ve named in Photos, and Keepsake suggests the best photos of them from every year."
        case .memes: return "Jokes and cartoons go in an album of their own, so they don’t get mixed in with your family photos."
        case .house: return "You add the first few photos of work on your home, and Keepsake then suggests similar ones each month."
        case .ai: return "You add the first few pictures that were made with AI, and Keepsake then suggests similar ones each month."
    } }
    var icon: String { switch self { case .events: return "suitcase"; case .best: return "star"; case .print: return "printer"; case .birthdays: return "person"; case .memes: return "face.smiling"; case .house: return "hammer"; case .ai: return "sparkles" } }
    static let groups: [(String, [Kind])] = [("Inside each year", [.events, .best, .print]), ("Next to the years", [.birthdays, .memes, .house, .ai])]
    static let start: Set<Kind> = [.events, .best, .birthdays]
}

struct KindList: View {
    @Binding var on: Set<Kind>
    var body: some View { VStack(alignment: .leading, spacing: 26) { ForEach(Kind.groups, id: \.0) { t, l in VStack(alignment: .leading, spacing: 14) { Text(t).font(face(14, .bold)).foregroundStyle(Color.soft); ForEach(l) { k in
        Toggle(isOn: Binding(get: { on.contains(k) }, set: { if $0 { on.insert(k) } else { on.remove(k) } })) { HStack(spacing: 14) { Image(systemName: k.icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.keep).frame(width: 28); VStack(alignment: .leading, spacing: 1) { Text(k.name).font(face(16, .semibold)); Text(k.about).font(face(14)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true) }; Spacer(minLength: 0) } }.toggleStyle(Switch())
    } } } } }
}

/// What the albums look like in Photos. It follows the choices.
struct Example: View {
    let on: Set<Kind>
    private func row(_ d: Int, _ t: String, folder: Bool = false) -> some View { HStack(spacing: 9) { Image(systemName: folder ? "folder" : "photo.on.rectangle").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.keep).frame(width: 20); Text(t).font(face(15, folder ? .bold : .medium)).fixedSize(horizontal: false, vertical: true) }.padding(.leading, CGFloat(d) * 22).accessibilityElement(children: .combine).accessibilityLabel("\(folder ? "Folder" : "Album"): \(t)") }
    var body: some View { VStack(alignment: .leading, spacing: 12) {
        Text("How it will look in Photos").font(face(16, .bold)).padding(.bottom, 2)
        row(0, "2026", folder: true); row(1, "2026-12 December", folder: true); row(2, "All of December")
        if on.contains(.events) { row(2, "Christmas"); row(2, "Trip, December 12 to 14") }
        if on.contains(.best) { row(1, "Best of 2026") }; if on.contains(.print) { row(1, "Family print picks 2026") }
        if on.contains(.birthdays) { row(0, People.folder, folder: true); row(1, "Sam") }
        if on.contains(.memes) { row(0, "Memes") }; if on.contains(.house) { row(0, "House projects") }; if on.contains(.ai) { row(0, "AI photos") }
        Text("This is an example. A photo from a trip or a holiday is also in that month’s “All of” album, so the month is always complete.").font(face(14)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
    } }
}

struct ChoosePage: View {
    @EnvironmentObject var e: Engine; @State private var on = Kind.start
    var body: some View {
        Page { VStack(alignment: .leading, spacing: 24) {
            Head(title: "Which albums do you want?", sub: "Keepsake makes a folder in Photos for each year, and a folder inside it for each month. Every month gets one album with all the photos you kept. If there was a trip or a holiday that month, it also gets its own album next to it.")
            HStack(alignment: .top, spacing: 20) { KindList(on: $on).modifier(Panel()); Example(on: on).modifier(Panel()).frame(width: 320) }
            HStack(spacing: 20) { Text("You can change these choices later in Rules. Nothing is added to Photos until you press the Fill my albums button.").foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true); Spacer(); Button("Continue") { e.choose(on) }.buttonStyle(Fill(big: true)).keyboardShortcut(.defaultAction) }
        }.frame(maxWidth: 1000).frame(maxWidth: .infinity) }.onAppear { on = e.kinds ?? Kind.start }
    }
}
