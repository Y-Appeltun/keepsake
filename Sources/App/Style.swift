// Colors, type and the small parts every screen uses. The look comes from the design guide for 0.8.
import SwiftUI
import Vision

extension Color {
    static func two(_ l: UInt32, _ d: UInt32) -> Color { Color(nsColor: NSColor(name: nil) { a in let h = a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? d : l; return NSColor(srgbRed: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255, alpha: 1) }) }
    static let page = two(0xffffff, 0x17191a), side = two(0xe3ece6, 0x202426), card = two(0xedf3ef, 0x25292b), ink = two(0x16231b, 0xf2f4f3), soft = two(0x52635a, 0xa9b3ae), faint = two(0xd5dfd8, 0x363c3e)
    /// Scores: green for a likely pick, yellow for one that could go either way, red for an unlikely one.
    static func score(_ v: Double) -> (Color, Color) { let n = Int((v * 100).rounded()); return n >= 60 ? (Color(red: 0.09, green: 0.46, blue: 0.23), .white) : n >= 40 ? (Color(red: 0.96, green: 0.77, blue: 0.26), Color(red: 0.14, green: 0.1, blue: 0.02)) : (Color(red: 0.72, green: 0.16, blue: 0.12), .white) }
    /// Accent means picked, the main button or the current page. Blue means selected, and nothing else.
    static let go = two(0x1f5a3c, 0xf4c04e), goInk = two(0xffffff, 0x231a04), keep = go, ring = go, pick = two(0x0a5fd6, 0x6fb0ff), drop = two(0xac2d1c, 0xff9b8c), warn = two(0x8a4b00, 0xffc53d), front = two(0xb4c6ba, 0x4a5153), behind = two(0xd0dcd4, 0x353b3d)
}
func face(_ s: CGFloat, _ w: Font.Weight = .medium) -> Font { .custom("Avenir Next", size: s).weight(w) }

struct Fill: ButtonStyle {
    var color = Color.go, ink = Color.goInk, big = false
    @Environment(\.isEnabled) var on
    func makeBody(configuration c: Configuration) -> some View { c.label.font(face(big ? 17 : 15, .semibold)).lineLimit(1).foregroundStyle(ink).padding(.horizontal, big ? 24 : 18).frame(minHeight: big ? 50 : 44).background(color, in: RoundedRectangle(cornerRadius: 10)).opacity(on ? (c.isPressed ? 0.8 : 1) : 0.4).contentShape(Rectangle()) }
}
struct Quiet: ButtonStyle { @Environment(\.isEnabled) var on; func makeBody(configuration c: Configuration) -> some View { c.label.font(face(15, .semibold)).lineLimit(1).foregroundStyle(Color.ink).padding(.horizontal, 16).frame(minHeight: 44).background(c.isPressed ? Color.faint : Color.page, in: RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.faint, lineWidth: 1)).opacity(on ? 1 : 0.4).contentShape(Rectangle()) } }
/// A small action in words, such as Select all.
struct Words_: ButtonStyle { var color = Color.go; func makeBody(configuration c: Configuration) -> some View { c.label.font(face(14, .semibold)).lineLimit(1).foregroundStyle(color).opacity(c.isPressed ? 0.6 : 1).padding(.horizontal, 8).frame(minHeight: 32).contentShape(Rectangle()) } }
struct Switch: ToggleStyle {
    func makeBody(configuration c: Configuration) -> some View { Button { c.isOn.toggle() } label: { HStack(spacing: 14) { c.label; ZStack(alignment: c.isOn ? .trailing : .leading) { Capsule().fill(c.isOn ? Color.go : Color.soft.opacity(0.6)); Circle().fill(c.isOn ? Color.goInk : .white).padding(3) }.frame(width: 44, height: 26) }.contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityRepresentation { Toggle(isOn: c.$isOn) { c.label } } }
}

@MainActor final class Pictures { let spots = NSCache<NSString, NSValue>(); static let all = Pictures(); let c = NSCache<NSString, NSImage>(); init() { c.countLimit = 400 } }
struct Pic: View {
    @EnvironmentObject var e: Engine; let id: String; var side = 640, fit = false
    @State private var im: NSImage?; @State private var spot = CGPoint(x: 0.5, y: 0.5); @State private var failed = false
    var body: some View {
        ZStack {
            if !fit { Color.faint }
            if let im {
                if fit { Image(nsImage: im).resizable().aspectRatio(contentMode: .fit) } else {
                    GeometryReader { g in let k = max(g.size.width / max(1, im.size.width), g.size.height / max(1, im.size.height)), w = im.size.width * k, h = im.size.height * k
                        Image(nsImage: im).resizable().frame(width: w, height: h).offset(x: min(0, max(g.size.width - w, g.size.width / 2 - spot.x * w)), y: min(0, max(g.size.height - h, g.size.height / 2 - spot.y * h)))
                    }.clipped().allowsHitTesting(false)
                }
            } else if failed { Image(systemName: "icloud.slash").font(.title).foregroundStyle(Color.soft).accessibilityLabel("This photo couldn’t be opened") }
        }
            .task(id: id) {
                let k = "\(e.pretend)-\(id)-\(side)" as NSString, f = "\(e.pretend)-\(id)" as NSString; if let c = Pictures.all.c.object(forKey: k), fit || Pictures.all.spots.object(forKey: f) != nil { spot = Pictures.all.spots.object(forKey: f)?.pointValue ?? spot; im = c; return }; im = nil; failed = false; let l = e.lib, fit = fit
                if let (g, s) = await Task.detached(operation: { () -> (CGImage, CGPoint)? in guard let g = await l.picture(id, side) else { return nil }; return (g, fit ? CGPoint(x: 0.5, y: 0.5) : await Pic.off { Pic.middle(g) }) }).value { let n = NSImage(cgImage: g, size: .zero); Pictures.all.c.setObject(n, forKey: k); if !fit { Pictures.all.spots.setObject(NSValue(point: s), forKey: f) }; if !Task.isCancelled { spot = s; im = n } } else { failed = true }
            }
    }
    /// Looking for faces holds its thread, so it has a queue of its own. Sharing Swift's few threads could stop the whole app.
    nonisolated private static let eyes = DispatchQueue(label: "faces", qos: .userInitiated)
    nonisolated static func off<T: Sendable>(_ f: @escaping @Sendable () -> T) async -> T { await withCheckedContinuation { c in eyes.async { c.resume(returning: f()) } } }
    /// What should stay in view when a photo is cropped: the faces, or else a bit above the middle of a tall one.
    nonisolated static func middle(_ g: CGImage) -> CGPoint {
        let r = VNDetectFaceRectanglesRequest(); try? VNImageRequestHandler(cgImage: g).perform([r])
        let l = (r.results ?? []).map(\.boundingBox), top = l.map(\.height).max() ?? 0; guard let f = l.first else { return CGPoint(x: 0.5, y: g.height > g.width ? 0.42 : 0.5) }
        let all = l.filter { $0.height > top / 2 }.reduce(f) { $0.union($1) }; return CGPoint(x: all.midX, y: 1 - all.midY)
    }
}
/// Reads plain keys (arrows, space) wherever the focus is. SwiftUI's own shortcuts miss the arrow keys when nothing is focused.
struct Keys: ViewModifier {
    let on: (UInt16) -> Bool; @State private var m: Any?; @State private var box = Hold()
    final class Hold { var on: (UInt16) -> Bool = { _ in false } }
    func body(content: Content) -> some View {
        box.on = on
        return content.onAppear { let b = box; m = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if !e.modifierFlags.intersection([.command, .control, .option]).isEmpty || NSApp.keyWindow?.firstResponder is NSTextView || NSApp.keyWindow?.attachedSheet != nil { return e }
            return b.on(e.keyCode) ? nil : e
        } }.onDisappear { if let m { NSEvent.removeMonitor(m) }; m = nil }
    }
}
extension View { func keys(_ on: @escaping (UInt16) -> Bool) -> some View { modifier(Keys(on: on)) } }
extension Pictures {
    /// Gets the next pictures ready, so they are there when it's their turn.
    func warm(_ ids: [String], _ side: Int, _ e: Engine) async {
        for id in ids { let k = "\(e.pretend)-\(id)-\(side)" as NSString; if Task.isCancelled { return }; if c.object(forKey: k) != nil { continue }; let l = e.lib; if let g = await Task.detached(operation: { await l.picture(id, side) }).value { c.setObject(NSImage(cgImage: g, size: .zero), forKey: k) } }
    }
}
struct Bar: View { var v: Double; var color = Color.ring; var body: some View { GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(Color.faint); Capsule().fill(color).frame(width: max(8, g.size.width * min(1, v))) } }.frame(height: 6).accessibilityElement().accessibilityLabel("Progress").accessibilityValue("\(Int(v * 100)) percent") } }
