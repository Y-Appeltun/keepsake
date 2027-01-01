// The part that learns one person's taste: logistic regression on Apple's picture numbers plus plain facts. It runs in about a second and never leaves the Mac.
import Foundation
import Accelerate

/// How to put a library's numbers on one scale. Worked out from a random sample of the library, no answers needed.
public struct Scale: Codable, Sendable {
    public var mean: [Float], mul: [Float]
    public static let facts = 23
    public init(_ rows: [[Float]]) {
        let d = rows.first?.count ?? 0; var m = [Float](repeating: 0, count: d), s = m
        for r in rows { vDSP_vadd(m, 1, r, 1, &m, 1, vDSP_Length(d)) }
        var n = Float(max(1, rows.count)); vDSP_vsdiv(m, 1, &n, &m, 1, vDSP_Length(d))
        for r in rows { for j in 0..<d { let q = r[j] - m[j]; s[j] += q * q } }
        mean = m; let split = 2 * Scale.facts
        mul = (0..<d).map { j in j < split ? 1 / max(0.05, (s[j] / n).squareRoot()) : 0.1676 }          // the picture numbers keep their own relative sizes
    }
    public func apply(_ r: [Float]) -> [Float] { var o = r; vDSP_vsub(mean, 1, r, 1, &o, 1, vDSP_Length(r.count)); vDSP_vmul(o, 1, mul, 1, &o, 1, vDSP_Length(r.count)); return o }
}

public struct Taste: Codable, Sendable {
    public var w: [Float], b: Float, bar: Float, spread: Float
    public func score(_ x: [Float]) -> Float { var r: Float = 0; vDSP_dotpr(x, 1, w, 1, &r, vDSP_Length(w.count)); return r + b }
}

public enum Learner {
    /// The same maths as scikit-learn's LogisticRegression(C=0.03): accelerated gradient steps on a convex problem, so there is one answer.
    public static func fit(_ X: [[Float]], _ y: [Bool], _ weight: [Float], C: Float = 0.03, steps: Int = 400) -> (w: [Float], b: Float) {
        let n = X.count, d = X.first?.count ?? 0; guard n > 0 else { return ([], 0) }
        let flat = X.flatMap { $0 }, t = y.map { $0 ? Float(1) : 0 }, N = Int32(n), D = Int32(d)
        func mul(_ v: [Float], _ out: inout [Float]) { cblas_sgemv(CblasRowMajor, CblasNoTrans, N, D, 1, flat, D, v, 1, 0, &out, 1) }
        func back(_ v: [Float], _ out: inout [Float]) { cblas_sgemv(CblasRowMajor, CblasTrans, N, D, 1, flat, D, v, 1, 0, &out, 1) }
        var v = [Float](repeating: 1 / Float(d).squareRoot(), count: d), u = [Float](repeating: 0, count: n), top: Float = 1          // the largest curvature sets a safe step
        for _ in 0..<30 { mul(v, &u); back(u, &v); top = max(1e-6, cblas_snrm2(D, v, 1)); cblas_sscal(D, 1 / top, v.withUnsafeMutableBufferPointer { $0.baseAddress! }, 1) }
        let wm = weight.max() ?? 1, step = 1 / (1 + C * wm * 0.25 * (top * 1.1 + Float(n)))
        var w = [Float](repeating: 0, count: d), b: Float = 0, pw = w, pb = b, zw = w, zb = b, k: Float = 1, g = w, e = u
        for _ in 0..<steps {
            mul(zw, &u); for i in 0..<n { e[i] = C * weight[i] * (1 / (1 + expf(-(u[i] + zb))) - t[i]) }
            back(e, &g); pw = w; pb = b
            for j in 0..<d { w[j] = zw[j] - step * (g[j] + zw[j]) }
            b = zb - step * e.reduce(0, +)
            let k2 = (1 + (1 + 4 * k * k).squareRoot()) / 2, m = (k - 1) / k2; k = k2
            for j in 0..<d { zw[j] = w[j] + m * (w[j] - pw[j]) }
            zb = b + m * (b - pb)
        }
        return (w, b)
    }
    /// How many of the library's photos this person says yes to. Ten average answers keep a small sample from swinging it.
    public static func rate(_ a: [Answer]) -> Float { let r = a.filter { $0.source != "favorite" }; return (Float(r.filter(\.yes).count) + 3.3) / Float(r.count + 10) }

    public static func learn(_ a: [Answer], _ scale: Scale, _ library: [[Float]]) -> Taste {
        let m = fit(a.map { scale.apply($0.x) }, a.map(\.yes), a.map(\.weight)); var t = Taste(w: m.w, b: m.b, bar: 0, spread: 1)
        let s = library.map { t.score(scale.apply($0)) }.sorted(); guard s.count > 4 else { return t }
        t.bar = s[min(s.count - 1, max(0, Int((1 - rate(a)) * Float(s.count))))]
        let mean = s.reduce(0, +) / Float(s.count); t.spread = max(1e-4, (s.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Float(s.count)).squareRoot()); return t
    }
    /// Is the new version at least as good? Both are asked about answers neither has seen, in five parts split by month.
    public static func compare(old: [Answer], new: [Answer], _ scale: Scale, _ library: [[Float]]) -> (old: Double, new: Double, n: Int) {
        let real = new.filter { $0.source != "favorite" }, months = Array(Set(real.map(\.month))).sorted(); guard months.count >= 2 else { return (0, 0, 0) }
        let part = Dictionary(uniqueKeysWithValues: months.enumerated().map { ($1, $0 % 5) }); var ok = [0, 0], n = 0; let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: min(5, months.count)) { f in
            let held = real.filter { part[$0.month] == f }, ids = Set(held.map(\.id)); guard !held.isEmpty else { return }
            let r = [old, new].map { set -> Int in let t = learn(set.filter { !ids.contains($0.id) && part[$0.month] != f }, scale, library); return held.filter { (t.score(scale.apply($0.x)) >= t.bar) == $0.yes }.count }
            lock.lock(); ok[0] += r[0]; ok[1] += r[1]; n += held.count; lock.unlock()
        }
        return (100 * Double(ok[0]) / Double(max(1, n)), 100 * Double(ok[1]) / Double(max(1, n)), n)
    }
}
