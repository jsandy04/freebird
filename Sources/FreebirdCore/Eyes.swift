import AppKit
import Vision

/// Seeing. Most screens are read by the names of their buttons, which is quick and exact. Some have no names: a map, a chart, a game, a row of little icons.
/// This is the part that works from a picture. It all happens on this Mac, and nothing here clicks anything.
public enum Eyes {
    /// The longest side of a picture, in dots. Any bigger and it gets shrunk on the way to the AI, and then every spot it names is off.
    static let widest: CGFloat = 1600

    // MARK: A spot, the way the AI says it

    /// "412,300 the funnel" or, for dragging, "412,300 > 500,300 the white knight". The words say what it believes is there, so the lock has something to go by.
    public struct Place: Equatable, Sendable { public let at: CGPoint, to: CGPoint?, name: String; public init(at: CGPoint, to: CGPoint?, name: String) { self.at = at; self.to = to; self.name = name } }
    public static func place(_ s: String) -> Place? {
        let n = #"\(?\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*\)?"#
        guard let r = try? NSRegularExpression(pattern: "^\\s*" + n + "(?:\\s*(?:>|->|→|to)\\s*" + n + ")?(.*)$", options: [.dotMatchesLineSeparators]), let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        func part(_ i: Int) -> String? { Range(m.range(at: i), in: s).map { String(s[$0]) } }
        func point(_ i: Int) -> CGPoint? { guard let x = part(i).flatMap(Double.init), let y = part(i + 1).flatMap(Double.init) else { return nil }; return CGPoint(x: x, y: y) }
        guard let at = point(1) else { return nil }
        return Place(at: at, to: point(3), name: String((part(5) ?? "").trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",:;-()\"'"))).prefix(120)))
    }

    // MARK: Reading the words in a picture

    public struct Word: Sendable { public let text: String, box: CGRect }
    /// Every line of words in a picture and where it is, in the picture's own dots from the top left.
    public static func read(_ i: CGImage) -> [Word] {
        let r = VNRecognizeTextRequest(); r.recognitionLevel = .accurate; r.usesLanguageCorrection = false; r.minimumTextHeight = 0
        try? VNImageRequestHandler(cgImage: i).perform([r])
        let w = CGFloat(i.width), h = CGFloat(i.height)
        return (r.results ?? []).compactMap { o in
            guard let t = o.topCandidates(1).first, t.confidence > 0.25 else { return nil }; let b = o.boundingBox
            return Word(text: t.string, box: CGRect(x: b.minX * w, y: (1 - b.maxY) * h, width: b.width * w, height: b.height * h))
        }
    }
    /// The words on whatever is at this spot. A button is bigger than the words painted on it, so there's room around them.
    public static func words(at p: CGPoint, in all: [Word], room: CGSize) -> [String] {
        all.filter { $0.box.insetBy(dx: -room.width, dy: -room.height).contains(p) }.sorted { abs($0.box.midX - p.x) + abs($0.box.midY - p.y) < abs($1.box.midX - p.x) + abs($1.box.midY - p.y) }.map(\.text)
    }

    /// Whether a spot and some words are on the same painted button: the same color all the way across. Wide buttons have their words far from the edge.
    static func sameSurface(_ i: CGImage, from p: CGPoint, to b: CGRect) -> Bool {
        let y = Int(p.y), a = Int(min(p.x, b.maxX)), z = Int(max(p.x, b.minX)); guard p.x < b.minX || p.x > b.maxX, y >= 0, y < i.height, a >= 0, z <= i.width, z - a > 2, let c = i.cropping(to: CGRect(x: a, y: y, width: z - a, height: 1)), let t = trace(c, w: z - a, h: 1) else { return false }
        let at = (p.x < b.minX ? 0 : t.w - 1) * 4, me = (Int(t.dots[at]), Int(t.dots[at + 1]), Int(t.dots[at + 2]))
        if min(me.0, me.1, me.2) > 236 { return false }       // plain white is the page, not a button
        var off = 0; for x in 0..<t.w { if abs(Int(t.dots[x * 4]) - me.0) > 24 || abs(Int(t.dots[x * 4 + 1]) - me.1) > 24 || abs(Int(t.dots[x * 4 + 2]) - me.2) > 24 { off += 1 } }
        return Double(off) / Double(t.w) < 0.03
    }

    // MARK: Before and after

    /// A picture boiled down to little squares, just enough to tell whether something changed.
    public struct Trace: Sendable { let w: Int, h: Int, dots: [UInt8] }
    static func trace(_ i: CGImage, w: Int, h: Int) -> Trace? {
        guard w > 0, h > 0 else { return nil }; var d = [UInt8](repeating: 0, count: w * h * 4)
        let ok = d.withUnsafeMutableBytes { b -> Bool in
            guard let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            c.interpolationQuality = .medium; c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)); return true
        }
        return ok ? Trace(w: w, h: h, dots: d) : nil
    }
    /// Which little squares are different, as a share of them all, and how many of them are close to a spot (given in squares).
    static func compare(_ a: Trace, _ b: Trace, by much: Int, near: CGPoint? = nil, within: CGFloat = 0) -> (share: Double, count: Int, near: Int) {
        guard a.w == b.w, a.h == b.h else { return (1, a.w * a.h, 1) }
        var n = 0, close = 0
        for y in 0..<a.h { for x in 0..<a.w {
            let i = (y * a.w + x) * 4
            guard abs(Int(a.dots[i]) - Int(b.dots[i])) > much || abs(Int(a.dots[i + 1]) - Int(b.dots[i + 1])) > much || abs(Int(a.dots[i + 2]) - Int(b.dots[i + 2])) > much else { continue }
            n += 1; if let near, abs(CGFloat(x) + 0.5 - near.x) <= within, abs(CGFloat(y) + 0.5 - near.y) <= within { close += 1 }
        } }
        return (Double(n) / Double(max(1, a.w * a.h)), n, close)
    }
    /// Whether anything happened. A blinking cursor somewhere else doesn't count, and a small tick right where it clicked does.
    static func happened(_ a: Trace, _ b: Trace, near: CGPoint?) -> Bool { let c = compare(a, b, by: 14, near: near, within: 8); return c.near >= 2 || c.count >= 8 }
    /// The same for two whole pictures, with the spot in their dots.
    public static func changed(_ a: CGImage, _ b: CGImage, near: CGPoint?) -> Bool {
        guard let x = trace(a, w: a.width / 6, h: a.height / 6), let y = trace(b, w: b.width / 6, h: b.height / 6) else { return true }
        return happened(x, y, near: near.map { CGPoint(x: $0.x / 6, y: $0.y / 6) })
    }
    /// Whether a spot still looks the way it did when the AI chose it. A dot or a glow on it is fine. Something else in its place isn't.
    public static func same(_ a: CGImage, _ b: CGImage) -> Bool {
        guard let x = trace(a, w: 24, h: 24), let y = trace(b, w: 24, h: 24) else { return false }
        if compare(x, y, by: 40).share >= 0.4 { return false }
        // A list that moved by one row is still mostly white. So go by what was drawn there: the letters or the picture have to be where they were.
        func color(_ i: Int) -> (Int, Int, Int) { (Int(x.dots[i * 4]), Int(x.dots[i * 4 + 1]), Int(x.dots[i * 4 + 2])) }
        var tally: [Int: (n: Int, i: Int)] = [:]; for i in 0..<(x.w * x.h) { let c = color(i), k = (c.0 / 24) << 16 | (c.1 / 24) << 8 | c.2 / 24; tally[k] = ((tally[k]?.n ?? 0) + 1, tally[k]?.i ?? i) }
        guard let back = tally.values.max(by: { $0.n < $1.n }).map({ color($0.i) }) else { return true }
        var ink = 0, gone = 0
        for i in 0..<(x.w * x.h) {
            let c = color(i); guard abs(c.0 - back.0) > 40 || abs(c.1 - back.1) > 40 || abs(c.2 - back.2) > 40 else { continue }
            ink += 1; let j = i * 4; if abs(c.0 - Int(y.dots[j])) > 40 || abs(c.1 - Int(y.dots[j + 1])) > 40 || abs(c.2 - Int(y.dots[j + 2])) > 40 { gone += 1 }
        }
        return ink < 12 || Double(gone) / Double(ink) < 0.45
    }

    // MARK: Drawing

    /// One part of a picture at the size asked for, with little numbers beside the buttons that have no names. Boxes are in the finished picture's dots, from the top left.
    static func draw(_ i: CGImage, part: CGRect, w: Int, h: Int, numbers: [(Int, CGRect)]) -> CGImage? {
        guard let cut = i.cropping(to: part), let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.interpolationQuality = .high; c.draw(cut, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard !numbers.isEmpty else { return c.makeImage() }
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false); defer { NSGraphicsContext.restoreGraphicsState() }
        for (n, b) in numbers {
            let t = NSAttributedString(string: "\(n)", attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .bold), .foregroundColor: NSColor.white]), z = t.size()
            // Just above it and to the left, so the number never covers what it's for.
            let tag = CGRect(x: max(0, b.minX - z.width - 2), y: min(CGFloat(h) - b.minY - 2, CGFloat(h) - z.height), width: z.width + 6, height: z.height)
            NSColor(srgbRed: 0.76, green: 0.07, blue: 0.42, alpha: 1).setFill(); NSBezierPath(roundedRect: tag, xRadius: 3, yRadius: 3).fill(); t.draw(at: CGPoint(x: tag.minX + 3, y: tag.minY))
            NSColor(srgbRed: 0.76, green: 0.07, blue: 0.42, alpha: 0.9).setStroke(); let o = NSBezierPath(rect: CGRect(x: b.minX, y: CGFloat(h) - b.maxY, width: b.width, height: b.height)); o.lineWidth = 1; o.stroke()
        }
        return c.makeImage()
    }
}
