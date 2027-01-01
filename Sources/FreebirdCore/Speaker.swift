import AVFoundation
import AppKit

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
public final class Speaker: NSObject, AVSpeechSynthesizerDelegate, NSSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private var done: (() -> Void)?
    public var isOn = true
    public var natural: NaturalVoice?
    private var turn = 0
    /// Why a line wasn't said. A voice that goes quiet without a word of why can't be fixed.
    public var log: ((String) -> Void)?
    public var isSpeaking: Bool { macSpeaking || natural?.speaking == true }
    private var macSpeaking: Bool { synth.isSpeaking || own?.isSpeaking == true }

    /// The voice the Mac itself is set to, when that's a Siri voice. It's far more natural than the ones in the list apps get,
    /// it starts at once, works offline and costs nothing. Apple leaves it off that list, but lets an app speak with "whatever this Mac uses".
    private var own: NSSpeechSynthesizer?
    public static var macUsesSiri: Bool { NSSpeechSynthesizer.defaultVoice.rawValue.isEmpty }
    /// Making it takes half a second the first time, so that's done before there is something to say. Also called when they pick the Mac's voice, in case they changed it.
    public func readyMac() { Self.picked = nil; if Self.macUsesSiri { if own == nil { own = NSSpeechSynthesizer(voice: nil); own?.delegate = self } } else { own = nil } }
    /// Called as she starts talking, so the voice is ready by the time there is something to say.
    public func getReady() { if isOn, natural == nil, own == nil { readyMac() }; if isOn, Date() >= restingUntil { natural?.open() } }

    public override init() {
        super.init(); synth.delegate = self
        // A better voice they just downloaded is used from the next line on.
        NotificationCenter.default.addObserver(forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Speaker.picked = nil } }
    }

    /// Going through all 180 voices takes a moment, so it's done once and not before every line.
    private static var picked: AVSpeechSynthesisVoice?
    public static var bestVoice: AVSpeechSynthesisVoice? { if picked == nil { picked = findVoice() }; return picked }
    private static func findVoice() -> AVSpeechSynthesisVoice? {
        let us = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "en-US" && !$0.voiceTraits.contains(.isNoveltyVoice) }
        for q in [AVSpeechSynthesisVoiceQuality.premium, .enhanced] {
            let v = us.filter { $0.quality == q }
            let favorite = v.first { voice in ["Ava", "Zoe", "Allison", "Samantha"].contains { voice.name.hasPrefix($0) } }
            if let pick = favorite ?? v.first { return pick }
        }
        return us.first { $0.name == "Samantha" } ?? AVSpeechSynthesisVoice(language: "en-US")
    }
    public static var hasNaturalVoice: Bool { macUsesSiri || (bestVoice?.quality ?? .default) != .default }

    /// Takes out anything that sounds wrong read aloud.
    nonisolated public static func spoken(_ s: String) -> String {
        var t = s.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
        t = t.replacingOccurrences(of: #"https?://\S+"#, with: "the link", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?m)^\s*(?:[-*•]|#+)\s+"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"[*_`#]"#, with: "", options: .regularExpression)
        // "System Settings > Sound" and a long dash are for reading. Out loud they need a pause.
        t = t.replacingOccurrences(of: #"\s*(?:→|➜|›|(?<=[A-Za-z]) > (?=[A-Z]))\s*"#, with: ", then ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\s*—\s*"#, with: ", ", options: .regularExpression)
        t = String(String.UnicodeScalarView(t.unicodeScalars.filter { !($0.properties.isEmojiPresentation || $0.value == 0xFE0F || $0.value == 0x200D) }))
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A short answer is read whole, because half of one doesn't make sense. That's about fifteen seconds of talking.
    /// People read faster than a voice can talk, so a long one stops after a full sentence, says its question if it has one, and the rest is on the card.
    nonisolated public static func gist(_ s: String) -> String {
        let all = spoken(s).replacingOccurrences(of: #"\s*\n+\s*"#, with: " ", options: .regularExpression); guard all.count > most else { return all }
        var parts: [String] = []; spoken(s).enumerateSubstrings(in: spoken(s).startIndex..., options: .bySentences) { p, _, _, _ in if let p = p?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty { parts.append(p) } }
        guard parts.count > 1, let last = parts.last else { return all }
        let asks = Quick.asks(last); var out = "", room = most - (asks ? last.count : 0)
        for p in asks ? Array(parts.dropLast()) : parts { guard p.count + 1 <= room else { break }; out += (out.isEmpty ? "" : " ") + p; room -= p.count + 1 }
        if out.isEmpty { return asks ? last : parts[0] }
        return asks ? out + " " + last : out + " There's more on the card."
    }
    nonisolated private static let most = 240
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
    /// `patient` waits longer for the voice to connect, for when they picked it and are listening for it.
    public func say(_ s: String, whole: Bool = false, adding: String = "", patient: Bool = false, then: (() -> Void)? = nil) {
        let g = whole ? s.trimmingCharacters(in: .whitespacesAndNewlines) : Self.gist(s), t = g.isEmpty ? g : g + adding
        guard isOn, !t.isEmpty else { then?(); return }
        guard let n = natural else {
            turn += 1; done = nil; let mine = turn
            guard macSpeaking else { speakHere(t, then); return }
            // It used to cut itself off in the middle of a word when the answer came. Now a short line gets to finish.
            Task {
                let end = Date().addingTimeInterval(4)
                while macSpeaking, Date() < end { try? await Task.sleep(for: .milliseconds(40)); if mine != self.turn { return } }
                if mine == self.turn { speakHere(t, then) }
            }
            return
        }
        guard Date() >= restingUntil else { log?("VOICE skipped a line, resting"); then?(); return }
        turn += 1; let mine = turn
        Task {
            // Let a short line finish, and give the voice a moment to connect. A voice that starts long after the words is only confusing.
            n.open()
            let connect = Date().addingTimeInterval(patient ? 8 : 5.5), end = Date().addingTimeInterval(14)
            while n.speaking ? Date() < end : !n.isReady && Date() < connect { try? await Task.sleep(for: .milliseconds(60)); if mine != self.turn { log?("VOICE skipped a line, something newer came"); return } }
            guard mine == self.turn else { return }
            if n.speaking { n.hush() }      // an earlier line got stuck
            guard n.isReady else { log?("VOICE skipped a line, it took too long to connect"); then?(); return }
            n.say(t) { [weak self] _ in guard let self, mine == self.turn else { return }; then?() }
        }
    }
    private func speakHere(_ t: String, _ then: (() -> Void)?) {
        usedMacVoice += 1; if own == nil { readyMac() }
        if let own {
            own.volume = Self.volume; own.stopSpeaking(); done = then; line = nil; spokenAloud = false
            if own.startSpeaking(t) { log?("VOICE of the Mac, Siri, \(t.count) letters"); return }
            log?("VOICE of the Mac, Siri wouldn't start")
        }
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: t)
        u.voice = Self.bestVoice; u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.05; u.volume = Self.volume
        done = then; line = ObjectIdentifier(u); log?("VOICE of the Mac, \(t.count) letters")
        synth.speak(u)
    }
    /// The line being said now. The end of an earlier one must not count as the end of this one.
    private var line: ObjectIdentifier?
    /// A few words beside a spot on the screen. Comes back once they've been said, so the bird doesn't fly on in the middle of them.
    public func beside(_ s: String) async {
        guard isOn, !Self.spoken(s).isEmpty, natural == nil || Date() >= restingUntil else { return }
        var over = false; say(Self.spoken(s), whole: true) { over = true }
        let mine = turn, end = Date().addingTimeInterval((natural == nil ? 1.5 : 4) + Double(s.count) / 9)
        while !over, mine == turn, Date() < end { try? await Task.sleep(for: .milliseconds(50)) }
    }
    /// Used for progress notes: skipped if it is already talking, so it never falls behind.
    public func murmur(_ s: String) {
        guard isOn, !isSpeaking else { return }
        if let n = natural { if n.isReady, Date() >= restingUntil { n.say(Self.gist(s)) { _ in } } } else { say(s) }     // never two different voices in one task
    }
    public func stop() { done = nil; turn += 1; natural?.hush(); if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }; if own?.isSpeaking == true { own?.stopSpeaking(); onSound?(false) } }

    private var spokenAloud = false
    /// Turned down only while testing.
    public static var volume: Float = 1
    nonisolated public func speechSynthesizer(_ s: NSSpeechSynthesizer, willSpeakWord r: NSRange, of t: String) { Task { @MainActor in if !self.spokenAloud, self.own?.isSpeaking == true { self.spokenAloud = true; self.onSound?(true) } } }
    nonisolated public func speechSynthesizer(_ s: NSSpeechSynthesizer, didFinishSpeaking whole: Bool) {
        // Stopped on purpose also lands here, and so does a line that made way for the next one.
        guard whole else { return }
        Task { @MainActor in guard self.own?.isSpeaking != true else { return }; self.onSound?(false); let d = self.done; self.done = nil; d?() }
    }

    nonisolated public func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) { Task { @MainActor in self.onSound?(true) } }
    nonisolated public func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) { Task { @MainActor in self.onSound?(false) } }
    nonisolated public func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        let id = ObjectIdentifier(u)
        Task { @MainActor in guard id == self.line else { return }; self.onSound?(false); let d = self.done; self.done = nil; d?() }
    }
}
