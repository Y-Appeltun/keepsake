// Measures a picture with the Vision models that come with macOS. Nothing is downloaded and nothing is sent anywhere.
import Foundation
import Vision
import CoreGraphics

public enum Look {
    /// Words that make a picture an ID, a medical or bank paper, or a password. Only whether one was found is kept.
    static let privatePaper = try! NSRegularExpression(pattern: #"passport|driver'?s? licen[sc]e|date of birth|social security|permanent resident|birth certificate|medical record|diagnosis|prescription|member id|policy (?:no|number)|cardholder|valid thru|(?:\d{4}[ -]){3}\d{4}|routing number|account (?:no|number)|password|passcode|recovery (?:key|code)|verification code"#, options: .caseInsensitive)

    /// The words in a picture, or nil if they can't be read. macOS's reader sometimes fails when several pictures come at once, so it's one at a time, with more tries.
    private static let one = NSLock()
    #if TESTING
    nonisolated(unsafe) static var broken = false
    #endif
    static func words(_ g: CGImage) -> String? {
        #if TESTING
        if broken { return nil }
        #endif
        one.lock(); defer { one.unlock() }
        for (k, level) in [VNRequestTextRecognitionLevel.accurate, .accurate, .fast].enumerated() {
            if k > 0 { Thread.sleep(forTimeInterval: 0.2) }
            let r = VNRecognizeTextRequest(); r.recognitionLevel = level
            if (try? VNImageRequestHandler(cgImage: g).perform([r])) != nil { return (r.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ") }
        }
        return nil
    }
    public static func at(_ g: CGImage) -> Seen? {
        let fp = VNGenerateImageFeaturePrintRequest(), cl = VNClassifyImageRequest(), fq = VNDetectFaceCaptureQualityRequest(), an = VNRecognizeAnimalsRequest(), tx = VNDetectTextRectanglesRequest()
        fp.revision = VNGenerateImageFeaturePrintRequestRevision2                       // the numbers the app was tested with
        var all: [VNRequest] = [fp, cl, fq, an, tx]
        let ae = (NSClassFromString("VNCalculateImageAestheticsScoresRequest") as? VNImageBasedRequest.Type)?.init()      // macOS 15 and later
        if let ae { all.append(ae) }
        let h = VNImageRequestHandler(cgImage: g)
        do { try h.perform(all) } catch { return nil }
        guard let p = fp.results?.first as? VNFeaturePrintObservation, p.elementType == .float else { return nil }
        var s = Seen(print: p.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }, labels: [:])
        for c in cl.results ?? [] where c.confidence > 0.05 { s.labels[c.identifier] = c.confidence }
        for f in fq.results ?? [] { s.faces += 1; s.bestFace = max(s.bestFace, f.faceCaptureQuality ?? 0); s.bigFace = max(s.bigFace, Float(f.boundingBox.width * f.boundingBox.height)) }
        if let a = ae?.results?.first as NSObject? { s.beauty = (a.value(forKey: "overallScore") as? Float) ?? 0; s.utility = (a.value(forKey: "isUtility") as? Bool) ?? false }
        s.pets = an.results?.count ?? 0; s.textLines = tx.results?.count ?? 0
        if s.textLines >= 3 {
            guard let t = words(g) else { return nil }          // without its words nobody knows if it's private, so it isn't used at all. It's offered again later.
            s.read = true; s.secret = privatePaper.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) != nil
        }
        return s
    }
}
public func distance(_ a: [Float], _ b: [Float]) -> Float { var s: Float = 0; for i in 0..<min(a.count, b.count) { let d = a[i] - b[i]; s += d * d }; return s.squareRoot() }
