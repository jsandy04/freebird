import CoreAudio
import Foundation

/// When the microphone may come on by itself, and whether what it heard was them.
///
/// What people can count on: in the middle of talking with it, it listens for their answer for a few seconds. For anything that can't be
/// taken back it never does. That waits for a click, or for them to turn the microphone on.
/// Every doubt ends the same way: the microphone goes off, the question stays up, and nothing is sent.
public enum Ears {
    // MARK: May it come on by itself?

    /// What is known at the moment it has asked them something and stopped talking.
    public struct Moment {
        /// Seconds since they last talked to it. Typing starts this over at never, since someone who types isn't about to talk.
        public var talked: Double
        /// Seconds since anyone touched the keyboard, mouse or trackpad.
        public var touched: Double
        /// How they sounded the last time they turned the microphone on themselves.
        public var sound: Sound?
        /// Answers in a row that it heard by itself, without a click or a key in between.
        public var inARow = 0
        public var wanted = true, needsThem = false, locked = false, beside = false, onACall = false, playing = false
        public init(talked: Double, touched: Double = .infinity, sound: Sound?) { self.talked = talked; self.touched = touched; self.sound = sound }
    }
    /// Why it should wait for a click instead of listening, for the log. nil means listen.
    public static func whyNot(_ m: Moment) -> String? {
        if !m.wanted { return "turned off in Settings" }
        if m.needsThem { return "this one needs a click" }
        if m.locked { return "the Mac is locked" }
        if m.beside { return "they are using the Mac for something else" }
        if m.onACall { return "another app is using the microphone" }
        if m.playing { return "another app is playing sound" }
        if m.talked > 60, !(m.talked < 600 && m.touched < 30) { return "they may have walked away" }
        guard let s = m.sound else { return "it hasn't heard them yet" }
        if s.noisy { return "the room is too noisy to tell voices apart" }
        // If the TV ever did pass for them, it can't keep a conversation going by itself.
        if m.inARow >= 4 { return "four answers in a row without a click" }
        return nil
    }
    /// How long it listens when nobody close by says anything: time to read the question in no hurry, and a little more. The question stays up after.
    public static func window(_ question: String) -> Double { min(30, Patience.reading(question) + 6) }

    /// A question where a plain yes would let it send, pay, post or delete something. Those always wait for a click, even when it only asks in passing.
    public static func needsThem(_ said: String) -> Bool { Safety.commitsTo(said) && yesOrNo(said) }
    static func yesOrNo(_ said: String) -> Bool {
        var last = ""; said.enumerateSubstrings(in: said.startIndex..., options: .bySentences) { p, _, _, _ in if let p = p?.trimmingCharacters(in: .whitespacesAndNewlines), !p.isEmpty { last = p.lowercased() } }
        return last.hasSuffix("?") && last.range(of: #"\bor\b(?! not)"#, options: .regularExpression) == nil && last.range(of: #"^(which|what|when|where|who|whose|why|how|to whom)\b"#, options: .regularExpression) == nil
    }

    // MARK: Whose voice was that?

    /// How loud someone's talking was, and how loud the room was in between, in decibels.
    public struct Sound: Equatable, Sendable {
        public var talking: Double, room: Double
        public init(talking: Double, room: Double) { self.talking = talking; self.room = room }
        /// With a TV or a fan nearly as loud as they are, it can't tell who is talking.
        public var noisy: Bool { talking - room < 17 }
        /// Close by, the way they sounded before. Then a bit quieter, which could be them leaning back or somebody else. Below that it's the room.
        var near: Double { talking - 7 }
        var trailing: Double { talking - 10 }
        var faint: Double { talking - 14 }
    }
    /// Learns how they sound each time they turn the microphone on. A much quieter turn may have been someone else, so it only moves down slowly.
    public static func learn(_ old: Sound?, _ new: Sound?) -> Sound? {
        guard let new else { return old }
        return Sound(talking: max(new.talking, (old?.talking ?? -200) - 3), room: new.room)
    }

    /// How loud it was, moment by moment.
    public struct Track: Sendable {
        private var ends: [Double] = [], loud: [Double] = []
        public init() {}
        public var length: Double { ends.last ?? 0 }
        public mutating func add(_ decibels: Double, seconds: Double) { ends.append(length + seconds); loud.append(decibels) }
        /// How many seconds of this stretch were at least this loud.
        func time(above d: Double, from: Double = 0, to: Double = .infinity) -> Double {
            var t = 0.0, i = first(after: from)
            while i < ends.count, (i == 0 ? 0 : ends[i - 1]) < to { let start = max(from, i == 0 ? 0 : ends[i - 1]); if loud[i] >= d { t += min(to, ends[i]) - start }; i += 1 }
            return t
        }
        /// Seconds since it was last this loud.
        func quiet(below d: Double) -> Double { loud.lastIndex { $0 >= d }.map { length - ends[$0] } ?? length }
        private func first(after t: Double) -> Int { var a = 0, b = ends.count; while a < b { let m = (a + b) / 2; if ends[m] <= t { a = m + 1 } else { b = m } }; return a }
        /// What a whole turn was like. The loud part is their voice. The room is what was left once they had finished, which is right before it asks them anything.
        public var sound: Sound? {
            guard length > 0.8 else { return nil }
            let all = loud.sorted(), low = max(-70, all[all.count / 10]), voice = all.filter { $0 >= low + 12 }
            guard voice.count > 3 else { return Sound(talking: all[all.count * 9 / 10], room: all[all.count * 9 / 10]) }
            let talking = voice[voice.count * 85 / 100], done = max(length - quiet(below: talking - 7) + 0.15, length - 3)
            let after = loud[min(first(after: done), loud.count)...].sorted()
            // If it never got quiet, someone else was talking too.
            guard length - done > 0.4, !after.isEmpty else { return Sound(talking: talking, room: talking) }
            return Sound(talking: talking, room: max(-70, after[after.count * 3 / 4]))
        }
    }
    public struct Word: Equatable, Sendable {
        public let text: String, from: Double, to: Double
        public init(_ text: String, _ from: Double, _ to: Double) { self.text = text; self.from = from; self.to = to }
    }
    /// What was heard, with everyone else taken out.
    public struct Heard: Equatable, Sendable {
        /// Only words from someone as close as they were, and when those began and ended.
        public var words = "", from = 0.0, to = 0.0
        /// Somebody said something, but it was too quiet to be sure it was them.
        public var unsure = false
        /// Seconds since anything as loud as they are, and since anything it might have been unsure about.
        public var quiet = 0.0, still = 0.0
        public init() {}
    }
    /// `guess` is the part the speech engine is still working out, as one piece. `onPurpose` is when they turned the microphone on themselves: everything from there is theirs.
    public static func pick(_ words: [Word], guess: Word? = nil, _ t: Track, usual s: Sound, onPurpose: Double? = nil) -> Heard {
        // The speech engine stretches a word over the silence around it, so what counts is how long it was loud, not how much of the word was.
        func loud(_ w: Word, _ d: Double, _ least: Double = 0.06) -> Bool { t.time(above: d, from: w.from, to: w.to) >= min(least, (w.to - w.from) * 0.8) }
        func theirs(_ w: Word) -> Bool { onPurpose.map { w.to >= $0 } ?? false }
        var h = Heard(); h.quiet = t.quiet(below: s.trailing); h.still = t.quiet(below: s.faint)
        var mine = words.map { theirs($0) || loud($0, s.near) }
        // Small words are said more quietly, and voices trail off. What touches their own words belongs to them, so a "not" is never lost.
        for i in mine.indices.dropFirst() where !mine[i] && mine[i - 1] && words[i].from - words[i - 1].to < 0.35 && loud(words[i], s.trailing) { mine[i] = true }
        for i in mine.indices.dropLast().reversed() where !mine[i] && mine[i + 1] && words[i + 1].from - words[i].to < 0.35 && loud(words[i], s.trailing) { mine[i] = true }
        var last: Int?
        for i in mine.indices where mine[i] { if let l = last, i - l > 1, words[i].from - words[l].to < 1.2 { for k in l + 1..<i { mine[k] = true } }; last = i }
        var kept = zip(words, mine).filter(\.1).map(\.0)
        if let g = guess, theirs(g) || loud(g, s.near, 0.15) { kept.append(g) }
        // A bump or a cough on top of the TV isn't someone talking.
        if !kept.contains(where: theirs), kept.reduce(0, { $0 + t.time(above: s.near, from: $1.from, to: $1.to) }) < 0.15 { kept = [] }
        h.words = kept.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines); h.from = kept.first?.from ?? 0; h.to = kept.last?.to ?? 0
        h.unsure = kept.isEmpty && (words + (guess.map { [$0] } ?? [])).contains { loud($0, s.faint, 0.1) }
        return h
    }

    public enum Next: Equatable { case listen, answered, cantTell, nobody }
    /// What to do now, looked at several times a second. `on` is how long the microphone has been on, `gone` how long since their words last changed,
    /// and `patience` how much quiet means they are finished. `still` is how much of that quiet there has been.
    public static func next(_ h: Heard, on: Double, gone: Double, window: Double, patience: Double) -> (next: Next, still: Double) {
        // A voice counts as well as words, since words show up late. A noisy room can only add a few seconds.
        let still = max(min(gone, h.quiet), gone - 5)
        if !h.words.isEmpty { return (still >= patience ? .answered : on > 180 ? .cantTell : .listen, still) }
        if h.unsure, h.still > 2.5 { return (.cantTell, still) }
        return (on > window && h.quiet > 1.5 || on > window + 15 ? .nobody : .listen, still)
    }

    // MARK: Coming back

    /// True once, the first time someone touches the Mac after being gone a good while.
    public struct Return {
        private var gone = false, greeted = false
        public init() {}
        public mutating func isBack(idle: Double, locked: Bool) -> Bool {
            if locked || idle > 180 { gone = true; return false }
            defer { if gone { greeted = true } }
            return gone && !greeted
        }
    }

    // MARK: What other apps are doing with sound

    /// Whether another app is using the microphone, such as a call, or playing something. macOS tells any app this without asking the person.
    /// `voice` is true while the bird's own voice is connected, since that plays through one of the same helpers web pages use.
    public static func around(voice: Bool) -> (call: Bool, playing: Bool) {
        func get<T>(_ id: AudioObjectID, _ s: AudioObjectPropertySelector, _ v: T) -> T? {
            var a = AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain), v = v, z = UInt32(MemoryLayout<T>.size)
            return withUnsafeMutablePointer(to: &v) { AudioObjectGetPropertyData(id, &a, 0, nil, &z, $0) } == noErr ? v : nil
        }
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain), z: UInt32 = 0
        let sys = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(sys, &a, 0, nil, &z) == noErr, z > 0 else { return (false, false) }
        var ids = [AudioObjectID](repeating: 0, count: Int(z) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(sys, &a, 0, nil, &z, &ids) == noErr else { return (false, false) }
        var call = false, playing = 0
        for id in ids {
            let on = (get(id, kAudioProcessPropertyIsRunningInput, UInt32(0)) ?? 0) != 0, out = (get(id, kAudioProcessPropertyIsRunningOutput, UInt32(0)) ?? 0) != 0
            guard on || out, get(id, kAudioProcessPropertyPID, pid_t(0)) != getpid() else { continue }
            let app = (get(id, kAudioProcessPropertyBundleID, "" as CFString) ?? "" as CFString) as String
            // The Mac's own listening for "Hey Siri", and the little sounds it makes, aren't a call or a show.
            if ["com.apple.corespeech", "com.apple.siri", "com.apple.assistant", "com.apple.systemsound", "com.apple.speech"].contains(where: app.lowercased().hasPrefix) { continue }
            if on { call = true }
            if out { playing += 1; if voice, app.hasPrefix("com.apple.WebKit") { playing -= 1 } }
        }
        return (call, playing > 0)
    }
}
