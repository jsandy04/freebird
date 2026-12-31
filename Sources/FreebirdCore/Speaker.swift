import AVFoundation

/// A better voice from outside the Mac. The Mac's own voice takes over whenever it isn't there.
@MainActor public protocol NaturalVoice: AnyObject {
    var isReady: Bool { get }
    var speaking: Bool { get }
    func open()
    func say(_ text: String, done: @escaping (Bool) -> Void)
    func hush()
}

/// The helper's voice.
@MainActor
public final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private var done: (() -> Void)?
    public var isOn = true
    public var natural: NaturalVoice?
    private var turn = 0
    public var isSpeaking: Bool { synth.isSpeaking || natural?.speaking == true }
    /// Called as she starts talking, so the voice is ready by the time there is something to say.
    public func getReady() { if isOn, Date() >= restingUntil { natural?.open() } }

    public override init() { super.init(); synth.delegate = self }

    public static var bestVoice: AVSpeechSynthesisVoice? {
        let us = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "en-US" && !$0.voiceTraits.contains(.isNoveltyVoice) }
        for q in [AVSpeechSynthesisVoiceQuality.premium, .enhanced] {
            let v = us.filter { $0.quality == q }
            let favorite = v.first { voice in ["Ava", "Zoe", "Allison", "Samantha"].contains { voice.name.hasPrefix($0) } }
            if let pick = favorite ?? v.first { return pick }
        }
        return us.first { $0.name == "Samantha" } ?? AVSpeechSynthesisVoice(language: "en-US")
    }
    public static var hasNaturalVoice: Bool { (bestVoice?.quality ?? .default) != .default }

    /// Takes out anything that sounds wrong read aloud.
    nonisolated public static func spoken(_ s: String) -> String {
        var t = s.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
        t = t.replacingOccurrences(of: #"https?://\S+"#, with: "the link", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?m)^\s*(?:[-*•]|#+)\s+"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"[*_`#]"#, with: "", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// People read faster than a voice can talk. Out loud it says the first sentence, and the question if there is one. The rest is on the screen.
    nonisolated public static func gist(_ s: String) -> String {
        var parts: [String] = []; spoken(s).enumerateSubstrings(in: spoken(s).startIndex..., options: .bySentences) { p, _, _, _ in if let p = p?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty { parts.append(p) } }
        guard parts.count > 1, let first = parts.first, let last = parts.last else { return spoken(s) }
        if Quick.asks(last) { return first.count + last.count < 170 ? first + " " + last : last }
        return first.count < 25 && parts.count > 1 ? first + " " + parts[1] : first
    }
    /// Nobody should hear two different voices. If the one they picked can't talk right now, it stays quiet and the words are on the screen.
    public private(set) var restingUntil = Date.distantPast
    public func rest(minutes: Double) { restingUntil = Date().addingTimeInterval(minutes * 60) }
    /// True while sound is really coming out.
    public var onSound: ((Bool) -> Void)?
    /// How often the Mac's own voice was used, for the tester.
    public private(set) var usedMacVoice = 0

    /// All of it, when they ask to have something read to them. A few sentences at a time, so it can be stopped.
    public func read(_ s: String) {
        var parts: [String] = [""]; Self.spoken(s).enumerateSubstrings(in: Self.spoken(s).startIndex..., options: .bySentences) { p, _, _, _ in if let p { if parts[parts.count - 1].count + p.count > 260 { parts.append("") }; parts[parts.count - 1] += p } }
        func go(_ i: Int) { guard i < parts.count else { return }; say(parts[i], whole: true) { go(i + 1) } }; go(0)
    }
    /// `adding` is said after it, and isn't on the card because the card says it another way.
    public func say(_ s: String, whole: Bool = false, adding: String = "", then: (() -> Void)? = nil) {
        let g = whole ? s.trimmingCharacters(in: .whitespacesAndNewlines) : Self.gist(s), t = g.isEmpty ? g : g + adding
        guard isOn, !t.isEmpty else { then?(); return }
        guard let n = natural else { stop(); speakHere(t, then); return }
        guard Date() >= restingUntil else { then?(); return }
        turn += 1; let mine = turn
        Task {
            // Let a short line finish, and give the voice a moment to connect. A voice that starts long after the words is only confusing.
            n.open()
            let connect = Date().addingTimeInterval(3.2), end = Date().addingTimeInterval(14)
            while n.speaking ? Date() < end : !n.isReady && Date() < connect { try? await Task.sleep(for: .milliseconds(60)); if mine != self.turn { return } }
            guard mine == self.turn else { return }
            if n.speaking { n.hush() }      // an earlier line got stuck
            guard n.isReady else { then?(); return }
            n.say(t) { [weak self] _ in guard let self, mine == self.turn else { return }; then?() }
        }
    }
    private func speakHere(_ t: String, _ then: (() -> Void)?) {
        synth.stopSpeaking(at: .immediate); usedMacVoice += 1
        let u = AVSpeechUtterance(string: t)
        u.voice = Self.bestVoice
        done = then
        synth.speak(u)
    }
    /// Used for progress notes: skipped if it is already talking, so it never falls behind.
    public func murmur(_ s: String) {
        guard isOn, !isSpeaking else { return }
        if let n = natural { if n.isReady, Date() >= restingUntil { n.say(Self.gist(s)) { _ in } } } else { say(s) }     // never two different voices in one task
    }
    public func stop() { done = nil; turn += 1; natural?.hush(); if synth.isSpeaking { synth.stopSpeaking(at: .immediate) } }

    nonisolated public func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) { Task { @MainActor in self.onSound?(true) } }
    nonisolated public func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { Task { @MainActor in self.onSound?(false) } }
    nonisolated public func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in self.onSound?(false); let d = self.done; self.done = nil; d?() }
    }
}
