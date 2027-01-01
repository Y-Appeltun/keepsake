// A pretend library, so the whole app can be tested without access to Photos. It uses free stock photos (Tests/Stock/CREDITS.md). Papers, screenshots and memes are drawn here.
import Foundation
import CoreGraphics
import AppKit
import ImageIO

public final class PretendPhotos: PhotoLibrary, @unchecked Sendable {
    public let pretend = true
    public enum Scene: String, CaseIterable { case beach, mountain, party, portrait, family, dog, food, receipt, screenshot, blur, snow, city, flower, comic, tools, card
        #if TESTING
        case dark, bright, gone
        #endif
    }
    static let usual: [Scene] = [.beach, .mountain, .party, .portrait, .family, .dog, .food, .receipt, .screenshot, .blur, .snow, .city, .flower, .comic, .tools, .card]
    private var made: [(Photo, Scene, Int)] = [], at: [String: Int] = [:]
    public private(set) var albums: [String: [String]] = [:], gone = Set<String>()
    private let lock = NSLock()
    struct Dice: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) } }

    #if TESTING
    /// Harder photos for the tests: a month with one photo, a month with 400, odd shapes, very dark and bright pictures, a long name, and photos that can't be fetched.
    public convenience init(hard: Bool, names: Bool = true) {
        self.init(); var n = 9000; func add(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int, _ s: Scene, _ w: Int, _ q: Int, _ people: [String] = []) { var p = Photo(id: "hard-\(n)", date: cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!); n += 1; p.width = w; p.height = q; p.people = people; if !people.isEmpty { p.faceCount = 1; p.topFace = 0.4; for k in people { p.face[k] = 0.4 } }; at[p.id] = made.count; made.append((p, s, n)) }
        add(2026, 4, 9, 12, 0, .beach, 1200, 900)
        for k in 0..<400 { add(2026, 3, 1 + k % 28, 8 + k % 11, (k * 7) % 60, [.beach, .mountain, .dog, .city, .flower, .party][k % 6], [1200, 600, 2400, 900][k % 4], [900, 1800, 700, 1200][k % 4]) }
        for k in 0..<12 { add(2026, 1, 3 + k, 12, 0, .portrait, 700, 1600, ["Maximiliana Alexandrovna van der Woude-Featherstonehaugh"]) }
        for k in 0..<8 { add(2026, 2, 4 + k, 12, 0, [.dark, .bright][k % 2], [2400, 700][k % 2], [800, 1700][k % 2]) }
        for k in 0..<6 { add(2026, 2, 16 + k, 12, 0, .gone, 1200, 900) }
        if !names { for i in made.indices { made[i].0.people = []; made[i].0.face = [:] } }
    }
    /// For pictures of the app: the names are only on photos that show the same person.
    public convenience init(show: Bool) {
        self.init(); var n = 0
        for i in made.indices { var (p, s, look) = made[i]; p.people = []; p.face = [:]
            if s == .portrait { look = (cal.component(.year, from: p.date) - 2021) + 7 * (n % 5); n += 1; p.people = ["Sam"]; p.face = ["Sam": 0.4] }
            if s == .family && [1, 3, 4, 5, 7].contains(look % 10) { p.people = ["Alex"]; p.face = ["Alex": look % 10 == 7 ? 0.35 : 0.12] }
            made[i] = (p, s, look) }
    }
    #endif
    public init() {
        var g = Dice(s: 7), n = 0; let home = (40.70, -74.00), away = (36.60, -121.90)
        func add(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int, _ s: Scene, _ look: Int, sec: Int = 0, away far: Bool = false) {
            var p = Photo(id: String(format: "pretend-%04d", n), date: cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min, second: sec))!); n += 1
            let c = far ? away : home; if s != .screenshot { p.lat = c.0 + Double.random(in: -0.01...0.01, using: &g); p.lon = c.1 + Double.random(in: -0.01...0.01, using: &g) }
            p.screenshot = s == .screenshot; p.favorite = [.family, .party, .beach].contains(s) && sec == 0 && Int.random(in: 0..<7, using: &g) == 0
            let tall = [.portrait, .screenshot, .receipt].contains(s); p.width = tall ? 900 : 1200; p.height = tall ? 1200 : 900
            if [.portrait, .family, .party].contains(s) { p.people = look % 2 == 0 ? ["Sam"] : ["Sam", "Alex"]; p.smile = 1; p.faceCount = s == .portrait ? 1 : s == .party ? 2 : 4; p.topFace = s == .portrait ? 0.4 : 0.19; for (k, n) in p.people.enumerated() { p.face[n] = s == .portrait ? 0.4 - 0.25 * Double(k) : s == .party ? 0.13 : 0.19 - 0.06 * Double(k) } }
            at[p.id] = made.count; made.append((p, s, look))
        }
        for (y, m) in [(2026, 5), (2026, 6), (2026, 7), (2026, 8), (2026, 9), (2026, 10), (2026, 11), (2026, 12)] {
            for d in stride(from: 2, through: 28, by: 2) where d < 12 || d > 15 {
                let s = PretendPhotos.usual.randomElement(using: &g)!, l = Int.random(in: 0..<1000, using: &g), h = Int.random(in: 9..<19, using: &g); add(y, m, d, h, 10, s, l)
                if [.portrait, .dog, .family].contains(s) { add(y, m, d, h, 10, s, l, sec: 6); add(y, m, d, h, 10, s, l, sec: 13) }
                if d % 4 == 0 { add(y, m, d, h, 40, [Scene.food, .receipt, .blur, .flower, .tools].randomElement(using: &g)!, l + 1) }
            }
            if m % 2 == 0 { for k in 0..<9 { add(y, m, 12 + k / 3, 10 + k % 3 * 3, 5, [Scene.beach, .mountain, .family, .city][k % 4], 40 + m * 10 + k, away: true) } }      // a trip
            else { for k in 0..<8 { add(y, m, 14, 14, k * 6, k % 3 == 2 ? .food : .party, 400 + m * 10 + k) } }                                                            // a party
            if m == 12 { for k in 0..<5 { add(y, m, 25, 9, k * 9, [Scene.family, .snow, .portrait][k % 3], 700 + k) } }
        }
        g = Dice(s: 11); for y in 2021...2025 { for k in 0..<9 { add(y, [2, 6, 10][k % 3], 3 + k * 2, 11, 20, [Scene.portrait, .party, .family, .beach, .portrait][k % 5], y * 10 + k) } }      // earlier years, for the birthday albums
    }
    /// As many albums as a real library has, for the tests.
    public func crowd(_ ids: [String]) { lock.withLock { for y in 2018...2026 { albums["\(y)/Best of \(y)"] = Array(ids.prefix(30)); for m in 1...12 { for (k, n) in ["All of the month", "Trip, the \(m + 3) to \(m + 9), with a longer name", "Birthday"].enumerated() { albums["\(y)/\(y)-\(m < 10 ? "0" : "")\(m)/\(n)"] = Array(ids.shuffled().prefix(12 + k * 9)) } } }; albums["Birthdays/Someone"] = Array(ids.prefix(5)); for k in 0..<60 { albums["Loose album \(k)"] = Array(ids.prefix(k % 7 + 1)) } } }
    public func inAlbum(_ path: [String]) async -> Set<String> { lock.withLock { Set(albums[path.joined(separator: "/")] ?? []) } }
    public func albums() async -> [Shelf] { lock.withLock { albums.filter { !$0.value.isEmpty }.map { Shelf(id: $0.key, path: $0.key.components(separatedBy: "/"), count: $0.value.count, cover: $0.value.first) } } }
    public func inside(_ album: String) async -> [String] { lock.withLock { albums[album] ?? [] } }
    public var slow = 0.0          // seconds to read the library, as a real one takes
    public func photos(_ say: @escaping @Sendable (Double) -> Void) async -> [Photo] { if slow > 0 { try? await Task.sleep(nanoseconds: UInt64(slow * 1e9)) }; say(1); return lock.withLock { made.map(\.0).filter { !gone.contains($0.id) } } }
    public func picture(_ id: String, _ side: Int) async -> CGImage? { guard let i = at[id] else { return nil }
        #if TESTING
        if made[i].1 == .gone { return nil }; if [.dark, .bright].contains(made[i].1) { return PretendPhotos.plain(made[i].0, side, made[i].1 == .dark) }
        #endif
        return PretendPhotos.draw(made[i].1, made[i].2, cal.component(.second, from: made[i].0.date), made[i].0, side) }
    public func albumExists(_ path: [String]) async -> Bool { lock.withLock { albums[path.joined(separator: "/")] != nil } }
    public func fill(_ plan: [(path: [String], ids: [String])], _ say: @escaping @Sendable (Double) -> Void) async throws -> (Filled, [Added]) {
        var r = Filled(), log: [Added] = []
        for (k, (path, ids)) in plan.enumerated() {
            lock.withLock { let n = path.joined(separator: "/"), have = Set(albums[n] ?? []), new = ids.filter { !have.contains($0) }; if albums[n] == nil { r.albums += 1 }; log.append(Added(album: n, path: path, ids: new, made: albums[n] == nil)); albums[n, default: []] += new; r.photos += new.count; r.already += ids.count - new.count }
            say(Double(k + 1) / Double(plan.count)); try await Task.sleep(nanoseconds: 60_000_000)
        }
        return (r, log)
    }
    public func unfill(_ a: [Added]) async throws { lock.withLock { for q in a { albums[q.album]?.removeAll { q.ids.contains($0) } } } }
    public func delete(_ ids: [String]) async throws -> Bool { lock.withLock { gone.formUnion(ids) }; return true }

    #if TESTING
    static func plain(_ p: Photo, _ side: Int, _ dark: Bool) -> CGImage? { let k = Double(side) / Double(max(p.width, p.height)), W = Int(Double(p.width) * k), H = Int(Double(p.height) * k); guard let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }; c.setFillColor(gray: dark ? 0.01 : 0.995, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: W, height: H)); c.setFillColor(gray: dark ? 0.06 : 0.93, alpha: 1); c.fillEllipse(in: CGRect(x: W / 3, y: H / 3, width: W / 4, height: W / 4)); return c.makeImage() }
    #endif
    /// One picture, for the welcome page.
    static func sample(_ s: Scene, _ look: Int) -> CGImage? { var p = Photo(id: "", date: Date()); p.width = 1200; p.height = 900; return draw(s, look, 0, p, 640) }
    /// The stock photos by scene. The app carries only the few on its welcome page; the tests use the whole folder.
    static let stock: [String: [URL]] = {
        let places = [Bundle.main.resourceURL?.appendingPathComponent("Stock"), URL(fileURLWithPath: "Tests/Stock")].compactMap { $0 }
        for d in places { let f = ((try? FileManager.default.contentsOfDirectory(at: d, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "jpg" }; if !f.isEmpty { return Dictionary(grouping: f.sorted { $0.lastPathComponent < $1.lastPathComponent }) { String($0.lastPathComponent.prefix { $0 != "-" }) } } }
        return [:]
    }()
    /// A stock photo cut to the photo's shape. Shots of the same moment are cut a little differently, and so are photos that share a picture.
    private static func print(_ s: Scene, _ look: Int, _ sec: Int, _ W: Int, _ H: Int) -> CGImage? {
        guard let l = stock[s.rawValue], let src = CGImageSourceCreateWithURL(l[look % l.count] as CFURL, nil), let im = CGImageSourceCreateImageAtIndex(src, 0, nil), let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let zoom = 1.02 + Double(look / l.count % 5) * 0.05 + Double(sec) * 0.004, k = max(Double(W) / Double(im.width), Double(H) / Double(im.height)) * zoom, w = Double(im.width) * k, h = Double(im.height) * k
        c.interpolationQuality = .high; c.draw(im, in: CGRect(x: (Double(W) - w) * 0.5, y: (Double(H) - h) * 0.65, width: w, height: h)); return c.makeImage()
    }
    static func draw(_ s: Scene, _ look: Int, _ sec: Int, _ p: Photo, _ side: Int) -> CGImage? {
        let k = min(1, Double(side) / Double(max(p.width, p.height))), W = Int(Double(p.width) * k), H = Int(Double(p.height) * k)
        if let im = print(s, look, sec, W, H) { return im }
        guard let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.scaleBy(x: Double(W) / 100, y: Double(W) / 100); let h = 100 * Double(H) / Double(W); var g = Dice(s: UInt64(look) &* 77 &+ 5)
        func r(_ a: Double, _ b: Double) -> Double { Double.random(in: a...b, using: &g) }
        func hue(_ x: Double, _ s: Double, _ b: Double) -> CGColor { NSColor(hue: x.truncatingRemainder(dividingBy: 1), saturation: s, brightness: b, alpha: 1).usingColorSpace(.sRGB)!.cgColor }
        func box(_ x: Double, _ y: Double, _ w: Double, _ q: Double, _ f: CGColor) { c.setFillColor(f); c.fill(CGRect(x: x, y: y, width: w, height: q)) }
        func dot(_ x: Double, _ y: Double, _ w: Double, _ q: Double, _ f: CGColor) { c.setFillColor(f); c.fillEllipse(in: CGRect(x: x - w / 2, y: y - q / 2, width: w, height: q)) }
        func sky(_ a: CGColor, _ b: CGColor) { c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [a, b] as CFArray, locations: [0, 1])!, start: CGPoint(x: 0, y: h), end: .zero, options: []) }
        func shape(_ pts: [(Double, Double)], _ f: CGColor) { c.setFillColor(f); c.beginPath(); c.move(to: CGPoint(x: pts[0].0, y: pts[0].1)); for q in pts.dropFirst() { c.addLine(to: CGPoint(x: q.0, y: q.1)) }; c.fillPath() }
        func words(_ t: String, _ x: Double, _ y: Double, _ size: Double, _ f: CGColor, bold: Bool = false) { let a = NSAttributedString(string: t, attributes: [.font: NSFont.systemFont(ofSize: size, weight: bold ? .heavy : .regular), .foregroundColor: NSColor(cgColor: f)!]); c.textPosition = CGPoint(x: x, y: y); CTLineDraw(CTLineCreateWithAttributedString(a), c) }
        let wig = Double(sec) * 0.18, ink = hue(0.6, 0.4, 0.15), white = hue(0, 0, 1)
        func person(_ x: Double, _ y: Double, _ z: Double) {
            let skin = hue(0.07, r(0.25, 0.6), r(0.5, 0.97)), hair = hue(r(0.02, 0.12), r(0.3, 0.8), r(0.1, 0.6)), shirt = hue(r(0, 1), 0.65, 0.85)
            c.setFillColor(shirt); c.addPath(CGPath(roundedRect: CGRect(x: x - z * 0.75, y: y - z * 1.9, width: z * 1.5, height: z * 1.5), cornerWidth: z * 0.5, cornerHeight: z * 0.5, transform: nil)); c.fillPath()
            dot(x, y + z * 0.16, z * 1.16, z * 1.3, hair); dot(x, y, z, z * 1.16, skin)
            for e in [-1.0, 1.0] { dot(x + e * z * 0.2, y + z * 0.1, z * 0.16, z * 0.13, white); dot(x + e * z * 0.2, y + z * 0.1, z * 0.08, z * 0.1, ink); dot(x + e * z * 0.3, y - z * 0.13, z * 0.17, z * 0.1, hue(0.98, 0.35, 0.95)) }
            c.setStrokeColor(hue(0.99, 0.7, 0.6)); c.setLineWidth(z * 0.06); c.setLineCap(.round); c.addArc(center: CGPoint(x: x, y: y - z * 0.1), radius: z * 0.22, startAngle: .pi * 1.15, endAngle: .pi * 1.85, clockwise: false); c.strokePath()
        }
        switch s {
        #if TESTING
        case .dark, .bright, .gone: break
        #endif
        case .beach: let t = r(0, 1); sky(hue(0.57, 0.5, 0.95), hue(0.08, t * 0.5, 1)); dot(r(20, 80), h * 0.82, 12, 12, hue(0.13, 0.5, 1)); box(0, h * 0.28, 100, h * 0.27, hue(0.53, 0.65, 0.75)); for i in 0..<5 { box(r(0, 70), h * (0.3 + Double(i) * 0.05), r(8, 26), 0.6, hue(0.52, 0.2, 0.97)) }; box(0, 0, 100, h * 0.3, hue(0.11, 0.35, 0.94)); let x = r(18, 75); shape([(x - 14, h * 0.38), (x, h * 0.5), (x + 14, h * 0.38)], hue(r(0, 1), 0.7, 0.9)); box(x - 0.5, h * 0.14, 1, h * 0.26, hue(0.08, 0.5, 0.5))
        case .mountain: sky(hue(0.58, 0.45, 0.95), hue(0.55, 0.1, 1)); for i in 0..<4 { let x = r(0, 100), w = r(30, 55), t = h * r(0.55, 0.85), b = 0.45 + Double(i) * 0.08; shape([(x - w, 0), (x, t), (x + w, 0)], hue(0.6, 0.25, b)); shape([(x - w * 0.16, t * 0.84), (x, t), (x + w * 0.16, t * 0.84)], white) }; for _ in 0..<14 { let x = r(0, 100), t = r(8, 15); shape([(x - 3.5, 0), (x, t), (x + 3.5, 0)], hue(0.38, 0.55, r(0.25, 0.45))) }
        case .party: sky(hue(r(0, 1), 0.2, 0.98), hue(0.1, 0.25, 0.9)); for _ in 0..<7 { let x = r(5, 95), y = h * r(0.6, 0.93); c.setStrokeColor(ink); c.setLineWidth(0.2); c.move(to: CGPoint(x: x, y: y)); c.addLine(to: CGPoint(x: x + r(-3, 3), y: y - 18)); c.strokePath(); dot(x, y, 8, 10, hue(r(0, 1), 0.7, 0.95)) }; box(0, 0, 100, h * 0.18, hue(0.07, 0.45, 0.65)); person(24, h * 0.44, 13); person(78, h * 0.43, 13); box(40, h * 0.18, 22, 11, hue(0.93, 0.25, 1)); box(44, h * 0.18 + 11, 14, 7, white); for i in 0..<4 { box(46 + Double(i) * 3, h * 0.18 + 18, 0.8, 5, hue(r(0, 1), 0.6, 0.9)); dot(46.4 + Double(i) * 3, h * 0.18 + 24, 1.3, 2.2, hue(0.11, 0.8, 1)) }
        case .portrait: sky(hue(r(0, 1), 0.25, 0.9), hue(0.3, 0.3, 0.7)); person(50 + wig, h * 0.55, 40)
        case .family: sky(hue(0.55, 0.3, 1), hue(0.28, 0.35, 0.85)); box(0, 0, 100, h * 0.3, hue(0.3, 0.5, 0.65)); person(22 + wig, h * 0.52, 18); person(44, h * 0.56, 19); person(65 - wig, h * 0.4, 14); person(83, h * 0.37, 13)
        case .dog: sky(hue(0.13, 0.15, 0.95), hue(0.3, 0.45, 0.7)); let f = hue(0.08, r(0.35, 0.6), r(0.45, 0.85)), d = hue(0.07, 0.55, 0.35), x = 50 + wig; dot(x, h * 0.2, 44, 50, f); dot(x, h * 0.55, 38, 36, f); dot(x - 20, h * 0.56, 11, 27, d); dot(x + 20, h * 0.56, 11, 27, d); dot(x, h * 0.48, 20, 16, white); dot(x, h * 0.52, 8, 5.5, ink); dot(x - 8, h * 0.61, 4.5, 5, ink); dot(x + 8, h * 0.61, 4.5, 5, ink); dot(x, h * 0.42, 6, 9, hue(0.97, 0.5, 0.95))
        case .food: box(0, 0, 100, h, hue(0.08, 0.4, r(0.5, 0.75))); dot(50, h / 2, 64, 64, white); dot(50, h / 2, 50, 50, hue(0.1, 0.1, 0.94)); for _ in 0..<16 { dot(50 + r(-17, 17), h / 2 + r(-17, 17), r(5, 12), r(5, 12), hue([0.02, 0.1, 0.3, 0.07].randomElement(using: &g)!, r(0.6, 0.9), r(0.55, 0.9))) }; box(8, h * 0.25, 2, h * 0.5, hue(0, 0, 0.8)); box(90, h * 0.25, 2, h * 0.5, hue(0, 0, 0.8))
        case .receipt: box(0, 0, 100, h, hue(0.07, 0.35, 0.45)); box(18, h * 0.05, 64, h * 0.9, hue(0, 0, 0.97)); words("CORNER STORE", 27, h * 0.87, 6, ink, bold: true); for i in 0..<11 { words("ITEM \(look % 90 + i)", 23, h * 0.79 - Double(i) * 8, 4, ink); words("$\(3 + (look + i * 7) % 20).99", 64, h * 0.79 - Double(i) * 8, 4, ink) }; words("TOTAL  $\(40 + look % 50).20", 23, h * 0.11, 5.5, ink, bold: true)
        case .screenshot: box(0, 0, 100, h, white); box(0, h - 16, 100, 16, hue(0.6, 0.6, 0.9)); words("Messages", 34, h - 11, 7, white, bold: true); for i in 0..<7 { let me = (i + look) % 2 == 0, y = h - 30 - Double(i) * 14; c.setFillColor(me ? hue(0.58, 0.7, 1) : hue(0, 0, 0.9)); c.addPath(CGPath(roundedRect: CGRect(x: me ? 36 : 5, y: y, width: 58, height: 10), cornerWidth: 4, cornerHeight: 4, transform: nil)); c.fillPath(); words(["On my way home", "Did you get milk?", "See you at five", "The bus is late"][(i + look) % 4], me ? 40 : 9, y + 3, 5, me ? white : ink) }
        case .blur: sky(hue(r(0, 1), 0.1, 0.35), hue(0.1, 0.15, 0.22)); for _ in 0..<5 { dot(r(0, 100), r(0, h), r(30, 60), r(20, 40), hue(r(0, 1), 0.15, r(0.2, 0.4))) }
        case .snow: sky(hue(0.6, 0.15, 0.85), hue(0.6, 0.05, 1)); box(0, 0, 100, h * 0.3, white); dot(50, h * 0.28, 32, 30, white); dot(50, h * 0.48, 23, 22, hue(0.6, 0.03, 0.98)); dot(50, h * 0.64, 16, 16, white); dot(47, h * 0.66, 1.8, 1.8, ink); dot(53, h * 0.66, 1.8, 1.8, ink); shape([(50, h * 0.64), (59, h * 0.62), (50, h * 0.62)], hue(0.07, 0.85, 1)); box(40, h * 0.55, 20, 3, hue(r(0, 1), 0.7, 0.85)); for _ in 0..<40 { dot(r(0, 100), r(0, h), 1.2, 1.2, white) }
        case .city: sky(hue(0.62, 0.5, 0.45), hue(0.06, 0.5, 0.95)); for i in 0..<9 { let t = h * r(0.3, 0.8), x = Double(i) * 11.5; box(x, 0, 10.5, t, hue(0.62, 0.35, r(0.2, 0.4))); for a in 0..<3 { for b in 0..<Int(t / 7) where r(0, 1) > 0.4 { box(x + 1.5 + Double(a) * 3, 3 + Double(b) * 7, 1.8, 3, hue(0.13, 0.5, 1)) } } }
        case .flower: sky(hue(0.3, 0.4, 0.55), hue(0.32, 0.5, 0.35)); let f = hue(r(0.8, 1.15), 0.65, 0.97); box(49, 0, 2, h * 0.5, hue(0.33, 0.6, 0.45)); for i in 0..<9 { let a = Double(i) / 9 * 2 * .pi; dot(50 + cos(a) * 16, h * 0.55 + sin(a) * 16, 17, 17, f) }; dot(50, h * 0.55, 16, 16, hue(0.13, 0.8, 0.95))
        case .comic: box(0, 0, 100, h, hue(r(0, 1), 0.45, 1)); dot(50, h * 0.45, 40, 40, hue(0.14, 0.75, 1)); dot(42, h * 0.5, 6, 9, ink); dot(58, h * 0.5, 6, 9, ink); dot(50, h * 0.36, 17, 8, hue(0.99, 0.7, 0.7)); words("WHEN IT IS MONDAY", 8, h * 0.86, 8.4, ink, bold: true); words("AGAIN", 37, h * 0.05, 9, ink, bold: true)
        case .tools: box(0, 0, 100, h, hue(0.08, 0.45, 0.72)); for i in 0..<7 { box(0, Double(i) * 12, 100, 0.5, hue(0.07, 0.5, 0.5)) }; c.saveGState(); c.translateBy(x: 50, y: h / 2); c.rotate(by: r(-0.8, 0.8)); box(-3, -28, 6, 42, hue(0.06, 0.6, 0.5)); box(-14, 13, 28, 10, hue(0.6, 0.08, 0.45)); c.restoreGState(); for _ in 0..<6 { dot(r(8, 92), r(5, h - 5), 2.5, 2.5, hue(0.6, 0.05, 0.7)) }
        case .card: box(0, 0, 100, h, hue(0.07, 0.25, 0.5)); box(10, h * 0.15, 80, h * 0.7, hue(0.55, 0.15, 0.97)); words("SAMPLE PASSPORT", 16, h * 0.72, 7, ink, bold: true); words("Date of birth  01 JAN 2000", 16, h * 0.55, 5, ink); words("No. 0000 0000 0000 0000", 16, h * 0.42, 5, ink); words("This is a drawn example", 16, h * 0.28, 5, ink)
        }
        return c.makeImage()
    }
}
#if TESTING
extension PretendPhotos { func scene(_ id: String) -> Scene { made[at[id]!].1 } 
    /// Whether the stock photo shows a cake: party-0, 2, 4 and 6 do (Tests/Stock).
    func cake(_ id: String) -> Bool { let m = made[at[id]!]; return m.1 == .party && [0, 2, 4, 6].contains(m.2 % 7) } }
#endif
