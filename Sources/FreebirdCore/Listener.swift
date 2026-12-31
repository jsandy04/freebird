import AVFoundation
import CoreAudio
import Speech

public enum ListenError: LocalizedError {
    case noMicrophone, noPermission, unavailable
    public var errorDescription: String? {
        switch self {
        case .noMicrophone: return "I can't find a microphone. You can type to me instead."
        case .noPermission: return "I'm not allowed to use the microphone yet. You can type to me, or allow it in Setup."
        case .unavailable: return "Speech isn't ready on this Mac yet. You can type to me instead."
        }
    }
}

/// Turns speech into text on this Mac. No audio leaves the computer, and it costs nothing.
/// Whether it may come on by itself, and whose voice it heard, is decided in `Ears`.
@MainActor
public final class Listener {
    /// One stretch of listening. Each has its own state, so a quick second press can never mix with the first,
    /// and one that was ended while it was still starting can never leave the microphone on.
    /// Holds what was said while the speech engine was still waking up, then passes everything on in order.
    private final class Intake: @unchecked Sendable {
        private let lock = NSLock(); private var early: [AVAudioPCMBuffer] = [], sink: ((AVAudioPCMBuffer) -> Void)?
        func take(_ b: AVAudioPCMBuffer) {
            lock.lock(); defer { lock.unlock() }
            if let sink { sink(b); return }
            guard early.count < 1500, let c = AVAudioPCMBuffer(pcmFormat: b.format, frameCapacity: b.frameLength), let from = b.floatChannelData, let to = c.floatChannelData else { return }
            c.frameLength = b.frameLength       // the microphone reuses its buffers, so keep a copy
            for ch in 0..<Int(b.format.channelCount) { to[ch].update(from: from[ch], count: Int(b.frameLength) * b.stride) }
            early.append(c)
        }
        func connect(_ s: @escaping (AVAudioPCMBuffer) -> Void) { lock.lock(); defer { lock.unlock() }; early.forEach(s); early = []; sink = s }
    }
    /// Keeps what was said long enough for ChatGPT to hear it too. Small, private, and deleted as soon as it has been used.
    final class Tape: @unchecked Sendable {
        static let start = "freebird-heard-"
        let url = FileManager.default.temporaryDirectory.appending(path: Tape.start + UUID().uuidString + ".wav")
        private let lock = NSLock(); private var file: AVAudioFile?, room: AVAudioFramePosition, went = false
        init?(_ f: AVAudioFormat, minutes: Double = 5) {
            room = AVAudioFramePosition(f.sampleRate * 60 * minutes)
            let how: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: f.sampleRate, AVNumberOfChannelsKey: f.channelCount, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
            guard let x = try? AVAudioFile(forWriting: url, settings: how, commonFormat: f.commonFormat, interleaved: f.isInterleaved) else { return nil }
            file = x; try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        }
        func add(_ b: AVAudioPCMBuffer) { lock.lock(); defer { lock.unlock() }; guard room > 0, let file else { return }; if (try? file.write(from: b)) != nil { room -= AVAudioFramePosition(b.frameLength); went = true } }
        /// The finished recording, or nil if there was nothing on it.
        func done() -> URL? { lock.lock(); defer { lock.unlock() }; file = nil; if went { return url }; try? FileManager.default.removeItem(at: url); return nil }
        func drop() { lock.lock(); defer { lock.unlock() }; file = nil; try? FileManager.default.removeItem(at: url) }
        /// Anything left behind by a crash.
        static func sweep() { let d = FileManager.default.temporaryDirectory; for f in (try? FileManager.default.contentsOfDirectory(atPath: d.path)) ?? [] where f.hasPrefix(start) { try? FileManager.default.removeItem(at: d.appending(path: f)) } }
    }
    /// How loud it was, moment by moment. When the microphone came on by itself it also holds the sound, in memory only: nothing is written down
    /// until it's clear they were the one talking, and until then it keeps just the last two seconds.
    private final class Notes: @unchecked Sendable {
        private let lock = NSLock(), usual: Ears.Sound?; private var track = Ears.Track(), held: [(from: Double, sound: AVAudioPCMBuffer)] = [], close = false
        init(_ usual: Ears.Sound?) { self.usual = usual }
        var now: Ears.Track { lock.lock(); defer { lock.unlock() }; return track }
        func add(_ b: AVAudioPCMBuffer) {
            lock.lock(); defer { lock.unlock() }
            let from = track.length, all = Int(b.frameLength), parts = max(1, (all + 256) / 512)
            for i in 0..<parts { let a = all * i / parts, z = all * (i + 1) / parts; if z > a { let d = Listener.decibels(b, a..<z); if let usual, d >= usual.trailing { close = true }; track.add(d, seconds: Double(z - a) / b.format.sampleRate) } }
            guard usual != nil else { return }
            held.append((from, b)); if !close { while let f = held.first, track.length - f.from > 2 { held.removeFirst() } }
        }
        /// Only the stretch where they were talking.
        func tape(from: Double, to: Double) -> Tape? {
            lock.lock(); defer { lock.unlock() }
            let part = held.filter { $0.from + Double($0.sound.frameLength) / $0.sound.format.sampleRate > from - 0.4 && $0.from < to + 0.4 }; held = []
            guard let f = part.first?.sound.format, let t = Tape(f) else { return nil }
            part.forEach { t.add($0.sound) }; return t
        }
    }
    /// Whether to keep a recording for ChatGPT to hear.
    public var keepsTape = false
    /// The recording of what was just said. Whoever takes it deletes it.
    public private(set) var tape: URL?
    public func takeTape() -> URL? { defer { tape = nil }; return tape }
    public static func sweepTapes() { Tape.sweep() }

    private final class Session {
        var tape: Tape?
        let intake = Intake(); var cancelled = false, connected = false
        var engine: AVAudioEngine?, analyzer: SpeechAnalyzer?, feed: AsyncStream<AnalyzerInput>.Continuation?
        var reader: Task<Void, Never>?, nameReader: Task<String, Never>?
        var settled = "", guess = "", names: [String] = []
        /// How they usually sound, if the microphone came on by itself. Then only words from someone that close count.
        let usual: Ears.Sound?, notes: Notes
        var words: [Ears.Word] = [], latest: Ears.Word?, onPurpose: Double?
        init(_ usual: Ears.Sound? = nil) { self.usual = usual; notes = Notes(usual) }
        var picked: Ears.Heard? { usual.map { Ears.pick(words, guess: latest, notes.now, usual: $0, onPurpose: onPurpose) } }
        var heard: String { picked?.words ?? (settled + guess).trimmingCharacters(in: .whitespacesAndNewlines) }
        func stopHearing() { engine?.inputNode.removeTap(onBus: 0); engine?.stop(); engine = nil }
        func closeMicrophone() { stopHearing(); feed?.finish(); feed = nil }
    }
    private var now: Session?
    public var isListening: Bool { now != nil }
    /// True only while the microphone is really on.
    public var microphoneIsOn: Bool { now?.engine != nil && !muted }
    /// Muted in the middle of their turn. What they said so far is kept, and the microphone is really off, so the orange dot goes away too.
    public private(set) var muted = false
    /// False if the microphone couldn't come back on, such as when it was unplugged.
    public func mute(_ on: Bool) -> Bool {
        guard let s = now, on != muted else { return true }
        if let e = s.engine { if on { e.pause() } else { do { try e.start() } catch { return false } } }
        muted = on; return true
    }
    /// The microphone is really on, so this is the moment to start talking.
    public var onReady: (() -> Void)?
    /// Everything heard so far, updated as they talk.
    public var onWords: ((String) -> Void)?
    /// Loudness from 0 to 1, for the moving bars.
    public var onLevel: ((Double) -> Void)?
    /// Names from their notes that the second engine heard and the first one spelled differently.
    public private(set) var nameHints: [String] = []
    /// How they sounded the last time they turned the microphone on themselves.
    public private(set) var sound: Ears.Sound?
    /// While it listens by itself: what it has from them so far, and whether it heard somebody it isn't sure about.
    public var glance: Ears.Heard? { now?.picked }
    /// They clicked or held the key while it was already listening by itself, so everything from here on is theirs.
    public func theyTookOver() { if let s = now, s.usual != nil, s.onPurpose == nil { s.onPurpose = max(0, s.notes.now.length - 0.3) } }

    public init() {}

    public static var hasMicrophone: Bool { AVCaptureDevice.default(for: .audio) != nil }
    public static var microphoneAllowed: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    public static var microphoneRefused: Bool { [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .audio)) }
    public static func askForMicrophone() async -> Bool { await AVCaptureDevice.requestAccess(for: .audio) }

    private static func makeTranscriber(timed: Bool = false) async throws -> SpeechTranscriber {
        guard SpeechTranscriber.isAvailable,
              let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en_US")) else { throw ListenError.unavailable }
        return SpeechTranscriber(locale: locale, preset: timed ? .timeIndexedProgressiveTranscription : .progressiveTranscription)
    }
    /// Downloads Apple's speech model if this Mac doesn't have it yet.
    public static func prepare() async throws {
        let t = try await makeTranscriber()
        if let r = try await AssetInventory.assetInstallationRequest(supporting: [t]) { try await r.downloadAndInstall() }
    }

    private func open(_ s: Session, vocabulary: [String]) async throws -> AVAudioFormat {
        let t = try await Self.makeTranscriber(timed: s.usual != nil)
        if let r = try await AssetInventory.assetInstallationRequest(supporting: [t]) { try await r.downloadAndInstall() }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]) else { throw ListenError.unavailable }
        s.names = vocabulary
        var modules: [any SpeechModule] = [t]
        // A second engine that can be told which names to expect. Skipped on small Macs, where one is enough work.
        if !vocabulary.isEmpty, s.usual == nil, ProcessInfo.processInfo.physicalMemory > 9 << 30 {
            let d = DictationTranscriber(locale: Locale(identifier: "en_US"), preset: .progressiveShortDictation)
            try? await AssetInventory.assetInstallationRequest(supporting: [d])?.downloadAndInstall()
            if await AssetInventory.status(forModules: [d]) == .installed, let f = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t, d]), f == format {
                modules.append(d)
                s.nameReader = Task { var w = ""; do { for try await r in d.results where r.isFinal { w += String(r.text.characters) } } catch {}; return w }
            }
        }
        let a = SpeechAnalyzer(modules: modules, options: .init(priority: .userInitiated, modelRetention: .lingering))      // stays warm for the next time
        if modules.count > 1 { let c = AnalysisContext(); c.contextualStrings[.general] = vocabulary; try? await a.setContext(c) }
        let (stream, cont) = AsyncStream<AnalyzerInput>.makeStream()
        s.reader = Task { @MainActor [weak self, weak s] in
            do {
                for try await r in t.results {
                    guard let s else { return }
                    let w = String(r.text.characters)
                    if r.isFinal { s.settled += w; s.guess = "" } else { s.guess = w }
                    if s.usual != nil {
                        let each = r.text.runs.compactMap { x in x.audioTimeRange.map { Ears.Word(String(r.text[x.range].characters), $0.start.seconds, $0.end.seconds) } }
                        if r.isFinal { s.words += each; s.latest = nil } else { s.latest = each.first.map { Ears.Word(w, $0.from, each.map(\.to).max() ?? $0.to) } }
                    }
                    if self?.now === s { self?.onWords?(s.heard) }
                }
            } catch {}
        }
        try await a.start(inputSequence: stream)
        s.analyzer = a; s.feed = cont
        return format
    }
    private func discard(_ s: Session) async { s.cancelled = true; s.tape?.drop(); s.closeMicrophone(); await s.analyzer?.cancelAndFinishNow(); s.reader?.cancel(); s.nameReader?.cancel() }

    /// Returns false if it was ended before the microphone came on, which is normal and not an error.
    /// `playing` feeds it a recording at speaking speed, then silence, in place of the microphone.
    /// `byItself` is for when nobody turned the microphone on: how they usually sound, so it can leave out everyone else.
    @discardableResult public func start(vocabulary: [String] = [], playing: URL? = nil, byItself: Ears.Sound? = nil) async throws -> Bool {
        guard now == nil else { return true }
        guard playing != nil || Self.hasMicrophone else { throw ListenError.noMicrophone }
        let s = Session(byItself); now = s; muted = false
        do {
            if playing == nil, !Self.microphoneAllowed { guard await Self.askForMicrophone() else { throw ListenError.noPermission } }
            guard now === s else { return false }
            // Start hearing first. Waking the speech engine can take a second, and people start talking right away.
            let from: AVAudioFormat
            if let playing {
                let f = try AVAudioFile(forReading: playing); from = f.processingFormat
                Task { @MainActor [weak self] in
                    while self?.now === s {
                        if self?.muted == true { try? await Task.sleep(for: .milliseconds(40)); continue }
                        guard let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 2048) else { return }
                        if f.framePosition < f.length { try? f.read(into: b, frameCount: 2048) } else { b.frameLength = 2048 }
                        s.intake.take(b); self?.onLevel?(Self.loudness(b)); try? await Task.sleep(for: .seconds(2048 / b.format.sampleRate))
                    }
                }
            } else {
                let e = AVAudioEngine(), mic = e.inputNode; Self.preferBuiltInMicrophone(mic)
                from = mic.outputFormat(forBus: 0)
                guard from.sampleRate > 0, from.channelCount > 0 else { throw ListenError.noMicrophone }
                let intake = s.intake
                mic.installTap(onBus: 0, bufferSize: 2048, format: from) { [weak self] b, _ in
                    intake.take(b); let l = Self.loudness(b)
                    DispatchQueue.main.async { self?.onLevel?(l) }
                }
                e.prepare(); try e.start(); s.engine = e
            }
            if muted { s.engine?.pause() }
            onReady?()
            let want = try await open(s, vocabulary: vocabulary)
            guard !s.cancelled else { await discard(s); return false }
            guard let conv = AVAudioConverter(from: from, to: want) else { throw ListenError.noMicrophone }
            let feed = s.feed, notes = s.notes, tape = keepsTape && byItself == nil ? Tape(want) : nil; s.tape = tape
            s.intake.connect { b in if let out = Self.convert(b, conv, want) { notes.add(out); tape?.add(out); feed?.yield(AnalyzerInput(buffer: out)) } }
            s.connected = true
            return now === s
        } catch {
            let mine = now === s; if mine { now = nil }
            await discard(s)
            if mine { throw error } else { return false }
        }
    }
    /// Stops listening and returns the finished text.
    public func finish() async -> String {
        guard let s = now else { return "" }
        now = nil
        return await close(s)
    }
    private func close(_ s: Session) async -> String {
        s.stopHearing()
        // They may have finished before the engine woke up. What they said is waiting, so wait for it.
        for _ in 0..<100 where !s.connected && !s.cancelled { try? await Task.sleep(for: .milliseconds(50)) }
        s.feed?.finish(); s.feed = nil
        if let old = tape { try? FileManager.default.removeItem(at: old); tape = nil }
        guard let a = s.analyzer, !s.cancelled else { s.tape?.drop(); return "" }
        tape = s.tape?.done()
        try? await a.finalizeAndFinishThroughEndOfInput()
        await s.reader?.value
        if let h = s.picked { if keepsTape, !h.words.isEmpty { tape = s.notes.tape(from: h.from, to: h.to)?.done() }; nameHints = []; return h.words }
        sound = s.heard.isEmpty ? nil : s.notes.now.sound
        let second = await s.nameReader?.value ?? "", first = s.heard
        nameHints = s.names.filter { second.localizedCaseInsensitiveContains($0) && !first.localizedCaseInsensitiveContains($0) }
        return first
    }
    public func cancel() async { guard let s = now else { return }; now = nil; s.cancelled = true; s.stopHearing(); if s.connected { await discard(s) } }

    /// Same path as the microphone, fed from a recording. Lets us test without a mic.
    public func transcribe(file: URL, vocabulary: [String] = [], live: Bool = false) async throws -> String {
        let f = try AVAudioFile(forReading: file), s = Session(); now = s
        let want = try await open(s, vocabulary: vocabulary)
        guard let conv = AVAudioConverter(from: f.processingFormat, to: want) else { throw ListenError.unavailable }
        while f.framePosition < f.length {
            guard let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 2048) else { break }
            try f.read(into: b, frameCount: 2048)
            if b.frameLength == 0 { break }
            if let out = Self.convert(b, conv, want) { s.feed?.yield(AnalyzerInput(buffer: out)) }
            if live { onLevel?(Self.loudness(b)); try? await Task.sleep(for: .seconds(Double(b.frameLength) / b.format.sampleRate)) }     // at speaking speed, to watch it
        }
        s.connected = true; if now === s { now = nil }
        return await close(s)
    }

    /// Using the microphone in Bluetooth headphones makes everything played in them sound muffled and garbled.
    /// If this Mac has its own microphone, use that instead and leave the headphones for listening.
    nonisolated private static func preferBuiltInMicrophone(_ n: AVAudioInputNode) {
        func get<T>(_ id: AudioObjectID, _ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope, _ v: T) -> T? {
            var a = AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain), v = v, z = UInt32(MemoryLayout<T>.size)
            return AudioObjectGetPropertyData(id, &a, 0, nil, &z, &v) == noErr ? v : nil
        }
        let sys = AudioObjectID(kAudioObjectSystemObject), all = kAudioObjectPropertyScopeGlobal
        guard let now = get(sys, kAudioHardwarePropertyDefaultInputDevice, all, AudioObjectID(0)), let how = get(now, kAudioDevicePropertyTransportType, all, UInt32(0)),
              [kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE].contains(how) else { return }
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: all, mElement: kAudioObjectPropertyElementMain), z: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(sys, &a, 0, nil, &z) == noErr else { return }
        var ids = [AudioObjectID](repeating: 0, count: Int(z) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(sys, &a, 0, nil, &z, &ids) == noErr else { return }
        for id in ids where get(id, kAudioDevicePropertyTransportType, all, UInt32(0)) == kAudioDeviceTransportTypeBuiltIn {
            var s = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain), n0: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &s, 0, nil, &n0) == noErr, n0 > 0, let unit = n.audioUnit else { continue }
            var pick = id
            AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &pick, UInt32(MemoryLayout<AudioObjectID>.size)); return
        }
    }
    nonisolated private static func convert(_ b: AVAudioPCMBuffer, _ c: AVAudioConverter, _ to: AVAudioFormat) -> AVAudioPCMBuffer? {
        let room = AVAudioFrameCount(Double(b.frameLength) * to.sampleRate / b.format.sampleRate) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: room) else { return nil }
        var given = false
        c.convert(to: out, error: nil) { _, s in
            if given { s.pointee = .noDataNow; return nil }
            given = true; s.pointee = .haveData; return b
        }
        return out.frameLength > 0 ? out : nil
    }
    nonisolated private static func loudness(_ b: AVAudioPCMBuffer) -> Double {
        guard b.frameLength > 0 else { return 0 }
        return min(max((decibels(b, 0..<Int(b.frameLength)) + 50) / 40, 0), 1)
    }
    nonisolated private static func decibels(_ b: AVAudioPCMBuffer, _ part: Range<Int>) -> Double {
        var sum: Float = 0
        if let d = b.floatChannelData?[0] { for i in part { sum += d[i] * d[i] } }
        else if let d = b.int16ChannelData?[0] { for i in part { let x = Float(d[i]) / 32768; sum += x * x } }
        return Double(20 * log10(max(sqrt(sum / Float(max(1, part.count))), 1e-6)))
    }
}
