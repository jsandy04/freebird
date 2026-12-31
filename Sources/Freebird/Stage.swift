import AppKit

/// What she watches while it works: a soft edge around the screen, and a pointer that goes to each thing
/// before it is pressed, circles it, and says in plain words what it is doing. Clicks pass straight through.
@MainActor
final class Stage {
    @MainActor private final class Sheet {
        let window: NSWindow, edge = CAShapeLayer(), ring = CAShapeLayer(), pointer = CALayer(), arrow = CAShapeLayer(), tag = CALayer(), words = CATextLayer(), bird = BirdLayer()
        let screen: NSScreen
        init(_ s: NSScreen) {
            screen = s
            window = NSWindow(contentRect: s.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isOpaque = false; window.backgroundColor = .clear; window.ignoresMouseEvents = true; window.hasShadow = false
            window.level = .statusBar; window.isReleasedWhenClosed = false
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            let v = NSView(frame: NSRect(origin: .zero, size: s.frame.size)); v.wantsLayer = true; window.contentView = v
            let k = s.backingScaleFactor
            edge.frame = v.bounds; edge.fillColor = nil; edge.lineWidth = 7
            edge.path = CGPath(roundedRect: v.bounds.insetBy(dx: 3, dy: 3), cornerWidth: 14, cornerHeight: 14, transform: nil)
            edge.shadowRadius = 14; edge.shadowOpacity = 0.9; edge.shadowOffset = .zero
            ring.lineWidth = 4; ring.opacity = 0; ring.frame = v.bounds
            // The pointer: an arrow with its tip at the layer's origin, and a tag below it.
            let p = CGMutablePath(); p.move(to: .init(x: 0, y: 0)); for (x, y) in [(0.0, -34.0), (8.5, -26.5), (14, -39), (20.5, -36), (15, -23.8), (25.5, -23.8)] { p.addLine(to: .init(x: x, y: y)) }; p.closeSubpath()
            arrow.path = p; arrow.strokeColor = .white; arrow.lineWidth = 2.5; arrow.lineJoin = .round; arrow.contentsScale = k; ring.contentsScale = k
            arrow.shadowOpacity = 0.35; arrow.shadowRadius = 5; arrow.shadowOffset = .init(width: 0, height: -2)
            tag.cornerRadius = 12; tag.shadowOpacity = 0.25; tag.shadowRadius = 6; tag.shadowOffset = .init(width: 0, height: -2)
            words.fontSize = 17; words.font = NSFont.systemFont(ofSize: 17, weight: .semibold); words.foregroundColor = .white; words.contentsScale = k; words.truncationMode = .end
            tag.addSublayer(words); pointer.addSublayer(tag); pointer.addSublayer(bird); pointer.addSublayer(arrow); pointer.opacity = 0
            [edge, ring, pointer].forEach { v.layer?.addSublayer($0) }
        }
    }
    private var sheets: [Sheet] = []
    private var color = NSColor.clear, at: CGPoint?, quietUntil = Date.distantPast
    private var still: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    var isOn: Bool { !sheets.isEmpty && !leaving }
    private var leaving = false
    /// nil takes everything off the screen.
    func show(_ c: NSColor?, edge: Bool = true) {
        defer { sheets.forEach { $0.edge.isHidden = !edge } }     // working beside her: just the pointer
        leaving = false
        guard let c else { sheets.forEach { $0.window.orderOut(nil) }; sheets = []; at = nil; color = .clear; return }
        guard c != color || sheets.isEmpty else { return }
        color = c
        if sheets.isEmpty || sheets.map(\.screen.frame) != NSScreen.screens.map(\.frame) {
            sheets.forEach { $0.window.orderOut(nil) }
            sheets = NSScreen.screens.map(Sheet.init); sheets.forEach { $0.window.orderFrontRegardless() }
        }
        for s in sheets {
            s.edge.strokeColor = c.cgColor; s.edge.shadowColor = c.cgColor; s.ring.strokeColor = c.cgColor; s.ring.fillColor = c.withAlphaComponent(0.14).cgColor
            s.arrow.fillColor = c.cgColor; s.tag.backgroundColor = c.cgColor
            if !still, s.edge.animation(forKey: "breathe") == nil {
                let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 0.95; a.toValue = 0.5; a.duration = 1.4; a.autoreverses = true; a.repeatCount = .infinity
                a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut); s.edge.add(a, forKey: "breathe")
            }
        }
    }

    /// Moves the pointer to a place (Cocoa screen coordinates), circles it, then returns. `home` is where it starts out from.
    func go(to rect: CGRect?, saying title: String, from home: CGPoint, quick: Bool) async {
        guard !sheets.isEmpty else { return }
        // Let a chat bubble be read before a label takes its place, but never hold the work up for long.
        let left = min(0.3, quietUntil.timeIntervalSinceNow); if left > 0, !quick { try? await Task.sleep(for: .seconds(left)) }
        guard !sheets.isEmpty else { return }
        let start = at ?? home
        let small = rect.map { $0.width < 700 && $0.height < 300 } ?? false
        var end = start
        if let r = rect { end = small ? CGPoint(x: r.midX + min(r.width * 0.18, 26), y: r.midY - min(r.height * 0.12, 8)) : CGPoint(x: r.midX, y: r.midY) }
        else if at == nil { end = CGPoint(x: home.x + 60, y: home.y + 190) }
        guard let s = sheets.first(where: { $0.screen.frame.contains(end) }) ?? sheets.first else { return }
        for o in sheets where o !== s { o.pointer.opacity = 0; o.ring.opacity = 0 }
        let off = s.screen.frame.origin
        func local(_ p: CGPoint) -> CGPoint { .init(x: p.x - off.x, y: p.y - off.y) }
        let far = hypot(end.x - start.x, end.y - start.y)
        let time = still ? 0 : far < 4 ? 0.12 : quick ? 0.26 : min(0.65, 0.34 + far / 3200)

        CATransaction.begin(); CATransaction.setDisableActions(true)
        tag(s, title, at: local(end))
        s.ring.opacity = 0
        s.pointer.opacity = 1; s.pointer.position = local(end); s.arrow.isHidden = false
        if time > 0.15 { s.bird.fly(time, right: end.x > start.x + 4) }
        if time > 0 {
            let m = CABasicAnimation(keyPath: "position"); m.fromValue = NSValue(point: local(start)); m.toValue = NSValue(point: local(end)); m.duration = time
            m.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0.0, 0.15, 1); s.pointer.add(m, forKey: "go")
        }
        CATransaction.commit()
        at = end
        try? await Task.sleep(for: .seconds(time))
        guard let r = rect, small else { return }
        let box = CGRect(origin: local(r.origin), size: r.size).insetBy(dx: -5, dy: -5)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        s.ring.path = CGPath(roundedRect: box, cornerWidth: min(10, box.height / 2), cornerHeight: min(10, box.height / 2), transform: nil); s.ring.opacity = 1
        CATransaction.commit()
        if !still { s.bird.hop() }
        try? await Task.sleep(for: .seconds(quick ? 0.12 : 0.28))     // long enough to see what is about to happen
        let fade = CABasicAnimation(keyPath: "opacity"); fade.fromValue = 1; fade.toValue = 0; fade.duration = 0.5; fade.beginTime = CACurrentMediaTime() + 0.25; fade.fillMode = .backwards
        s.ring.opacity = 0; s.ring.add(fade, forKey: "fade")
    }
    /// Draws the pointer over a sample button, to check the design without a screen.
    static func drawing(_ c: NSColor, title: String, button: CGRect, size: CGSize, back: NSColor) -> CGImage? {
        guard let screen = NSScreen.screens.first else { return nil }
        let s = Sheet(screen), st = Stage(); st.color = c; st.sheets = [s]
        s.ring.strokeColor = c.cgColor; s.ring.fillColor = c.withAlphaComponent(0.14).cgColor; s.arrow.fillColor = c.cgColor; s.tag.backgroundColor = c.cgColor
        CATransaction.begin(); CATransaction.setDisableActions(true)
        s.ring.path = CGPath(roundedRect: button.insetBy(dx: -5, dy: -5), cornerWidth: 10, cornerHeight: 10, transform: nil); s.ring.opacity = 1
        s.pointer.opacity = 1; s.pointer.position = CGPoint(x: button.midX + 12, y: button.midY - 6); st.tag(s, title, at: s.pointer.position)
        CATransaction.commit()
        guard let g = CGContext(data: nil, width: Int(size.width * 2), height: Int(size.height * 2), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        g.scaleBy(x: 2, y: 2); g.setFillColor(back.cgColor); g.fill(CGRect(origin: .zero, size: size))
        g.setFillColor(NSColor.systemGray.cgColor); g.addPath(CGPath(roundedRect: button, cornerWidth: 8, cornerHeight: 8, transform: nil)); g.fillPath()
        s.ring.render(in: g); g.saveGState(); g.translateBy(x: s.pointer.position.x, y: s.pointer.position.y); s.pointer.render(in: g); g.restoreGState()
        st.sheets = []; return g.makeImage()
    }
    /// Sits on the spot where they need to do something, with the circle glowing until it is done.
    func stay(on rect: CGRect, saying: String, from home: CGPoint) async {
        await go(to: rect, saying: saying, from: home, quick: false)
        guard let s = sheets.first(where: { $0.screen.frame.intersects(rect) }) else { return }
        let box = CGRect(x: rect.minX - s.screen.frame.minX, y: rect.minY - s.screen.frame.minY, width: rect.width, height: rect.height).insetBy(dx: -7, dy: -7)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        s.ring.removeAllAnimations(); s.ring.path = CGPath(roundedRect: box, cornerWidth: 11, cornerHeight: min(11, box.height / 2), transform: nil); s.ring.opacity = 1; s.ring.lineWidth = 6
        if !still { let a = CABasicAnimation(keyPath: "opacity"); a.fromValue = 1; a.toValue = 0.35; a.duration = 0.8; a.autoreverses = true; a.repeatCount = .infinity; s.ring.add(a, forKey: "wait") }
        CATransaction.commit()
    }
    func letGo() { for s in sheets where s.ring.animation(forKey: "wait") != nil || s.ring.lineWidth > 4 { s.ring.removeAnimation(forKey: "wait"); s.ring.opacity = 0; s.ring.lineWidth = 4 } }
    /// What it is saying, in a chat bubble by the bird. Shows with the voice on or off.
    func speak(_ text: String, from home: CGPoint) {
        guard !sheets.isEmpty, !text.isEmpty else { return }
        let first = at == nil, p = at ?? CGPoint(x: home.x + 60, y: home.y + 190)
        guard let s = sheets.first(where: { $0.screen.frame.contains(p) }) ?? sheets.first else { return }
        let local = CGPoint(x: p.x - s.screen.frame.minX, y: p.y - s.screen.frame.minY)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        tag(s, text, at: local, chat: true); s.pointer.position = local; s.pointer.opacity = 1; s.arrow.isHidden = first
        if first, !still { let g = CASpringAnimation(keyPath: "transform.scale"); g.fromValue = 0.3; g.toValue = 1; g.damping = 11; g.stiffness = 190; g.duration = g.settlingDuration; s.pointer.add(g, forKey: "pop") }
        CATransaction.commit()
        at = p; if !still { s.bird.hop() }
        quietUntil = Date().addingTimeInterval(min(5, 1.2 + Double(text.count) / 18))
    }
    /// A small celebration, then it flies home to the card. `perch` is where its feet go.
    func goHome(_ perch: CGPoint) async {
        guard !still, let s = sheets.first(where: { $0.pointer.opacity == 1 }) else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true); s.tag.isHidden = true; s.arrow.isHidden = true; s.ring.opacity = 0; s.edge.isHidden = true; CATransaction.commit()
        s.bird.cheer(); try? await Task.sleep(for: .milliseconds(620))
        guard isOn else { return }
        let from = s.pointer.position, to = CGPoint(x: perch.x - s.screen.frame.minX - s.bird.position.x, y: perch.y - s.screen.frame.minY - s.bird.position.y), time = min(0.7, 0.3 + hypot(to.x - from.x, to.y - from.y) / 2600)
        CATransaction.begin(); CATransaction.setDisableActions(true); s.pointer.position = to; CATransaction.commit()
        let m = CABasicAnimation(keyPath: "position"); m.fromValue = NSValue(point: from); m.toValue = NSValue(point: to); m.duration = time; m.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0, 0.2, 1); s.pointer.add(m, forKey: "go")
        s.bird.fly(time, right: to.x > from.x); try? await Task.sleep(for: .seconds(time))
    }

    /// Put away: the bird flies up to its place by the clock, so it is plain where it went and that it hasn't quit.
    func flyOff(from perch: CGPoint, to spot: CGPoint, saying words: String) async {
        guard !still, sheets.isEmpty else { return }
        show(NSColor.white, edge: false); leaving = true
        guard let s = sheets.first(where: { $0.screen.frame.contains(perch) && $0.screen.frame.contains(spot) }) else { show(nil); return }
        let off = s.screen.frame.origin, from = CGPoint(x: perch.x - off.x, y: perch.y - off.y), to = CGPoint(x: spot.x - off.x, y: spot.y - off.y), time = min(0.8, 0.35 + hypot(to.x - from.x, to.y - from.y) / 2400)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        s.tag.isHidden = true; s.arrow.isHidden = true; s.bird.position = .zero; s.pointer.position = to; s.pointer.opacity = 1
        CATransaction.commit()
        let m = CABasicAnimation(keyPath: "position"); m.fromValue = NSValue(point: from); m.toValue = NSValue(point: to); m.duration = time; m.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.3, 1); s.pointer.add(m, forKey: "go")
        s.bird.fly(time, right: to.x > from.x); try? await Task.sleep(for: .seconds(time))
        guard leaving else { return }
        if !words.isEmpty {
            CATransaction.begin(); CATransaction.setDisableActions(true); tag(s, words, at: to, chat: true, small: true); s.tag.frame.origin.y += 12; s.bird.position = .zero; s.arrow.isHidden = true; CATransaction.commit(); s.bird.hop()
            try? await Task.sleep(for: .seconds(4))       // long enough to read once, and then out of the way
        }
        if leaving { show(nil) }
    }

    private func tag(_ s: Sheet, _ title: String, at p: CGPoint, chat: Bool = false, small: Bool = false) {
        s.tag.isHidden = title.isEmpty
        let font = NSFont.systemFont(ofSize: small ? 14 : 17, weight: chat ? .medium : .semibold), most: CGFloat = chat ? 330 : 340
        let need = (title as NSString).boundingRect(with: .init(width: most, height: 900), options: [.usesLineFragmentOrigin], attributes: [.font: font]), long = chat || title.count > 38       // never cut anything short
        let w = min(most, ceil(need.width) + 3), h = long ? ceil(need.height) : 21, size = CGSize(width: w + 28, height: h + 17)
        // Keep the bubble on the screen when the pointer is near an edge.
        let x = p.x + 22 + size.width > s.screen.frame.width - 12 ? -size.width - 6 : 22, y: CGFloat = p.y - 40 - size.height < 12 ? 14 : -40 - size.height
        let bright = (color.usingColorSpace(.sRGB)?.brightnessComponent ?? 0) > 0.68
        s.words.font = font; s.words.fontSize = font.pointSize; s.words.isWrapped = long; s.words.truncationMode = .none; s.words.string = title
        s.tag.backgroundColor = chat ? NSColor.white.cgColor : color.cgColor
        s.words.foregroundColor = chat || bright ? NSColor(white: 0.1, alpha: 1).cgColor : .white
        s.tag.cornerRadius = chat ? 17 : 12
        s.tag.frame = CGRect(origin: .init(x: x, y: y), size: size); s.words.frame = CGRect(x: 14, y: 8, width: w, height: h + 2)
        s.bird.position = CGPoint(x: x + size.width - 30, y: y + size.height - 3)
    }
}
