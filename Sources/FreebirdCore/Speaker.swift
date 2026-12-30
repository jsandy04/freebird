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
    public func getReady() { if isOn { natural?.open() } }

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

    public func say(_ s: String, then: (() -> Void)? = nil) {
        let t = Self.spoken(s)
        guard isOn, !t.isEmpty else { then?(); return }
        guard let n = natural else { stop(); speakHere(t, then); return }
        turn += 1; let mine = turn
        Task {
            // Let a short progress note finish, and give the voice a moment to connect.
            n.open()
            let connect = Date().addingTimeInterval(4), end = Date().addingTimeInterval(14)
            while n.speaking ? Date() < end : !n.isReady && Date() < connect { try? await Task.sleep(for: .milliseconds(60)); if mine != self.turn { return } }
            guard mine == self.turn else { return }
            if n.speaking { n.hush() }      // an earlier line got stuck
            n.say(t) { [weak self] ok in
                guard let self, mine == self.turn else { return }
                if ok { then?() } else { self.speakHere(t, then) }
            }
        }
    }
    private func speakHere(_ t: String, _ then: (() -> Void)?) {
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: t)
        u.voice = Self.bestVoice
        done = then
        synth.speak(u)
    }
    /// Used for progress notes: skipped if it is already talking, so it never falls behind.
    public func murmur(_ s: String) {
        guard isOn, !isSpeaking else { return }
        if let n = natural { if n.isReady { n.say(Self.spoken(s)) { _ in } } } else { say(s) }     // never two different voices in one task
    }
    public func stop() { done = nil; turn += 1; natural?.hush(); if synth.isSpeaking { synth.stopSpeaking(at: .immediate) } }

    nonisolated public func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in let d = self.done; self.done = nil; d?() }
    }
}
