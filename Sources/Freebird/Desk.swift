import AppKit
import Combine
import FreebirdCore

/// Joins the ears, the voice and the brain, and holds what the screen shows.
@MainActor
final class Desk: ObservableObject {
    let brain: Brain
    let listener = Listener(), speaker = Speaker(), key = HotKey()

    @Published var listening = false
    @Published var words = ""
    @Published var level = 0.0
    @Published var wave = [Double](repeating: 0, count: 36)     // the last couple of seconds of loudness
    /// The type box has the keyboard.
    @Published var typing = false
    @Published private(set) var focusAsk = 0        // goes up by one each time the box should take the cursor
    /// How they said they'd mostly use it. Decides what a quick tap of the key does; holding it always talks.
    @Published var mostlyTypes: Bool { didSet { store.set(mostlyTypes, forKey: "mostlyTypes") } }
    @Published var showPlan = false { didSet { if showPlan { Task { await brain.refreshPlan() } } } }
    @Published private(set) var trying: String?     // the voice being tried out right now
    /// On screen or put away. The menu bar button and the talk key bring it back.
    @Published var shown = true
    var openMenu: (() -> Void)?, openVoices: (() -> Void)?
    /// The bird is sitting on the card. It leaves to work and comes home after.
    @Published var birdHome = true
    var caption: ((String) -> Void)?        // the chat bubble by the bird
    var solid = false                       // for drawing to image files, where glass can't show
    @Published var note: String?            // a short message from the app itself
    /// A newer version that is downloaded and waiting. It goes in by itself when nobody is using it, or right away if they click.
    @Published var update: String?
    var updateNow: () -> Void = {}
    @Published var news: String?            // what changed, shown once after it updated itself
    /// When they last did anything with it, and whether there are words waiting in the box.
    var lastUsed = Date.distantPast, draftWaiting = false
    @Published var pickUp: String?          // yesterday's work, offered once a day
    @Published var keyChoice: HotKey.Choice { didSet { store.set(keyChoice.rawValue, forKey: "key"); if !key.use(keyChoice) { note = "Another app is using \(keyChoice.label). Pick a different one in the menu." } } }
    @Published var talksBack: Bool { didSet { store.set(talksBack, forKey: "talksBack"); speaker.isOn = talksBack; if !talksBack { speaker.stop(); chatVoice?.close() } } }

    /// "mac", or the name of a ChatGPT voice.
    @Published var voice: String { didSet { store.set(voice, forKey: "voice"); useVoice() } }
    private var chatVoice: ChatVoice?

    private let store = UserDefaults.standard
    /// In hands-free listening, how close it is to answering, from 0 to 1. Talking puts it back to 0.
    @Published private(set) var fuse = 0.0
    @Published private(set) var holdingKey = false
    /// Keeps the Mac on so they can walk up and use it. They won't remember to change a setting, so it is on from the start.
    @Published var keepsMacOn: Bool { didSet { store.set(keepsMacOn, forKey: "keepsMacOn"); stayOn() } }
    private let on = Awake("Freebird is keeping this Mac ready")
    private func stayOn() { on.set(Awake.stayOn(wanted: keepsMacOn, onBattery: Awake.onBattery, idle: Awake.idle)) }
    /// The microphone is really on.
    @Published private(set) var hearing = false
    /// ChatGPT hears the recording of a request, not just the Mac's guess at the words.
    @Published var sendsVoice: Bool { didSet { store.set(sendsVoice, forKey: "sendsVoice"); brain.mayHear = sendsVoice; listener.keepsTape = sendsVoice } }
    /// It asked something and is listening for the answer, but they haven't said anything yet. They are probably reading, so the question stays put.
    @Published private(set) var reading = false
    @Published var waitForDone: Bool { didSet { store.set(waitForDone, forKey: "waitForDone") } }
    /// For testing without using the plan: says what it would have sent, and doesn't send it.
    var rehearsal: ((String) -> Void)?
    private var spokeFor: Date?
    private var lastWord = Date(), lastSound = Date(), letGo: Task<Void, Never>?, playing: URL?
    private var holding: Task<Void, Never>?, typedLast = Date.distantPast
    private var pressed = Date.distantPast, handsFree = false, began = Date.distantPast
    private var quiet: Task<Void, Never>?, rest: Task<Void, Never>?
    private var bag = Set<AnyCancellable>()

    init(brain given: Brain? = nil) {
        brain = given ?? Brain()
        keyChoice = HotKey.Choice(rawValue: UserDefaults.standard.string(forKey: "key") ?? "") ?? .controlSpace
        talksBack = UserDefaults.standard.object(forKey: "talksBack") as? Bool ?? true
        voice = UserDefaults.standard.string(forKey: "voice") ?? "marin"
        mostlyTypes = UserDefaults.standard.bool(forKey: "mostlyTypes")
        waitForDone = UserDefaults.standard.bool(forKey: "waitForDone")
        keepsMacOn = UserDefaults.standard.object(forKey: "keepsMacOn") as? Bool ?? true
        sendsVoice = UserDefaults.standard.object(forKey: "sendsVoice") as? Bool ?? true
        if given == nil, brain.memory.takeWaitRule() { waitForDone = true }
        speaker.isOn = talksBack
        brain.mayHear = sendsVoice; listener.keepsTape = sendsVoice; Listener.sweepTapes()
        useVoice()
        brain.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &bag)
        brain.studio.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &bag)
        brain.studio.onDone = { [weak self] made, words, then in self?.finishedMaking(made, words, then) }
        listener.onWords = { [weak self] heard in guard let self else { return }; let w = Patience.real(heard); if w != self.words { self.lastWord = Date() }; self.words = w; if !w.isEmpty { self.reading = false } }
        listener.onLevel = { [weak self] l in guard let self else { return }; self.level = self.level * 0.6 + l * 0.4; self.wave.removeFirst(); self.wave.append(self.level); if l > 0.42 { self.lastSound = Date() } }
        listener.onReady = { [weak self] in
            guard let self else { return }
            self.hearing = true; self.lastWord = Date(); Report.note("microphone on after \(String(format: "%.2f", Date().timeIntervalSince(self.began)))s")
            if let s = NSSound(named: "Tink") { s.volume = 0.25; s.play() }
        }
        brain.onWriting = { [weak self] in self?.speaker.getReady() }       // so the voice is there when the words are
        brain.onWaitForDone = { [weak self] on in self?.waitForDone = on }
        brain.log = { Report.note($0.hasPrefix("TOOL") || $0.hasPrefix("SAYS") ? String($0.prefix(18)) : $0) }
        brain.onVoiceSwitch = { [weak self] on in self?.talksBack = on }
        brain.onSay = { [weak self] t, final in self?.say(t, final) }
        key.onDown = { [weak self] in MainActor.assumeIsolated { self?.keyDown() } }
        key.onUp = { [weak self] in MainActor.assumeIsolated { self?.keyUp() } }
    }
    func turnOn() {
        key.use(keyChoice)
        Task {
            try? await brain.connect()
            let speech = (try? await Listener.prepare()) != nil
            Status.save(brain, speech: speech)
        }
        offerToPickUp()
        Task { while true { stayOn(); try? await Task.sleep(for: .seconds(45)) } }
        // Keeps the battery honest when the plan is used somewhere else, such as in ChatGPT itself.
        Task { while true { try? await Task.sleep(for: .seconds(300)); if shown, !brain.busy { await brain.refreshPlan() } } }
    }

    private func useVoice() {
        if voice == "mac" { chatVoice?.close(); chatVoice = nil } else if let c = chatVoice { c.voice = voice } else { chatVoice = ChatVoice(brain: brain, voice: voice) }
        speaker.natural = chatVoice
        chatVoice?.onSound = { [weak self] on in self?.sounding = on }; speaker.onSound = { [weak self] on in self?.sounding = on }
        chatVoice?.onChoppy = { [weak self] in
            guard let self, let c = self.chatVoice else { return }
            Report.note("VOICE resting for 10 minutes, too choppy"); self.speaker.rest(minutes: 10); c.close(); self.talking = false; self.sounding = false
        }
    }
    func tryVoice(_ v: String) {
        if !talksBack { talksBack = true }
        speaker.stop(); voice = v; trying = v
        speaker.say("Hi, I'm Freebird. What can I do for you today?") { [weak self] in if self?.trying == v { self?.trying = nil } }
    }
    /// Stops reading this one out loud. The words stay, and the voice stays on for next time.
    func hush() { speaker.stop(); talking = false; sounding = false }
    @Published private(set) var talking = false
    /// Sound is really coming out.
    @Published private(set) var sounding = false
    func wordsOnly() { trying = nil; talksBack = false }

    // MARK: Talking

    private func keyDown() {
        // Let go for a second and pressed again: still the same thought.
        if let l = letGo { l.cancel(); letGo = nil; holdingKey = true; return }
        // It was already listening, so holding the key just means "wait for me".
        if listening && handsFree { reading = false; handsFree = false; holdingKey = true; fuse = 0; quiet?.cancel(); pressed = Date(); return }
        pressed = Date(); handsFree = false
        guard mostlyTypes else { holdingKey = true; listen(); return }
        // For someone who types, the microphone only comes on if the key is really held.
        holding = Task { [weak self] in try? await Task.sleep(for: .milliseconds(320)); if !Task.isCancelled { self?.holding = nil; self?.holdingKey = true; self?.listen() } }
    }
    /// Hold and let go, or just tap: a tap keeps listening until they are done.
    private func keyUp() {
        if let h = holding { h.cancel(); holding = nil; if typing { typing = false } else { startTyping() }; return }
        holdingKey = false
        guard listening, !handsFree else { return }
        if Date().timeIntervalSince(pressed) > 0.4 {
            // People let go a little early, or by accident. Keep hearing for a moment, and forgive a slip.
            letGo = Task { [weak self] in try? await Task.sleep(for: .milliseconds(850)); if !Task.isCancelled { self?.letGo = nil; self?.finish("let go") } }
        } else { handsFree = true; waitForQuiet() }
    }
    /// Puts the cursor in the type box, from anywhere.
    func startTyping() {
        shown = true; quiet?.cancel()
        micOff()
        typing = true; focusAsk += 1
    }
    /// Stops listening without taking anything they said as an answer.
    func micOff() { quiet?.cancel(); reading = false; if listening { listening = false; level = 0; Task { await listener.cancel() } } }
    /// One of the buttons under a question.
    func press(_ a: String) { micOff(); speaker.stop(); note = nil; brain.answer(a) }
    private var askedSomething: Bool { brain.question != nil || brain.phase == .done && brain.saying.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("?") }
    var openTalk: (() -> Void)?
    func pretendReading() { listening = true; hearing = true; reading = true }
    /// True when the box should have the keyboard. After a tap it listens and is ready for typing, whichever comes first.
    var wantsKeyboard: Bool { typing || listening && handsFree }
    /// Opens it in front of them once they aren't in the middle of something else.
    private func finishedMaking(_ made: Studio.Made?, _ words: String, _ then: String) {
        Task {
            let end = Date().addingTimeInterval(900)
            while brain.busy || brain.question != nil || listening || speaker.isSpeaking, Date() < end { try? await Task.sleep(for: .milliseconds(300)) }
            if let made { openFile(made.file) }
            shown = true; note = nil
            brain.finishedMaking(made, words, then: then)
        }
    }
    /// Replaced only by the tester.
    var openFile: (String) -> Void = { NSWorkspace.shared.open(URL(fileURLWithPath: $0)) }
    /// Plays a recording through the real listening screen, for a Mac with no microphone.
    func pretendToHear(_ f: URL) { playing = f; handsFree = true; listen() }
    /// Uses a recording for the next answer, instead of the microphone.
    func pretendToAnswer(_ f: URL) { playing = f }
    /// Presses and lets go of the talk key at these times, for testing.
    func pretendToPress(_ times: [Double]) {
        for (i, s) in times.enumerated() { Task { try? await Task.sleep(for: .seconds(s)); if i % 2 == 0 { self.keyDown() } else { self.keyUp() } } }
    }
    /// For pictures of the app only.
    func pretendTalking() { sounding = true }
    func pretendListening(_ w: String) { listening = true; hearing = true; words = w; fuse = 0.35; wave = (0..<36).map { 0.25 + 0.6 * abs(sin(Double($0) * 0.55)) } }
    func imDone() { if listening { finish("clicked done") } }
    func tapOrb() { if listening, reading { reading = false; lastWord = Date() } else if listening { finish("clicked the button") } else { handsFree = true; listen() } }

    private func listen() {
        guard !listening else { return }
        shown = true; lastUsed = Date(); news = nil
        speaker.stop(); rest?.cancel(); note = nil; pickUp = nil; showPlan = false
        guard playing != nil || Listener.hasMicrophone else { startTyping(); note = ListenError.noMicrophone.errorDescription; return }
        typing = false; words = ""; reading = false; listening = true; began = Date(); lastWord = Date(); lastSound = Date(); fuse = 0; hearing = false; Report.note("listening, \(holdingKey ? "holding the key" : "hands free")"); wave = wave.map { _ in 0 }
        speaker.getReady()
        Task {
            let asking = playing == nil && !Listener.microphoneAllowed
            do {
                if try await listener.start(vocabulary: brain.memory.vocabulary, playing: playing) { if handsFree { waitForQuiet() } }
                else if asking, Listener.microphoneAllowed { note = "Thank you! Now hold \(keyChoice.label) and talk." }      // they let go to click Allow
            }
            catch { startTyping(); note = error.localizedDescription }
        }
    }
    private func finish(_ why: String) {
        quiet?.cancel(); letGo?.cancel(); letGo = nil; reading = false; listening = false; level = 0; fuse = 0
        let since = began, knew = playing != nil || Listener.microphoneAllowed
        Task {
            let all = Patience.real(await listener.finish()), t = Patience.finished(all, untilDone: waitForDone) ?? all
            Report.note("heard \(all.split(separator: " ").count) words in \(String(format: "%.1f", Date().timeIntervalSince(since)))s, ended because: \(why)")
            if !knew { return }         // still answering the Mac's own question about the microphone
            if t.isEmpty, !all.isEmpty, brain.question?.theirPart == true { brain.hear("done") }        // "I'm done" is the answer here
            else if t.isEmpty, !all.isEmpty { note = nil }          // only said "done"
            else if t.isEmpty { note = "I didn't catch that. Take your time, then hold \(keyChoice.label) and tell me." }
            else if let rehearsal { rehearsal(t) }
            else { brain.hear(t, names: listener.nameHints, began: since, tape: listener.takeTape()) }
            if let left = listener.takeTape() { try? FileManager.default.removeItem(at: left) }
            words = ""; settle()
        }
    }
    /// Hands-free only. Waits a good while after the last word, longer when the thought sounds unfinished.
    private func waitForQuiet() {
        guard handsFree, listening else { return }
        quiet?.cancel()
        quiet = Task { [weak self] in
            while true {
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled, let self, self.listening, self.handsFree else { return }
                // A voice counts as well as words, since words show up late. A noisy room can only add a few seconds.
                let last = max(self.lastWord, min(self.lastSound, self.lastWord.addingTimeInterval(5))), gone = Date().timeIntervalSince(last)
                var wait = Patience.seconds(heard: self.words, yesNo: self.brain.question != nil, gettingToKnow: self.brain.gettingToKnow, untilDone: self.waitForDone)
                if self.words.isEmpty, self.askedSomething { wait += Patience.reading(self.brain.question?.text ?? self.brain.saying) }
                let f = self.words.isEmpty ? 0 : max(0, min(1, (gone - 1.2) / max(0.1, wait - 1.2)))
                if abs(f - self.fuse) > 0.01 { self.fuse = f }
                guard gone >= wait else { continue }
                if self.words.isEmpty {
                    self.quiet = nil; self.reading = false; self.listening = false; self.level = 0; await self.listener.cancel()
                    // The question is still there, with how to answer it. Nothing covers it up.
                    if !self.askedSomething { self.note = "No rush. When you're ready, hold \(self.keyChoice.label) and talk for as long as you like." }
                } else { self.finish(Patience.finished(self.words, untilDone: self.waitForDone) != nil ? "said done" : "quiet for \(String(format: "%.1f", wait))s") }
                return
            }
        }
    }
    /// The button at the top of the screen: one click shows it, another puts it away. Work carries on either way.
    func toggle() { if shown { shown = false; typing = false; if listening { stop() }; if !brain.busy { speaker.stop() } } else { shown = true } }
    func type(_ t: String) { lastUsed = Date(); news = nil; showPlan = false; note = nil; pickUp = nil; typing = false; typedLast = Date(); speaker.stop(); speaker.getReady(); rest?.cancel(); brain.hear(t) }

    private func say(_ t: String, _ final: Bool) {
        if !final {
            caption?(t)
            // Out loud once per job, at the start. After that it shows and doesn't tell, so it isn't always talking over the work.
            if !listening, spokeFor != brain.startedAt || brain.startedAt == nil { spokeFor = brain.startedAt; speaker.murmur(t) }
            return
        }
        shown = true                        // an answer or a question is worth showing
        if listening { return }             // never talk over them, or into the open microphone
        // When it asks her something, it listens for the answer. The microphone is on this Mac only and closes by itself.
        let expects = brain.question != nil || t.hasSuffix("?")
        lastUsed = Date()
        // A soft sound, so they can look away: one for finished, another for "I need you".
        let needs = brain.question != nil || t.hasSuffix("?")
        if needs || !brain.steps.isEmpty, let s = NSSound(named: needs ? "Ping" : "Glass") { s.volume = 0.35; s.play() }
        // In a back-and-forth by typing, the cursor is ready for the next answer.
        let theirs = brain.question?.theirPart == true       // their hands are busy somewhere else, so keep out of the way
        if expects, !theirs, !typing, Date().timeIntervalSince(typedLast) < 25 { startTyping() }
        if theirs, typing { typing = false }
        talking = talksBack
        speaker.say(t) { [weak self] in
            self?.talking = false
            guard let self, expects, !theirs, !self.mostlyTypes, !self.listening, !self.typing, self.talksBack, self.playing != nil || Listener.hasMicrophone && Listener.microphoneAllowed else { return }
            self.handsFree = true; self.listen(); if self.listening { self.reading = true }
        }
        settle()
    }
    /// An answer stays up until the next chat, or until it is closed. Only small notes from the app fade by themselves.
    func settle() {
        rest?.cancel()
        guard let note else { return }
        let read = max(9, Patience.reading(note) + 3)
        rest = Task { [weak self] in
            try? await Task.sleep(for: .seconds(read))
            guard !Task.isCancelled, let self, !self.listening, !self.typing, !self.speaker.isSpeaking else { return }
            self.note = nil
        }
    }
    func stop() { if !brain.busy, let j = brain.studio.job { brain.studio.cancel(); brain.announce("Okay, I stopped making it.", about: j.title); return }; speaker.stop(); micOff(); brain.stop(); settle() }

    // MARK: Picking up where they left off

    private func offerToPickUp() {
        guard let d = brain.memory.leftOffDate, !Calendar.current.isDateInToday(d), Date().timeIntervalSince(d) < 7 * 86400 else { return }
        let today = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        guard store.double(forKey: "offered") < today else { return }
        store.set(today, forKey: "offered")
        let j = brain.memory.jobs.first { $0.open }, s = j.map { "\($0.name): \($0.state)" + ($0.next.isEmpty ? "" : " Next: \($0.next)") } ?? brain.memory.leftOff
        if !s.isEmpty { pickUp = s }
    }
    func takePickUp(_ yes: Bool) { let had = pickUp != nil; pickUp = nil; if yes && had { brain.hear("Let's pick up where we left off.") } }
}
