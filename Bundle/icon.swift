// Draws the app icon: a small pile of photos, with the green circle the review page uses. icon FOLDER.iconset
import AppKit
let out = CommandLine.arguments[1]; try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func draw(_ n: Int) -> Data {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: n, pixelsHigh: n, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r); let c = NSGraphicsContext.current!.cgContext; c.scaleBy(x: CGFloat(n) / 1024, y: CGFloat(n) / 1024)
    func rgb(_ h: UInt32, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a) }
    func box(_ x: CGRect, _ k: CGFloat, _ h: UInt32) { c.setFillColor(rgb(h)); c.addPath(CGPath(roundedRect: x, cornerWidth: k, cornerHeight: k, transform: nil)); c.fillPath() }
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(0, 0.3)); box(CGRect(x: 100, y: 100, width: 824, height: 824), 186, 0x0e5a38); c.restoreGState()
    func photo(_ turn: CGFloat, _ sky: UInt32, _ front: Bool) {
        c.saveGState(); c.translateBy(x: 500, y: 520); c.rotate(by: turn); c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -8), blur: 22, color: rgb(0, 0.28)); box(CGRect(x: -250, y: -205, width: 500, height: 410), 44, 0xffffff); c.restoreGState()
        let p = CGRect(x: -222, y: -177, width: 444, height: 354); c.addPath(CGPath(roundedRect: p, cornerWidth: 24, cornerHeight: 24, transform: nil)); c.clip(); c.setFillColor(rgb(sky)); c.fill(p)
        if front { c.setFillColor(rgb(0xffd766)); c.fillEllipse(in: CGRect(x: -165, y: 30, width: 96, height: 96))
            for (h, a, b, t) in [(0x4f9d6b as UInt32, -300, 120, 50), (0x2f7d4f, -60, 330, 95)] as [(UInt32, CGFloat, CGFloat, CGFloat)] { c.setFillColor(rgb(h)); c.move(to: CGPoint(x: a, y: -180)); c.addQuadCurve(to: CGPoint(x: b, y: -180), control: CGPoint(x: (a + b) / 2, y: t * 2)); c.fillPath() } }
        c.restoreGState()
    }
    photo(0.24, 0xf3b6a0, false); photo(0.1, 0xf7dc9a, false); photo(-0.06, 0xa9dcf2, true)
    c.setFillColor(rgb(0xffffff)); c.fillEllipse(in: CGRect(x: 606, y: 196, width: 236, height: 236)); c.setFillColor(rgb(0x17803a)); c.fillEllipse(in: CGRect(x: 628, y: 218, width: 192, height: 192))
    c.setStrokeColor(rgb(0xffffff)); c.setLineWidth(26); c.setLineCap(.round); c.setLineJoin(.round); c.move(to: CGPoint(x: 678, y: 312)); c.addLine(to: CGPoint(x: 711, y: 278)); c.addLine(to: CGPoint(x: 772, y: 350)); c.strokePath()
    return r.representation(using: .png, properties: [:])!
}
for s in [16, 32, 128, 256, 512] { try! draw(s).write(to: URL(fileURLWithPath: "\(out)/icon_\(s)x\(s).png")); try! draw(s * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(s)x\(s)@2x.png")) }
