import AppKit
import SwiftUI

/// The little bird. Drawn from a few simple shapes in a 46 by 36 box, facing left, y going up.
enum Bird {
    static let box = CGSize(width: 46, height: 36)
    static let coral = NSColor(srgbRed: 0.95, green: 0.47, blue: 0.33, alpha: 1), cream = NSColor(srgbRed: 1, green: 0.93, blue: 0.84, alpha: 1)
    static let deep = NSColor(srgbRed: 0.80, green: 0.33, blue: 0.22, alpha: 1), gold = NSColor(srgbRed: 0.98, green: 0.74, blue: 0.25, alpha: 1), night = NSColor(srgbRed: 0.13, green: 0.16, blue: 0.18, alpha: 1)
    private static func path(_ f: (CGMutablePath) -> Void) -> CGPath { let p = CGMutablePath(); f(p); return p }

    static let tail = path { p in p.move(to: .init(x: 30, y: 17)); p.addLine(to: .init(x: 45, y: 25)); p.addQuadCurve(to: .init(x: 42, y: 18), control: .init(x: 42, y: 21)); p.addQuadCurve(to: .init(x: 43, y: 12), control: .init(x: 41, y: 15)); p.addLine(to: .init(x: 30, y: 9)); p.closeSubpath() }
    static let body = path { p in p.addEllipse(in: .init(x: 9, y: 3, width: 27, height: 20)); p.addEllipse(in: .init(x: 5, y: 12, width: 19, height: 19)) }
    static let tuft = path { p in p.move(to: .init(x: 13, y: 29)); p.addQuadCurve(to: .init(x: 19, y: 36), control: .init(x: 13, y: 34)); p.addQuadCurve(to: .init(x: 18, y: 29), control: .init(x: 19, y: 32)); p.closeSubpath() }
    static let belly = path { $0.addEllipse(in: .init(x: 9.5, y: 4, width: 17, height: 13)) }
    static let beak = path { p in p.move(to: .init(x: 7, y: 25)); p.addQuadCurve(to: .init(x: -1.5, y: 21), control: .init(x: 2, y: 24.5)); p.addLine(to: .init(x: 6.5, y: 18.5)); p.closeSubpath() }
    static let eye = path { $0.addEllipse(in: .init(x: 9.8, y: 21.6, width: 4.4, height: 4.4)) }
    static let shine = path { $0.addEllipse(in: .init(x: 10.6, y: 23.8, width: 1.5, height: 1.5)) }
    static let wing = path { p in p.move(to: .init(x: 18, y: 18)); p.addCurve(to: .init(x: 38, y: 19), control1: .init(x: 23, y: 24), control2: .init(x: 33, y: 24)); p.addCurve(to: .init(x: 18, y: 10), control1: .init(x: 33, y: 11), control2: .init(x: 24, y: 6)); p.closeSubpath() }
    static let parts: [(CGPath, NSColor)] = [(tail, deep), (tuft, deep), (body, coral), (belly, cream), (beak, gold), (eye, night), (shine, .white), (wing, deep)]

    static func draw(in g: CGContext, _ r: CGRect) {
        g.saveGState(); let k = min(r.width / box.width, r.height / box.height)
        g.translateBy(x: r.midX - box.width * k / 2, y: r.midY - box.height * k / 2); g.scaleBy(x: k, y: k)
        for (p, c) in parts { g.addPath(p); g.setFillColor(c.cgColor); g.fillPath() }
        g.restoreGState()
    }
    /// One-color outline for the menu bar, which turns white or black by itself.
    static let menuIcon: NSImage = {
        let i = NSImage(size: .init(width: 22, height: 17), flipped: false) { r in
            guard let g = NSGraphicsContext.current?.cgContext else { return false }
            let k = r.height / box.height; g.scaleBy(x: k, y: k)
            for p in [tail, tuft, body, beak] { g.addPath(p); g.setFillColor(.black); g.fillPath() }
            g.setBlendMode(.clear); g.addPath(eye); g.fillPath(); g.addPath(wing); g.setLineWidth(2.2); g.strokePath(); return true
        }
        i.isTemplate = true; i.accessibilityDescription = "Freebird"; return i
    }()
    static func iconset(_ dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for (pt, s) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
            let n = CGFloat(pt * s)
            guard let g = CGContext(data: nil, width: Int(n), height: Int(n), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
            let b = CGRect(x: n * 0.1, y: n * 0.1, width: n * 0.8, height: n * 0.8)
            g.addPath(CGPath(roundedRect: b, cornerWidth: n * 0.18, cornerHeight: n * 0.18, transform: nil)); g.clip()
            let sky = CGGradient(colorsSpace: nil, colors: [NSColor(srgbRed: 0.45, green: 0.80, blue: 0.90, alpha: 1).cgColor, NSColor(srgbRed: 0.12, green: 0.48, blue: 0.56, alpha: 1).cgColor] as CFArray, locations: [0, 1])!
            g.drawLinearGradient(sky, start: .init(x: 0, y: n), end: .init(x: 0, y: 0), options: [])
            g.setFillColor(CGColor(gray: 1, alpha: 0.35)); for (x, y, w) in [(0.16, 0.66, 0.24), (0.62, 0.22, 0.26)] { g.addPath(CGPath(roundedRect: .init(x: n * x, y: n * y, width: n * w, height: n * 0.07), cornerWidth: n * 0.035, cornerHeight: n * 0.035, transform: nil)) }; g.fillPath()
            draw(in: g, b.insetBy(dx: n * 0.12, dy: n * 0.12))
            if let i = g.makeImage() { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/icon_\(pt)x\(pt)\(s == 2 ? "@2x" : "").png")) }
        }
    }
}

struct BirdView: View {
    var body: some View { Canvas { c, s in c.withCGContext { g in g.translateBy(x: 0, y: s.height); g.scaleBy(x: 1, y: -1); Bird.draw(in: g, CGRect(origin: .zero, size: s)) } }.accessibilityHidden(true) }
}

/// The bird that travels with the pointer: flaps on the way, hops when it presses, cheers when it is done.
@MainActor
final class BirdLayer: CALayer {
    private let inner = CALayer(), wing = CAShapeLayer()
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { nil }
    override init() {
        super.init()
        let k = NSScreen.screens.map(\.backingScaleFactor).max() ?? 2
        bounds = CGRect(origin: .zero, size: Bird.box); anchorPoint = .init(x: 0.5, y: 0); inner.frame = bounds; addSublayer(inner)
        for (p, c) in Bird.parts.dropLast() { let l = CAShapeLayer(); l.path = p; l.fillColor = c.cgColor; l.contentsScale = k * 1.3; inner.addSublayer(l) }
        wing.frame = bounds; wing.path = Bird.wing; wing.fillColor = Bird.deep.cgColor; wing.contentsScale = k * 1.3; transform = CATransform3DMakeScale(1.25, 1.25, 1)
        wing.anchorPoint = .init(x: 19 / Bird.box.width, y: 16 / Bird.box.height); wing.position = .init(x: 19, y: 16); inner.addSublayer(wing)
        shadowOpacity = 0.25; shadowRadius = 4; shadowOffset = .init(width: 0, height: -2)
    }
    func fly(_ seconds: Double, right: Bool) {
        CATransaction.begin(); CATransaction.setDisableActions(true); inner.transform = right ? CATransform3DMakeScale(-1, 1, 1) : CATransform3DIdentity; CATransaction.commit()
        let a = CABasicAnimation(keyPath: "transform.rotation.z"); a.fromValue = 0.75; a.toValue = -0.45; a.duration = 0.085; a.autoreverses = true; a.repeatDuration = seconds + 0.12; wing.add(a, forKey: "flap")
    }
    func hop() { let a = CAKeyframeAnimation(keyPath: "transform.translation.y"); a.values = [0, 9, 0, 3, 0]; a.keyTimes = [0, 0.35, 0.65, 0.82, 1]; a.duration = 0.38; add(a, forKey: "hop") }
    func cheer() { fly(0.7, right: false); let a = CAKeyframeAnimation(keyPath: "transform.translation.y"); a.values = [0, 22, 0, 14, 0]; a.duration = 0.75; add(a, forKey: "hop"); let r = CAKeyframeAnimation(keyPath: "transform.rotation.z"); r.values = [0, 0.3, -0.3, 0.2, 0]; r.duration = 0.75; add(r, forKey: "wiggle") }
}
