import AppKit

/// How big things are when Freebird opens them. A page spilling off the screen or a letter with tiny print makes people feel lost, and they think they did it.
public enum Comfort {
    /// What they picked in Settings. Kept as a number so it is easy to say "bigger".
    public enum Size: Int, CaseIterable, Sendable { case normal, bigger, biggest
        public var title: String { switch self { case .normal: return "Normal"; case .bigger: return "Bigger"; case .biggest: return "Biggest" } }
        var steps: Int { [0, 2, 4][rawValue] }
    }
    public static var size: Size {
        get { Size(rawValue: UserDefaults.standard.integer(forKey: "comfortSize")) ?? .normal }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "comfortSize") }
    }
    /// The key that fits a whole page in the window, which is different in each.
    static let fitKey = ["com.apple.Preview": "cmd+9", "com.adobe.Reader": "cmd+0", "com.adobe.Acrobat.Pro": "cmd+0", "com.adobe.Acrobat": "cmd+0"]
    static var readers: Set<String> { Set(fitKey.keys) }
    static let browsers = Set(["com.apple.Safari", "com.google.Chrome", "com.microsoft.edgemac", "com.brave.Browser", "org.mozilla.firefox", "company.thebrowser.Browser"])

    /// Where a window should go, or nil to leave it alone. Someone who arranged their windows on purpose shouldn't find them moved:
    /// this only steps in when part of it is off the screen, or it is too small to use.
    public static func place(_ w: CGRect, on s: CGRect, reading: Bool) -> CGRect? {
        let seen = w.intersection(s), share = seen.isNull ? 0 : (seen.width * seen.height) / max(1, w.width * w.height)
        let small = w.width < min(760, s.width * 0.6) || w.height < min(560, s.height * 0.6)
        guard share < 0.97 || small || w.width > s.width || w.height > s.height else { return nil }
        // A page is tall, so it gets the height and not the whole width. Everything else gets most of the screen.
        let h = (s.height * 0.94).rounded(), wide = reading ? min(s.width * 0.9, max(760, h * 0.86)) : min(s.width * 0.9, 1360)
        return CGRect(x: (s.midX - wide / 2).rounded(), y: (s.minY + (s.height - h) / 2).rounded(), width: wide.rounded(), height: h)
    }
}
