// The plain facts about a photo, and everything the app remembers. All of it stays in the app's folder on this Mac.
import Foundation

public struct Photo: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var date: Date
    public var lat: Double?, lon: Double?
    public var favorite = false, screenshot = false, video = false, selfie = false, edited = false
    public var width = 4, height = 3
    public var people: [String] = []          // names tagged in Photos, when they can be read
    public var smile = 0.0
    public var face: [String: Double] = [:], topFace = 0.0, faceCount = 0      // how large each named face is, and the largest of all
    public init(id: String, date: Date) { self.id = id; self.date = date }
    public var ratio: Double { min(2.2, max(0.45, Double(max(1, width)) / Double(max(1, height)))) }
}

/// What Apple's Vision models saw in one picture.
public struct Seen: Codable, Sendable {
    public var print: [Float]                 // 768 numbers that describe the picture
    public var labels: [String: Float]
    public var faces = 0, bestFace: Float = 0, bigFace: Float = 0
    public var beauty: Float = 0, utility = false
    public var textLines = 0, pets = 0
    public var secret = false                 // looks like an ID, a medical paper or a password. The words are never kept.
    public var read: Bool?                    // its text was really read. Looks saved by older versions don't say, so those photos are looked at again.
    public var sure: Bool { textLines < 3 || secret || read == true }
    public init(print: [Float], labels: [String: Float]) { self.print = print; self.labels = labels }
    public func has(_ names: [String]) -> Float { names.map { labels[$0] ?? 0 }.max() ?? 0 }
}

public enum Words {
    static let food = ["food", "dessert", "baked_goods", "meat", "seafood", "salad", "pasta", "pizza", "fruit", "vegetable", "drink"]
    static let pets = ["dog", "cat", "canine", "feline", "animal", "bird"]
    static let paper = ["document", "receipt", "ticket", "map", "handwriting", "printed_page", "whiteboard", "credit_card", "computer_monitor", "sticky_note", "chart"]
    static let drawn = ["illustrations"]
    static let house = ["crane_construction", "tool", "toolbox", "power_saw", "screwdriver", "hammer", "brick", "hardhat", "measuring_tape", "wrench"]
    public static func plain(_ label: String) -> String { ["canine": "dogs", "feline": "cats"][label] ?? label.replacingOccurrences(of: "_other", with: "").replacingOccurrences(of: "_", with: " ") }
    /// Labels too wide to make a useful rule.
    static let wide: Set<String> = ["people", "adult", "material", "structure", "outdoor", "textile", "clothing", "land", "sky", "machine", "container", "conveyance", "animal", "mammal", "furniture", "wood_processed", "wood_natural", "consumer_electronics", "liquid", "housewares", "daytime", "interior_room", "domicile", "plant", "portal", "optical_equipment"]
}

public let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = .current; c.locale = Locale(identifier: "en_US"); return c }()
public func dayKey(_ d: Date) -> Int { let c = cal.dateComponents([.year, .month, .day], from: d); return c.year! * 10000 + c.month! * 100 + c.day! }
public func monthKey(_ d: Date) -> String { let c = cal.dateComponents([.year, .month], from: d); return String(format: "%04d-%02d", c.year!, c.month!) }
public func dayDate(_ k: Int) -> Date { cal.date(from: DateComponents(year: k / 10000, month: k / 100 % 100, day: k % 100, hour: 12))! }
public func monthName(_ m: String) -> String { cal.standaloneMonthSymbols[(Int(m.suffix(2)) ?? 1) - 1] }
public func km(_ a: (Double, Double), _ b: (Double, Double)) -> Double {
    let r = Double.pi / 180, x = sin((b.0 - a.0) * r / 2), y = sin((b.1 - a.1) * r / 2)
    return 12742 * asin(min(1, sqrt(x * x + cos(a.0 * r) * cos(b.0 * r) * y * y)))
}

public enum Spot: Codable, Hashable, Sendable {          // where a photo can go
    case month, event(String), memes, house, ai, out, delete
    public var evergreen: String? { switch self { case .memes: return "Memes"; case .house: return "House projects"; case .ai: return "AI photos"; default: return nil } }
    public var inAlbum: Bool { self != .out && self != .delete }
    /// Photos for the month or an event teach the album model. Memes and the like are their own kind.
    public var good: Bool { switch self { case .month, .event: return true; default: return false } }
}

/// One thing the person decided. The model learns only from these.
public struct Answer: Codable, Sendable {
    public var id: String, month: String, yes: Bool, x: [Float], weight: Float, source: String      // "judged", "favorite" or "review 2026-12"
    public init(id: String, month: String, yes: Bool, x: [Float], weight: Float, source: String) { self.id = id; self.month = month; self.yes = yes; self.x = x; self.weight = weight; self.source = source }
}

public struct Rule: Codable, Identifiable, Hashable, Sendable {
    public enum Kind: Codable, Hashable, Sendable {
        case leaveOut(label: String), putIn(label: String), place(lat: Double, lon: Double, name: String), keepOne, keepTwo, deleteScreenshots, written(String)
    }
    public var id = UUID(), kind: Kind, why: String, from: String
    public init(kind: Kind, why: String, from: String) { self.kind = kind; self.why = why; self.from = from }
    public var text: String {
        switch kind {
        case .leaveOut(let l): return "Keep photos of \(Words.plain(l)) out of my albums"
        case .putIn(let l): return "Always put photos of \(Words.plain(l)) in my albums"
        case .place(_, _, let n): return "Keep photos taken at \(n) out of my albums"
        case .keepOne: return "Keep only the best photo when several look alike"
        case .keepTwo: return "Keep up to two photos when several look alike"
        case .deleteScreenshots: return "Suggest deleting every screenshot, not only old ones"
        case .written(let t): return "“\(t)”"
        }
    }
    public var written: Bool { if case .written = kind { return true }; return false }          // free words from an older version; nothing follows them
}
public extension Words { static func wideLabel(_ l: String) -> Bool { wide.contains(l) } }
