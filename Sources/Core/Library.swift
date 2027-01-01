// Where photos come from and where albums go. Two kinds: the real Photos library, and a pretend one with drawn pictures.
import Foundation
import CoreGraphics
import Photos
import AppKit
import SQLite3

public struct Filled: Sendable { public var albums = 0, photos = 0, already = 0, missing = 0; public init() {} }
public protocol PhotoLibrary: AnyObject, Sendable {
    var pretend: Bool { get }
    func photos(_ say: @escaping @Sendable (Double) -> Void) async -> [Photo]
    func picture(_ id: String, _ side: Int) async -> CGImage?
    func albumExists(_ path: [String]) async -> Bool
    func inAlbum(_ path: [String]) async -> Set<String>
    /// Every album in the library, with the folders it's in. Only reads.
    func albums() async -> [Shelf]
    /// The photos of one album, in its own order.
    func inside(_ album: String) async -> [String]
    /// Adds photos to albums and makes the ones that are missing. It never removes anything. Gives back what it added, so it can be undone.
    func fill(_ plan: [(path: [String], ids: [String])], _ say: @escaping @Sendable (Double) -> Void) async throws -> (Filled, [Added])
    /// Takes the photos that the app added out of the albums again. The photos stay in the library.
    func unfill(_ a: [Added]) async throws
    /// Moves photos to Recently Deleted. In the real library macOS asks the person first.
    func delete(_ ids: [String]) async throws -> Bool
}
public extension PhotoLibrary { func photos() async -> [Photo] { await photos { _ in } } }
/// An album that's already in Photos.
public struct Shelf: Identifiable, Equatable, Sendable { public var id: String, path: [String], count: Int, cover: String?; public init(id: String, path: [String], count: Int, cover: String?) { self.id = id; self.path = path; self.count = count; self.cover = cover }; public var name: String { path.last ?? "" } }
public struct Added: Codable, Sendable { public var album: String, path: [String], ids: [String], made: Bool }
public struct Trouble: LocalizedError { public var errorDescription: String?; public init(_ t: String) { errorDescription = t } }

// MARK: Photos

public final class ApplePhotos: PhotoLibrary, @unchecked Sendable {
    public let pretend = false
    public init() {}
    private let cache = PHCachingImageManager(); private var assets: [String: PHAsset] = [:]; private let lock = NSLock()
    public static var allowed: Bool { PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized }
    public static var refused: Bool { [.denied, .restricted, .limited].contains(PHPhotoLibrary.authorizationStatus(for: .readWrite)) }
    public static func ask() async -> Bool { await PHPhotoLibrary.requestAuthorization(for: .readWrite) == .authorized }

    public func photos(_ say: @escaping @Sendable (Double) -> Void) async -> [Photo] {
        await Task.detached(priority: .userInitiated) { [self] in
            let o = PHFetchOptions(); o.includeHiddenAssets = false; o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
            var selfies = Set<String>(), edited = Set<String>(), out: [Photo] = [], map: [String: PHAsset] = [:]
            PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumSelfPortraits, options: nil).enumerateObjects { c, _, _ in PHAsset.fetchAssets(in: c, options: nil).enumerateObjects { a, _, _ in selfies.insert(a.localIdentifier) } }
            let extra = PeopleNames.read(); edited = extra.edited
            let every = PHAsset.fetchAssets(with: o), total = Double(max(1, every.count)); say(0.1)
            every.enumerateObjects { a, n, _ in
                if n % 400 == 0 { say(0.1 + 0.9 * Double(n) / total) }
                guard let d = a.creationDate, a.mediaType == .image || a.mediaType == .video else { return }
                var p = Photo(id: a.localIdentifier, date: d); p.lat = a.location?.coordinate.latitude; p.lon = a.location?.coordinate.longitude; p.favorite = a.isFavorite
                p.screenshot = a.mediaSubtypes.contains(.photoScreenshot); p.video = a.mediaType == .video; p.selfie = selfies.contains(a.localIdentifier); p.width = a.pixelWidth; p.height = a.pixelHeight
                let u = String(a.localIdentifier.prefix(36)); p.edited = edited.contains(u); p.people = extra.people[u] ?? []; p.smile = extra.smile[u] ?? 0; if let f = extra.faces[u] { p.face = f.named; p.topFace = f.top; p.faceCount = f.count }
                out.append(p); map[p.id] = a
            }
            lock.withLock { assets = map }; return out
        }.value
    }
    private func asset(_ id: String) -> PHAsset? { lock.withLock { assets[id] } ?? PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject }
    public func picture(_ id: String, _ side: Int) async -> CGImage? {
        guard let a = asset(id) else { return nil }
        let o = PHImageRequestOptions(); o.isNetworkAccessAllowed = true; o.deliveryMode = .highQualityFormat; o.resizeMode = .fast; o.version = .current      // the person's own iCloud, when the photo isn't on this Mac
        let k = min(1, Double(side) / Double(max(a.pixelWidth, a.pixelHeight, 1))), size = CGSize(width: max(1, Double(a.pixelWidth) * k), height: max(1, Double(a.pixelHeight) * k)), once = Once()
        return await withCheckedContinuation { c in
            let r = cache.requestImage(for: a, targetSize: size, contentMode: .aspectFit, options: o) { im, _ in if once.first() { c.resume(returning: im?.cgImage(forProposedRect: nil, context: nil, hints: nil)) } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 45) { [cache] in if once.first() { cache.cancelImageRequest(r); c.resume(returning: nil) } }
        }
    }
    private func child(_ name: String, in f: PHCollectionList?, folder: Bool) -> PHCollection? {
        let l = f.map { PHCollection.fetchCollections(in: $0, options: nil) } ?? PHCollectionList.fetchTopLevelUserCollections(with: nil); var hit: PHCollection?
        l.enumerateObjects { c, _, stop in if c.localizedTitle == name, folder ? c is PHCollectionList : c is PHAssetCollection { hit = c; stop.pointee = true } }; return hit
    }
    private func find(_ path: [String]) -> PHAssetCollection? {
        var f: PHCollectionList?; for p in path.dropLast() { guard let n = child(p, in: f, folder: true) as? PHCollectionList else { return nil }; f = n }
        return child(path.last!, in: f, folder: false) as? PHAssetCollection
    }
    public func albumExists(_ path: [String]) async -> Bool { find(path) != nil }
    public func inAlbum(_ path: [String]) async -> Set<String> { var s = Set<String>(); if let a = find(path) { PHAsset.fetchAssets(in: a, options: nil).enumerateObjects { p, _, _ in s.insert(p.localIdentifier) } }; return s }
    public func albums() async -> [Shelf] {
        await Task.detached(priority: .userInitiated) {
            var out: [Shelf] = []; let o = PHFetchOptions(); o.sortDescriptors = [NSSortDescriptor(key: "isFavorite", ascending: false), NSSortDescriptor(key: "creationDate", ascending: false)]
            func go(_ l: PHFetchResult<PHCollection>, _ path: [String]) { l.enumerateObjects { c, _, _ in let p = path + [c.localizedTitle ?? "Untitled"]
                if let f = c as? PHCollectionList { go(PHCollection.fetchCollections(in: f, options: nil), p) } else if let a = c as? PHAssetCollection { let r = PHAsset.fetchAssets(in: a, options: o); out.append(Shelf(id: a.localIdentifier, path: p, count: r.count, cover: r.firstObject?.localIdentifier)) } } }
            go(PHCollectionList.fetchTopLevelUserCollections(with: nil), []); return out
        }.value
    }
    public func inside(_ album: String) async -> [String] {
        await Task.detached(priority: .userInitiated) { var l: [String] = []; if let a = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [album], options: nil).firstObject { PHAsset.fetchAssets(in: a, options: nil).enumerateObjects { p, _, _ in l.append(p.localIdentifier) } }; return l }.value
    }
    private func make(_ name: String, in f: PHCollectionList?, folder: Bool) async throws -> String {
        let id = Box("")
        try await PHPhotoLibrary.shared().performChanges {
            let (ph, new): (PHObjectPlaceholder, PHObjectPlaceholder)
            if folder { ph = PHCollectionListChangeRequest.creationRequestForCollectionList(withTitle: name).placeholderForCreatedCollectionList } else { ph = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: name).placeholderForCreatedAssetCollection }
            new = ph; id.value = new.localIdentifier
            if let f { PHCollectionListChangeRequest(for: f)?.addChildCollections([ph] as NSArray) }
        }
        return id.value
    }
    public func fill(_ plan: [(path: [String], ids: [String])], _ say: @escaping @Sendable (Double) -> Void) async throws -> (Filled, [Added]) {
        guard ApplePhotos.allowed else { throw Trouble("Photos access is off. Turn on full access in System Settings, then try again.") }
        var r = Filled(), log: [Added] = []; let total = max(1, plan.map(\.ids.count).reduce(0, +)); var done = 0
        for (path, ids) in plan {
            var f: PHCollectionList?
            for p in path.dropLast() {
                if let n = child(p, in: f, folder: true) as? PHCollectionList { f = n } else {
                    let id = try await make(p, in: f, folder: true); f = PHCollectionList.fetchCollectionLists(withLocalIdentifiers: [id], options: nil).firstObject
                    if f == nil { throw Trouble("Photos didn’t make the folder \(p). Nothing else was changed. It’s safe to try again.") }
                }
            }
            var album = child(path.last!, in: f, folder: false) as? PHAssetCollection; let new = album == nil
            if album == nil { let id = try await make(path.last!, in: f, folder: false); album = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject }
            guard let album else { throw Trouble("Photos didn’t make the album \(path.last!). It’s safe to try again.") }
            var have = Set<String>(); PHAsset.fetchAssets(in: album, options: nil).enumerateObjects { a, _, _ in have.insert(a.localIdentifier) }
            let want = ids.filter { !have.contains($0) }; var l: [PHAsset] = []; PHAsset.fetchAssets(withLocalIdentifiers: want, options: nil).enumerateObjects { a, _, _ in l.append(a) }; let add = l.sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
            if !add.isEmpty { try await PHPhotoLibrary.shared().performChanges { PHAssetCollectionChangeRequest(for: album)?.addAssets(add as NSArray) } }
            log.append(Added(album: album.localIdentifier, path: path, ids: add.map(\.localIdentifier), made: new)); r.albums += new ? 1 : 0; r.photos += add.count; r.already += ids.count - want.count; r.missing += want.count - add.count
            done += ids.count; say(Double(done) / Double(total))
        }
        return (r, log)
    }
    public func unfill(_ a: [Added]) async throws {
        for q in a { guard let c = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [q.album], options: nil).firstObject else { continue }
            let l = PHAsset.fetchAssets(withLocalIdentifiers: q.ids, options: nil); if l.count > 0 { try await PHPhotoLibrary.shared().performChanges { PHAssetCollectionChangeRequest(for: c)?.removeAssets(l) } } }
    }
    public func delete(_ ids: [String]) async throws -> Bool {
        var l: [PHAsset] = []; PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil).enumerateObjects { a, _, _ in if !a.isFavorite && a.canPerform(.delete) { l.append(a) } }
        guard !l.isEmpty else { return false }
        do { let del = l; try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(del as NSArray) }; return true }
        catch let e as PHPhotosError where e.code == .userCancelled { return false }
    }
}
final class Once: @unchecked Sendable { private let l = NSLock(); private var used = false; func first() -> Bool { l.withLock { if used { return false }; used = true; return true } } }
final class Box<T>: @unchecked Sendable { var value: T; init(_ v: T) { value = v } }

/// The names people gave faces in Photos. Apple has no official way to read them, so this looks in the library's own database, read-only.
/// If Apple changes it, the app simply works without names.
public enum PeopleNames {
    public static func read(_ path: String = NSHomeDirectory() + "/Pictures/Photos Library.photoslibrary/database/Photos.sqlite") -> (people: [String: [String]], smile: [String: Double], edited: Set<String>, faces: [String: (named: [String: Double], top: Double, count: Int)]) {
        var faces: [String: (named: [String: Double], top: Double, count: Int)] = [:]
        var people: [String: [String]] = [:], smile: [String: Double] = [:], edited = Set<String>(), db: OpaquePointer?
        guard sqlite3_open_v2("file:" + (path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path) + "?mode=ro", &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK, let db else { sqlite3_close(db); return (people, smile, edited, faces) }
        defer { sqlite3_close(db) }; sqlite3_busy_timeout(db, 3000)
        func rows(_ q: String, _ each: (OpaquePointer) -> Void) { var s: OpaquePointer?; guard sqlite3_prepare_v2(db, q, -1, &s, nil) == SQLITE_OK, let s else { return }; while sqlite3_step(s) == SQLITE_ROW { each(s) }; sqlite3_finalize(s) }
        func text(_ s: OpaquePointer, _ i: Int32) -> String { sqlite3_column_text(s, i).map { String(cString: $0) } ?? "" }
        func columns(_ t: String) -> Set<String> { var c = Set<String>(); rows("PRAGMA table_info(\(t))") { c.insert(text($0, 1)) }; return c }
        let f = columns("ZDETECTEDFACE"), person = f.contains("ZPERSONFORFACE") ? "ZPERSONFORFACE" : "ZPERSON", asset = f.contains("ZASSETFORFACE") ? "ZASSETFORFACE" : "ZASSET"
        guard f.contains(person), f.contains(asset), columns("ZPERSON").contains("ZFULLNAME"), columns("ZASSET").contains("ZUUID") else { return (people, smile, edited, faces) }
        rows("SELECT A.ZUUID, P.ZFULLNAME FROM ZDETECTEDFACE F JOIN ZASSET A ON A.Z_PK = F.\(asset) JOIN ZPERSON P ON P.Z_PK = F.\(person) WHERE P.ZFULLNAME IS NOT NULL AND P.ZFULLNAME != ''") { let u = text($0, 0), n = text($0, 1); if !(people[u] ?? []).contains(n) { people[u, default: []].append(n) } }
        if f.contains("ZHASSMILE") { rows("SELECT A.ZUUID, AVG(F.ZHASSMILE = 1) FROM ZDETECTEDFACE F JOIN ZASSET A ON A.Z_PK = F.\(asset) GROUP BY A.Z_PK") { smile[text($0, 0)] = sqlite3_column_double($0, 1) } }
        if columns("ZASSET").contains("ZADJUSTMENTSSTATE") { rows("SELECT ZUUID FROM ZASSET WHERE ZADJUSTMENTSSTATE > 0") { edited.insert(text($0, 0)) } }
        if f.contains("ZSIZE") { rows("SELECT A.ZUUID, F.ZSIZE, P.ZFULLNAME FROM ZDETECTEDFACE F JOIN ZASSET A ON A.Z_PK = F.\(asset) LEFT JOIN ZPERSON P ON P.Z_PK = F.\(person)") { let u = text($0, 0), z = sqlite3_column_double($0, 1), n = text($0, 2); var q = faces[u] ?? ([:], 0, 0); q.top = max(q.top, z); q.count += 1; if !n.isEmpty { q.named[n] = max(q.named[n] ?? 0, z) }; faces[u] = q } }
        return (people, smile, edited, faces)
    }
}
