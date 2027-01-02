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
    var openMenu: (() -> Void)?, openVoices: (() -> Void)?, openSetup: (() -> Void)?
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
    var lastUsed = Date.distantPast
    @Published var draftWaiting = false
    /// What is in the box. It can hold what they typed, and what they said before they started typing, in order. Talking again adds to it.
    @Published var draft = ""
    /// They went to look something up or copy it, so quiet doesn't mean finished until then.
    var busyUntil = Date.distantPast
    /// Pictures and files they are giving it.
    let hand = Handing()
    /// They muted the microphone in the middle of their turn. Nothing ends until they come back.
    @Published private var micMuted = false
    var muted: Bool { listening && micMuted }
    func muteMic() {
        guard listening else { return }
        if byItself { micOff(); return }        // they'd rather it didn't listen at all
        let on = !muted
        guard listener.mute(on) else { finish("the microphone didn't come back"); return }
        micMuted = on; level = 0; wave = wave.map { _ in 0 }; lastWord = Date(); lastSound = Date(); fuse = 0; Report.note(on ? "microphone muted" : "microphone unmuted")
    }
    /// Its voice, on or off, at any moment. It stops in the middle of a word, and stays off until they turn it back on.
    func muteVoice() { if talksBack { hush(); talksBack = false } else { talksBack = true } }
    /// Opens the folder with the last thing it filed picked out.
    func showWhere() { if let u = brain.filing.latest.flatMap(brain.filing.place) { Filing.reveal(u) } else { note = "It isn't there anymore. You may have moved it or put it in the Trash." } }
    /// Something it made is on its way to their Canva.
    @Published private(set) var toCanva = false
    func editInCanva(_ m: Studio.Made) {
        guard !toCanva else { return }
        toCanva = true; note = nil
        Task { let r = await brain.studio.toCanva(m.title); toCanva = false; if let u = r.place { if !brain.busy { brain.announce(r.say, about: m.title) }; brain.show(u) } else { note = r.say } }
    }
    /// The window for picking a file is open.
    var choosing = false
    /// Adding a picture takes a moment, so the wait for them to go on starts over.
    func gaveTime() { if listening { lastWord = Date() } }
    /// A reminder, a brief, or something found on the side, waiting to be read.
    @Published var arrived: Arrival?
    var incoming: [Arrival] = [], handing: Task<Void, Never>?, connectWatch: Task<Void, Never>?
    @Published var connecting: String?
    /// An account worth connecting, offered under an answer it would have made quicker.
    @Published var suggested: Connections.Known?
    @Published var pickUp: String?          // yesterday's work, offered once a day
    @Published var keyChoice: HotKey.Choice { didSet { store.set(keyChoice.rawValue, forKey: "key"); if !key.use(keyChoice) { note = "Another app is already using \(keyChoice.label). Pick different ones in Settings." } } }
    @Published var talksBack: Bool { didSet { store.set(talksBack, forKey: "talksBack"); speaker.isOn = talksBack; if !talksBack { speaker.stop(); chatVoice?.close() } } }

    /// "mac", or the name of a ChatGPT voice.
    @Published var voice: String { didSet { store.set(voice, forKey: "voice"); useVoice() } }
    private var chatVoice: ChatVoice?

    private let store = UserDefaults.standard
    /// In hands-free listening, how close it is to answering, from 0 to 1. Talking puts it back to 0.
    @Published private(set) var fuse = 0.0
    @Published private(set) var holdingKey = false
    /// It used to keep the Mac and its screen on all day, so they could walk up and use it. But a Mac that's asleep wakes at a touch with Freebird still open,
    /// and one that never goes dark never locks. Now it stays up for a reason, and rests the rest of the time.
    @Published var staysOn: Awake.Stay { didSet { store.set(staysOn.rawValue, forKey: "staysOn"); stayOn() } }
    private let on = Awake("Freebird is waiting for something")
    /// Why the Mac is being kept on right now, in plain words, or nothing when it may rest.
    @Published private(set) var upFor: String?
    private func stayOn() {
        let next = brain.routines.awaited, soon = next?.next?.timeIntervalSinceNow, aside = brain.errands.going.first, talking = listening && !micMuted || speaker.isSpeaking
        on.set(Awake.need(staysOn, talking: talking, aside: aside != nil, soon: soon, onBattery: Awake.onBattery, idle: Awake.idle))
        let why = brain.awake.isOn || brain.studio.job != nil ? "I'm in the middle of something" : !on.isOn ? nil : talking ? "we're talking" : aside.map { "I'm looking something up: \($0.title)" }
            ?? soon.flatMap { $0 < 3600 ? next.map { "\($0.title), \(Routines.moment($0.next!))" } : nil } ?? "it's plugged in"
        if why != upFor { upFor = why }
    }
    /// The microphone is really on.
    @Published private(set) var hearing = false
    /// ChatGPT hears the recording of a request, not just the Mac's guess at the words.
    @Published var sendsVoice: Bool { didSet { store.set(sendsVoice, forKey: "sendsVoice"); brain.mayHear = sendsVoice; listener.keepsTape = sendsVoice } }
    /// It asked something and is listening for the answer, but they haven't said anything yet. They are probably reading, so the question stays put.
    @Published private(set) var reading = false
    /// The microphone came on by itself, because it had asked them something. `Ears` decides when it may, and whether what it heard was them.
    @Published private(set) var byItself = false
    enum Doubt { case cantTell, needsClick }
    /// Why the microphone went off without an answer, when they might be wondering. The question is still up.
    @Published private(set) var doubt: Doubt?
    /// They are back at the Mac after a while, and it was still waiting.
    @Published private(set) var cameBack = false
    @Published var listensForAnswers: Bool { didSet { store.set(listensForAnswers, forKey: "listensForAnswers"); if !listensForAnswers, byItself { micOff() } } }
    private var talkedAt = Date.distantPast, inARow = 0, usual: Ears.Sound?, door: Task<Void, Never>?
    /// The size they picked. It starts out big: someone new needs to see the words and the steps, and that is what makes them trust it.
    @Published var compact: Bool { didSet { if !solid { store.set(compact, forKey: "compact") } } }
    /// What was on the card when they made it small even though it was asking. Only that one thing stays small. Anything new opens it again.
    @Published private var tucked: String?
    /// macOS is asking whether Freebird may use the microphone.
    @Published private(set) var askingMac = false
    /// They finished talking and the last words are still being worked out. Without this the card would jump back to how it was, as if nobody heard.
    @Published private(set) var gotIt = false
    /// One thing they could ask for, offered at a quiet moment.
    @Published private(set) var idea: String?
    @Published var offersIdeas: Bool { didSet { if !solid { store.set(offersIdeas, forKey: "offersIdeas") }; if !offersIdeas { idea = nil } } }
    private let ideas = Ideas()
    private var unsure: Task<Void, Never>?
    @Published var waitForDone: Bool { didSet { store.set(waitForDone, forKey: "waitForDone") } }
    /// For testing without using the plan: says what it would have sent, and doesn't send it.
    var rehearsal: ((String) -> Void)?
    private var spokeFor: Date?
    private var lastWord = Date(), lastSound = Date(), letGo: Task<Void, Never>?, playing: URL?
    private var holding: Task<Void, Never>?, typedLast = Date.distantPast
    private var pressed = Date.distantPast, handsFree = false, began = Date.distantPast
    private var quiet: Task<Void, Never>?
    var bag = Set<AnyCancellable>()

    init(brain given: Brain? = nil) {
        brain = given ?? Brain()
        keyChoice = HotKey.Choice(rawValue: UserDefaults.standard.string(forKey: "key") ?? "") ?? .controlSpace
        talksBack = UserDefaults.standard.object(forKey: "talksBack") as? Bool ?? true
        voice = UserDefaults.standard.string(forKey: "voice") ?? "marin"
        mostlyTypes = UserDefaults.standard.bool(forKey: "mostlyTypes")
        waitForDone = UserDefaults.standard.bool(forKey: "waitForDone")
        listensForAnswers = UserDefaults.standard.object(forKey: "listensForAnswers") as? Bool ?? false      // nobody should wonder whether it is listening
        // Before, it was on for everyone. Only someone who turned it on themselves keeps it.
        staysOn = UserDefaults.standard.string(forKey: "staysOn").flatMap(Awake.Stay.init) ?? (UserDefaults.standard.object(forKey: "keepsMacOn") as? Bool == true ? .pluggedIn : .working)
        compact = UserDefaults.standard.bool(forKey: "compact")
        offersIdeas = UserDefaults.standard.object(forKey: "offersIdeas") as? Bool ?? true
        sendsVoice = UserDefaults.standard.object(forKey: "sendsVoice") as? Bool ?? true
        if given == nil, brain.memory.takeWaitRule() { waitForDone = true }
        speaker.isOn = talksBack
        brain.mayHear = sendsVoice; listener.keepsTape = sendsVoice; Listener.sweepTapes()
        useVoice()
        brain.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &bag)
        brain.studio.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &bag)
        brain.onRested = { [weak self] in self?.rested($0) }; if given == nil { brain.watchForRest() }
        brain.$phase.removeDuplicates().sink { [weak self] p in if p == .done { Task { try? await Task.sleep(for: .milliseconds(200)); self?.maybeSuggest() } } }.store(in: &bag)
        brain.onShow = { [weak self] in self?.brain.show($0) }
        brain.studio.onDone = { [weak self] made, words, then in self?.finishedMaking(made, words, then) }
        listener.onWords = { [weak self] heard in guard let self else { return }; let w = Patience.real(heard); if w != self.words { self.lastWord = Date() }; self.words = w; if !w.isEmpty { self.reading = false; self.idea = nil } else if self.byItself { self.reading = true } }
        listener.onLevel = { [weak self] l in guard let self else { return }; self.level = self.level * 0.6 + l * 0.4; self.wave.removeFirst(); self.wave.append(self.level); if l > 0.42 { self.lastSound = Date() } }
        listener.onReady = { [weak self] in
            guard let self else { return }
            self.hearing = true; self.askingMac = false; self.lastWord = Date(); Report.note("microphone on after \(String(format: "%.2f", Date().timeIntervalSince(self.began)))s")
            if let s = NSSound(named: "Tink") { s.volume = 0.25; s.play() }
        }
        brain.onWriting = { [weak self] in self?.speaker.getReady() }       // so the voice is there when the words are
        brain.onNeedsThem = { [weak self] in self?.doubt = .needsClick }
        brain.onWaitForDone = { [weak self] on in self?.waitForDone = on }
        brain.log = { Report.note($0.hasPrefix("TOOL") || $0.hasPrefix("SAYS") ? String($0.prefix(18)) : $0) }
        brain.onVoiceSwitch = { [weak self] on in self?.talksBack = on }
        brain.onSay = { [weak self] t, final in self?.say(t, final) }
        key.onDown = { [weak self] in MainActor.assumeIsolated { self?.keyDown() } }
        key.onUp = { [weak self] in MainActor.assumeIsolated { self?.keyUp() } }
    }
    func turnOn() {
        // They walked away, or closed the lid. Nobody should come back to a microphone that is still on.
        DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.theyLeft(true) } }
        for (n, sure) in [(NSWorkspace.screensDidSleepNotification, false), (NSWorkspace.willSleepNotification, true), (NSWorkspace.sessionDidResignActiveNotification, true)] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.theyLeft(sure) } }
        }
        key.use(keyChoice)
        if voice == "mac", talksBack { Task { [weak self] in try? await Task.sleep(for: .seconds(2)); self?.speaker.readyMac() } }      // so the first line doesn't wait for it
        Task {
            try? await brain.connect()
            let speech = (try? await Listener.prepare()) != nil
            Status.save(brain, speech: speech)
        }
        offerToPickUp()
        Task { while true { stayOn(); try? await Task.sleep(for: .seconds(20)) } }
        Task { while true { try? await Task.sleep(for: .seconds(20)); restingIdea() } }
        // Keeps the battery honest when the plan is used somewhere else, such as in ChatGPT itself.
        Task { while true { try? await Task.sleep(for: .seconds(300)); if shown, !brain.busy { await brain.refreshPlan() } } }
    }

    private func useVoice() {
        if voice == "mac" { chatVoice?.close(); chatVoice = nil } else if let c = chatVoice { c.voice = voice } else { chatVoice = ChatVoice(brain: brain, voice: voice) }
        speaker.natural = chatVoice; speaker.log = { [weak self] in self?.brain.log?($0) }
        chatVoice?.onSound = { [weak self] on in self?.sounding = on }; speaker.onSound = { [weak self] on in self?.sounding = on }
        chatVoice?.onChoppy = { [weak self] in
            guard let self, let c = self.chatVoice else { return }
            Report.note("VOICE resting for 10 minutes, too choppy"); self.speaker.rest(minutes: 10); c.close(); self.talking = false; self.sounding = false
        }
    }
    func tryVoice(_ v: String) {
        if !talksBack { talksBack = true }
        speaker.stop(); voice = v; trying = v; if v == "mac" { speaker.readyMac() }
        voiceTrouble = false; heardIt = false
        speaker.say("Hi, I'm Freebird. What can I do for you today?", patient: true) { [weak self] in
            guard let self, self.trying == v else { return }; self.trying = nil
            if !self.heardIt { self.voiceTrouble = true }
        }
    }
    /// Stops reading this one out loud. The words stay, and the voice stays on for next time.
    func hush() { speaker.stop(); talking = false; sounding = false }
    @Published private(set) var talking = false
    /// Sound is really coming out.
    @Published private(set) var sounding = false { didSet { if sounding { heardIt = true } } }
    private var heardIt = false
    /// The voice they just picked never made a sound. It used to say nothing about that.
    @Published private(set) var voiceTrouble = false
    /// A Siri voice is free and sounds far better, but it's set on a page nobody finds alone.
    func betterMacVoice() { voice = "mac"; if !talksBack { talksBack = true }; shown = true; type("Set this Mac up with a Siri voice, so you sound better without using my plan.") }
    func wordsOnly() { trying = nil; talksBack = false }

    // MARK: Talking

    private func keyDown() {
        // Let go for a second and pressed again: still the same thought.
        if let l = letGo { l.cancel(); letGo = nil; holdingKey = true; return }
        // It was already listening, so holding the key just means "wait for me".
        if muted { muteMic() }
        if listening && handsFree { theyTookOver(); reading = false; handsFree = false; holdingKey = true; fuse = 0; quiet?.cancel(); pressed = Date(); return }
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
    /// They started typing in the middle of talking, maybe something they'd rather not say out loud. What they said goes into the box first,
    /// and the microphone goes off until they click Talk again. Nothing is sent yet, and nothing is lost.
    func typeInstead() {
        guard listening else { return }
        let said = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !byItself, !said.isEmpty else { micOff(); typing = true; tucked = nil; return }
        quiet?.cancel(); letGo?.cancel(); letGo = nil; reading = false; listening = false; level = 0; fuse = 0; words = ""; typing = true; tucked = nil
        draft = draft.isEmpty ? said : said + " " + draft; Report.note("typing in the middle of talking")
        func swap(_ a: String, _ b: String) { if a != b, !b.isEmpty, let r = draft.range(of: a) { draft.replaceSubrange(r, with: b) } }
        Task {
            let all = Patience.real(await listener.finish()), best = all.isEmpty ? said : all; swap(said, best)
            if let b = await brain.hearAgain(best, listener.takeTape()) { swap(best, b) }
        }
    }
    func startTyping() {
        shown = true; quiet?.cancel()
        if listening, !words.isEmpty, !byItself { typeInstead(); focusAsk += 1; return }
        micOff()
        typing = true; tucked = nil; focusAsk += 1; helpIfUnsure()
    }
    /// Stops listening without taking anything they said as an answer.
    func micOff() { quiet?.cancel(); reading = false; byItself = false; if listening { listening = false; level = 0; Task { await listener.cancel() } } }
    /// One of the buttons under a question.
    func press(_ a: String) { micOff(); speaker.stop(); note = nil; tucked = nil; settled(); inARow = 0; brain.answer(a) }
    /// A button that says something for them. The same as if they had said it.
    func reply(_ t: String) { micOff(); speaker.stop(); clear(); inARow = 0; lastUsed = Date(); speaker.getReady(); brain.hear(t) }
    /// Takes the small things off the card, because something new is starting.
    private func clear() { settled(); suggested = nil; note = nil; news = nil; pickUp = nil; idea = nil; showPlan = false; typing = false; tucked = nil }
    private var askedSomething: Bool { brain.question != nil || brain.phase == .done && Quick.asks(brain.saying) }

    // MARK: Ideas

    private var frontApp: String? { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    /// They opened it and then didn't say or type anything. That is the moment a suggestion helps.
    private func helpIfUnsure() {
        unsure?.cancel(); guard offersIdeas, open, idea == nil else { return }
        unsure = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, let self, self.idea == nil, !self.brain.busy, !self.askedSomething, !self.brain.gettingToKnow, self.brain.studio.job == nil, self.note == nil, self.pickUp == nil,
                  self.typing && !self.draftWaiting || self.live && self.hearing && self.words.isEmpty else { return }
            self.idea = self.ideas.next(for: self.frontApp)
        }
    }
    private func restingIdea() {
        guard offersIdeas, shown, !compact, idea == nil, brain.phase == .resting, !listening, !typing, note == nil, news == nil, pickUp == nil, update == nil, brain.studio.job == nil, (brain.energy?.least ?? 100) > 20,
              Awake.idle < 30, !Awake.isLocked, !brain.memory.isNew, ideas.isGoodMoment(app: frontApp, lastUsed: lastUsed) else { return }
        idea = ideas.next(for: frontApp)
    }
    func tryIdea() { guard let i = idea else { return }; ideas.liked(); reply(i) }
    func dropIdea() { ideas.passed(); idea = nil }

    // MARK: Pictures and testing
    var openTalk: (() -> Void)?
    func pretendReading() { listening = true; hearing = true; reading = true; byItself = true }
    func pretendHolding(_ w: String) { pretendListening(w); holdingKey = true; fuse = 0 }
    func pretendMacAsks() { listening = true; askingMac = true }
    func pretendGotIt(_ w: String) { words = w; gotIt = true }
    func pretendIdea(_ i: String) { idea = i }
    /// True when the box should have the keyboard. After a tap it listens and is ready for typing, whichever comes first.
    /// Not when it came on by itself, because they may be typing somewhere else.
    var wantsKeyboard: Bool { typing || listening && handsFree && !byItself && open }

    // MARK: Big or small

    /// It can't go on without them, or something went wrong. The small card opens for these by itself, and goes back after.
    var needsThem: Bool { arrived != nil || brain.question != nil || asksBack || brain.phase == .trouble || pickUp != nil || showPlan || askingMac || needsSetup }
    private var need: String { brain.question.map { "\($0.shown.timeIntervalSinceReferenceDate)" } ?? pickUp ?? brain.saying }
    var open: Bool { !compact || typing || draftWaiting && tucked == nil || needsThem && tucked != need }
    /// The tab on top of the card.
    func resize() {
        if open { compact = true; tucked = needsThem || draftWaiting ? need : nil; typing = false; showPlan = false }
        else if needsThem || draftWaiting, tucked != nil { tucked = nil } else { compact = false }
    }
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
    lazy var openFile: (String) -> Void = { [weak self] in self?.brain.show(URL(fileURLWithPath: $0)) }
    /// Plays a recording through the real listening screen, for a Mac with no microphone.
    func pretendToHear(_ f: URL) { playing = f; handsFree = true; listen() }
    /// Uses these recordings for the next answers, one after another, instead of the microphone.
    func pretendToAnswer(_ f: [URL]) { answers = f; if !listening { playing = answers.isEmpty ? playing : answers.removeFirst() } }
    private var answers: [URL] = []
    /// As if they had just asked for something out loud, close to the Mac.
    func pretendTheyTalked() { talkedAt = Date(); usual = .init(talking: -25, room: -60) }
    func pretendDoubt(_ d: Doubt) { doubt = d }
    func pretendBack() { cameBack = true }
    /// Presses and lets go of the talk key at these times, for testing.
    func pretendToPress(_ times: [Double]) {
        for (i, s) in times.enumerated() { Task { try? await Task.sleep(for: .seconds(s)); if i % 2 == 0 { self.keyDown() } else { self.keyUp() } } }
    }
    /// For pictures of the app only.
    func pretendTalking() { sounding = true }
    func pretendListening(_ w: String, quiet: Double = 0) { listening = true; hearing = true; words = w; fuse = quiet; wave = (0..<36).map { 0.25 + 0.6 * abs(sin(Double($0) * 0.55)) } }
    func imDone() { if listening { finish("clicked done") } }
    func tapOrb() { if listening, reading { theyTookOver(); reading = false; lastWord = Date(); waitForQuiet() } else if listening { finish("clicked the button") } else { handsFree = true; listen() } }

    private func listen() {
        guard !listening else { return }
        if !byItself { brain.noticeMouse() }
        shown = true; lastUsed = Date(); news = nil; settled()
        speaker.stop(); note = nil; pickUp = nil; showPlan = false; gotIt = false
        guard playing != nil || Listener.hasMicrophone else { startTyping(); note = ListenError.noMicrophone.errorDescription; return }
        typing = false; words = ""; reading = false; micMuted = false; listening = true; began = Date(); lastWord = Date(); lastSound = Date(); fuse = 0; hearing = false; Report.note("listening, \(holdingKey ? "holding the key" : "hands free")"); wave = wave.map { _ in 0 }
        speaker.getReady(); if handsFree, !byItself { helpIfUnsure() }
        let recording = playing
        Task {
            let asking = playing == nil && !Listener.microphoneAllowed; askingMac = asking; defer { askingMac = false }
            do {
                if try await listener.start(vocabulary: brain.memory.vocabulary, playing: recording, byItself: byItself ? usual : nil) { if byItself { waitForAnswer() } else if handsFree { waitForQuiet() } }
                else if asking, Listener.microphoneAllowed { note = "Thank you! Now hold \(keyChoice.label) and talk." }      // they let go to click Allow
            }
            catch { if byItself { micOff() } else { startTyping(); note = error.localizedDescription } }
        }
    }
    private func finish(_ why: String) {
        let alone = byItself; byItself = false
        quiet?.cancel(); letGo?.cancel(); letGo = nil; gotIt = !words.isEmpty; idea = nil; tucked = nil; reading = false; listening = false; level = 0; fuse = 0
        let since = began, knew = playing != nil || Listener.microphoneAllowed; if !answers.isEmpty { playing = answers.removeFirst() }
        Task {
            defer { gotIt = false; if let left = listener.takeTape() { try? FileManager.default.removeItem(at: left) } }
            let all = Patience.real(await listener.finish()), t = Patience.finished(all, untilDone: waitForDone) ?? all
            Report.note("heard \(all.split(separator: " ").count) words in \(String(format: "%.1f", Date().timeIntervalSince(since)))s, ended because: \(why)")
            if !knew { return }         // still answering the Mac's own question about the microphone
            if alone {
                // Whatever isn't clearly theirs is already gone, and so is the recording of it.
                if t.isEmpty { words = ""; if all.isEmpty { doubt = .cantTell }; return }
                inARow += 1; talkedAt = Date()
            } else if !t.isEmpty { inARow = 0; talkedAt = Date(); usual = Ears.learn(usual, listener.sound) }
            if !alone { hand.heard(t) }        // the TV can't add a picture
            // Part of it was typed, so what they just said goes after that, and it is all one message.
            let typed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            if !typed.isEmpty, !alone {
                let tape = listener.takeTape(), said = await brain.hearAgain(t, tape) ?? t, whole = said.isEmpty ? typed : typed + " " + said
                draft = ""; words = ""; if let rehearsal { rehearsal(whole) } else { brain.hear(whole, names: listener.nameHints, began: since, gave: hand.send()) }; return
            }
            if t.isEmpty, !all.isEmpty, brain.question?.theirPart == true { brain.hear("done") }        // "I'm done" is the answer here
            else if t.isEmpty, !all.isEmpty { note = nil }          // only said "done"
            else if t.isEmpty { note = "I didn't catch that. Take your time, then hold \(keyChoice.label) and tell me." }
            else if let rehearsal { rehearsal(t) }
            else { brain.hear(t, names: listener.nameHints, began: since, tape: listener.takeTape(), byItself: alone, gave: alone ? [] : hand.send()) }
            words = ""
        }
    }

    // MARK: Listening by itself

    /// It asked something and has stopped talking. In the middle of a conversation it listens for the answer. Otherwise the card says it's their turn, and the microphone stays off.
    private func listenForAnswer(_ asked: String) {
        guard !mostlyTypes, !listening, !typing, talksBack, playing != nil || Listener.hasMicrophone && Listener.microphoneAllowed else { return }
        var m = Ears.Moment(talked: Date().timeIntervalSince(talkedAt), touched: Awake.touched(notCounting: brain.hands.lastTouch), sound: usual)
        m.inARow = inARow; m.wanted = listensForAnswers; m.needsThem = brain.question != nil || Ears.needsThem(asked); m.locked = brain.isLocked(); m.beside = brain.inBackground
        if Ears.whyNot(m) == nil, playing == nil { (m.onACall, m.playing) = Ears.around(voice: chatVoice != nil) }
        if let no = Ears.whyNot(m) { brain.log?("WAITS for them: \(no)"); return }
        handsFree = true; byItself = true; listen()
        if listening { reading = true } else { byItself = false }
    }
    /// Goes off again soon if nobody close by says anything, and right away if it can't tell who was talking.
    private func waitForAnswer() {
        let window = Ears.window(brain.saying); quiet?.cancel()
        quiet = Task { [weak self] in
            while true {
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled, let self, self.listening, self.byItself, let e = self.listener.glance else { return }
                let wait = Patience.seconds(heard: e.words, yesNo: false, gettingToKnow: self.brain.gettingToKnow, untilDone: self.waitForDone)
                let n = Ears.next(e, on: Date().timeIntervalSince(self.began), gone: Date().timeIntervalSince(self.lastWord), window: window, patience: wait)
                let f = e.words.isEmpty ? 0 : max(0, min(1, (n.still - 1.2) / max(0.1, wait - 1.2))); if abs(f - self.fuse) > 0.01 { self.fuse = f }
                switch n.next {
                case .listen: continue
                case .answered: self.finish("answered"); return
                case .cantTell: self.giveUp(.cantTell, "someone talked, but it couldn't tell who"); return
                case .nobody: self.giveUp(nil, "nobody answered"); return
                }
            }
        }
    }
    private func giveUp(_ d: Doubt?, _ why: String) { brain.log?("MICROPHONE off by itself after \(Int(Date().timeIntervalSince(began)))s: \(why)"); words = ""; micOff(); doubt = d; if !answers.isEmpty { playing = answers.removeFirst() } }
    /// They clicked Talk or held the key while it was already listening. From here on it's theirs, and it waits as long as it always does.
    private func theyTookOver() { guard byItself else { return }; byItself = false; quiet?.cancel(); listener.theyTookOver() }
    /// A screen can also go dark on someone who clicked Talk and is still talking. Their words are never thrown away.
    private func theyLeft(_ sure: Bool) { guard listening, sure || byItself || Date().timeIntervalSince(lastWord) > 10 else { return }; brain.log?("MICROPHONE off, they left"); words = ""; micOff() }
    private func settled() { doubt = nil; cameBack = false }
    /// The question waits as long as it takes. If they were gone a good while, one soft sound when they're back, and only once.
    private func watchForReturn() {
        let what = need, asked = Date(); door?.cancel()
        door = Task { [weak self] in
            var d = Ears.Return()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, let self, self.brain.question != nil || self.asksBack, self.need == what else { return }
                guard d.isBack(idle: min(Date().timeIntervalSince(asked), Awake.touched(notCounting: self.brain.hands.lastTouch)), locked: self.brain.isLocked()), !self.listening else { continue }
                self.doubt = nil; self.cameBack = true; self.shown = true
                if let s = NSSound(named: "Ping") { s.volume = 0.25; s.play() }
                return
            }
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
                if self.muted || Date() < self.busyUntil && !self.words.isEmpty { self.lastWord = Date(); self.lastSound = Date(); if self.fuse != 0 { self.fuse = 0 }; continue }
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
    func toggle() { if shown { shown = false; typing = false; if listening { if byItself { micOff() } else { stop() } }; if !brain.busy { speaker.stop() } } else { shown = true } }
    func type(_ t: String) { lastUsed = Date(); clear(); typedLast = Date(); talkedAt = .distantPast; speaker.stop(); speaker.getReady(); brain.hear(t, gave: hand.send()) }

    private func say(_ t: String, _ final: Bool) {
        if !final {
            caption?(t)
            // Out loud once per job, at the start. After that it shows and doesn't tell, so it isn't always talking over the work.
            if !listening, spokeFor != brain.startedAt || brain.startedAt == nil { spokeFor = brain.startedAt; speaker.murmur(t) }
            return
        }
        shown = true                        // an answer or a question is worth showing
        settled(); if brain.question != nil || Quick.asks(t) { watchForReturn() }
        if byItself { micOff() }            // it was listening for the answer to something else
        if listening { return }             // never talk over them, or into the open microphone
        let expects = brain.question != nil || Quick.asks(t)
        lastUsed = Date()
        // A soft sound, so they can look away: one for finished, another for "I need you".
        let needs = brain.question != nil || Quick.asks(t)
        if needs || !brain.steps.isEmpty, let s = NSSound(named: needs ? "Ping" : "Glass") { s.volume = 0.35; s.play() }
        // In a back-and-forth by typing, the cursor is ready for the next answer.
        let theirs = brain.question?.theirPart == true       // their hands are busy somewhere else, so keep out of the way
        if expects, !theirs, !typing, Date().timeIntervalSince(typedLast) < 25 { startTyping() }
        if theirs, typing { typing = false }
        talking = talksBack
        // The first few times it also says to click, because people answer out loud and the microphone is off for these.
        var cue = ""; if brain.question != nil, !theirs, talksBack, store.integer(forKey: "saidToClick") < 5 { store.set(store.integer(forKey: "saidToClick") + 1, forKey: "saidToClick"); cue = " Click yes or no." }
        speaker.say(t, adding: cue) { [weak self] in
            self?.talking = false
            if expects, !theirs { self?.listenForAnswer(t) }
        }
    }
    // Nothing on the card fades by itself, not even a small note. It goes when they talk, type, click a button, or close it.
    func stop() { if !brain.busy, let j = brain.studio.job { brain.studio.cancel(); brain.announce("Okay, I stopped making it.", about: j.title); return }; speaker.stop(); micOff(); brain.stop() }

    // MARK: Picking up where they left off

    private func offerToPickUp() {
        guard let d = brain.memory.leftOffDate, !Calendar.current.isDateInToday(d), Date().timeIntervalSince(d) < 7 * 86400 else { return }
        let today = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        guard store.double(forKey: "offered") < today else { return }
        store.set(today, forKey: "offered")
        let j = brain.memory.jobs.first { $0.open }, s = j.map { "\($0.name): \($0.state)" + ($0.next.isEmpty ? "" : " Next: \($0.next)") } ?? brain.memory.leftOff
        if !s.isEmpty { pickUp = s }
    }
    func takePickUp(_ yes: Bool) { let had = pickUp != nil, want = pickUpAsk; pickUp = nil; pickUpAsk = nil; if yes && had { brain.hear(want ?? "Let's pick up where we left off.") } }
    /// The plan has filled up again. Brings back what they wanted, and asks before starting.
    private var pickUpAsk: String?
    private func rested(_ want: String) {
        Task {
            while brain.busy || brain.question != nil || listening || speaker.isSpeaking || typing { try? await Task.sleep(for: .seconds(2)) }
            pickUpAsk = want; pickUp = "I'm rested and ready to go again. You asked me: “\(want)” Should I do it now?"; shown = true
            NSSound(named: "Ping")?.play()
        }
    }
}
