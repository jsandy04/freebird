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
    @Published var typing = false
    /// On screen or put away. The menu bar button and the talk key bring it back.
    @Published var shown = true
    var openMenu: (() -> Void)?, openVoices: (() -> Void)?
    /// The bird is sitting on the card. It leaves to work and comes home after.
    @Published var birdHome = true
    var caption: ((String) -> Void)?        // the chat bubble by the bird
    var solid = false                       // for drawing to image files, where glass can't show
    @Published var note: String?            // a short message from the app itself
    @Published var pickUp: String?          // yesterday's work, offered once a day
    @Published var keyChoice: HotKey.Choice { didSet { store.set(keyChoice.rawValue, forKey: "key"); if !key.use(keyChoice) { note = "Another app is using \(keyChoice.label). Pick a different one in the menu." } } }
    @Published var talksBack: Bool { didSet { store.set(talksBack, forKey: "talksBack"); speaker.isOn = talksBack; if !talksBack { speaker.stop(); chatVoice?.close() } } }

    /// "mac", or the name of a ChatGPT voice.
    @Published var voice: String { didSet { store.set(voice, forKey: "voice"); useVoice() } }
    private var chatVoice: ChatVoice?

    private let store = UserDefaults.standard
    private var pressed = Date.distantPast, handsFree = false, began = Date.distantPast
    private var quiet: Task<Void, Never>?, rest: Task<Void, Never>?
    private var bag = Set<AnyCancellable>()

    init(brain given: Brain? = nil) {
        brain = given ?? Brain()
        keyChoice = HotKey.Choice(rawValue: UserDefaults.standard.string(forKey: "key") ?? "") ?? .controlSpace
        talksBack = UserDefaults.standard.object(forKey: "talksBack") as? Bool ?? true
        voice = UserDefaults.standard.string(forKey: "voice") ?? "marin"
        speaker.isOn = talksBack
        useVoice()
        brain.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &bag)
        listener.onWords = { [weak self] w in self?.words = w; self?.waitForQuiet() }
        listener.onLevel = { [weak self] l in guard let self else { return }; self.level = self.level * 0.6 + l * 0.4; self.wave.removeFirst(); self.wave.append(self.level) }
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
    }

    private func useVoice() {
        if voice == "mac" { chatVoice?.close(); chatVoice = nil } else if let c = chatVoice { c.voice = voice } else { chatVoice = ChatVoice(brain: brain, voice: voice) }
        speaker.natural = chatVoice
    }
    func tryVoice(_ v: String) { voice = v; speaker.stop(); speaker.say("Hi, it's me. This is how I'd sound.") }

    // MARK: Talking

    private func keyDown() {
        if listening && handsFree { finish(); return }
        pressed = Date(); handsFree = false; listen()
    }
    /// Hold and let go, or just tap: a tap keeps listening until she stops talking.
    private func keyUp() {
        guard listening, !handsFree else { return }
        if Date().timeIntervalSince(pressed) > 0.4 { finish() } else { handsFree = true; waitForQuiet() }
    }
    /// Plays a recording through the listening screen, for a Mac with no microphone.
    func pretendToHear(_ f: URL) {
        shown = true; words = ""; listening = true
        Task { _ = try? await listener.transcribe(file: f, live: true); try? await Task.sleep(for: .seconds(1)); listening = false; note = words }
    }
    func tapOrb() { if listening { finish() } else { handsFree = true; listen() } }

    private func listen() {
        guard !listening else { return }
        shown = true
        speaker.stop(); rest?.cancel(); note = nil; pickUp = nil
        guard Listener.hasMicrophone else { typing = true; note = ListenError.noMicrophone.errorDescription; return }
        typing = false; words = ""; listening = true; began = Date(); wave = wave.map { _ in 0 }
        speaker.getReady()
        Task {
            let asking = !Listener.microphoneAllowed
            do {
                if try await listener.start(vocabulary: brain.memory.vocabulary) { if handsFree { waitForQuiet() } }
                else if asking, Listener.microphoneAllowed { note = "Thank you! Now hold \(keyChoice.label) and talk." }      // they let go to click Allow
            }
            catch { listening = false; typing = true; note = error.localizedDescription }
        }
    }
    private func finish() {
        quiet?.cancel(); listening = false; level = 0
        let since = began, knew = Listener.microphoneAllowed
        Task {
            let t = await listener.finish()
            if !knew { return }         // still answering the Mac's own question about the microphone
            if t.isEmpty { if brain.phase == .resting || brain.phase == .done { note = "I didn't catch that. Try again?" } } else { brain.hear(t, names: listener.nameHints, began: since) }
            words = ""; settle()
        }
    }
    /// Hands-free only: she has stopped talking when no new words come for a moment.
    private func waitForQuiet() {
        guard handsFree, listening else { return }
        quiet?.cancel()
        let wait = words.isEmpty ? 8.0 : 1.7
        quiet = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self, self.listening else { return }
            if self.words.isEmpty { self.quiet = nil; self.listening = false; self.level = 0; await self.listener.cancel(); self.settle() } else { self.finish() }
        }
    }
    /// The button at the top of the screen: one click shows it, another puts it away. Work carries on either way.
    func toggle() { if shown { shown = false; typing = false; if listening { stop() }; if !brain.busy { speaker.stop() } } else { shown = true } }
    func type(_ t: String) { note = nil; pickUp = nil; typing = false; speaker.stop(); speaker.getReady(); rest?.cancel(); brain.hear(t) }

    private func say(_ t: String, _ final: Bool) {
        if !final { caption?(t); if !listening { speaker.murmur(t) }; return }
        shown = true                        // an answer or a question is worth showing
        if listening { return }             // never talk over them, or into the open microphone
        // When it asks her something, it listens for the answer. The microphone is on this Mac only and closes by itself.
        let expects = brain.question != nil || t.hasSuffix("?")
        speaker.say(t) { [weak self] in
            guard let self, expects, !self.listening, !self.typing, self.talksBack, Listener.hasMicrophone, Listener.microphoneAllowed else { return }
            self.handsFree = true; self.listen()
        }
        settle()
    }
    /// An answer stays up until the next chat, or until it is closed. Only small notes from the app fade by themselves.
    func settle() {
        rest?.cancel()
        guard note != nil else { return }
        let read = 9.0
        rest = Task { [weak self] in
            try? await Task.sleep(for: .seconds(read))
            guard !Task.isCancelled, let self, !self.listening, !self.typing, !self.speaker.isSpeaking else { return }
            self.note = nil
        }
    }
    func stop() { speaker.stop(); if listening { quiet?.cancel(); listening = false; Task { await listener.cancel() } }; brain.stop(); settle() }

    // MARK: Picking up where they left off

    private func offerToPickUp() {
        guard let d = brain.memory.leftOffDate, !Calendar.current.isDateInToday(d), Date().timeIntervalSince(d) < 7 * 86400 else { return }
        let today = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
        guard store.double(forKey: "offered") < today else { return }
        store.set(today, forKey: "offered")
        let s = brain.memory.leftOff
        if !s.isEmpty { pickUp = s }
    }
    func takePickUp(_ yes: Bool) { let had = pickUp != nil; pickUp = nil; if yes && had { brain.hear("Let's pick up where we left off.") } }
}
