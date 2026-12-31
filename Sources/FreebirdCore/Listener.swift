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
        var heard: String { (settled + guess).trimmingCharacters(in: .whitespacesAndNewlines) }
        func stopHearing() { engine?.inputNode.removeTap(onBus: 0); engine?.stop(); engine = nil }
        func closeMicrophone() { stopHearing(); feed?.finish(); feed = nil }
    }
    private var now: Session?
    public var isListening: Bool { now != nil }
    /// True only while the microphone is really on.
    public var microphoneIsOn: Bool { now?.engine != nil }
    /// The microphone is really on, so this is the moment to start talking.
    public var onReady: (() -> Void)?
    /// Everything heard so far, updated as they talk.
    public var onWords: ((String) -> Void)?
    /// Loudness from 0 to 1, for the moving bars.
    public var onLevel: ((Double) -> Void)?
    /// Names from their notes that the second engine heard and the first one spelled differently.
    public private(set) var nameHints: [String] = []

    public init() {}

    public static var hasMicrophone: Bool { AVCaptureDevice.default(for: .audio) != nil }
    public static var microphoneAllowed: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    public static var microphoneRefused: Bool { [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .audio)) }
    public static func askForMicrophone() async -> Bool { await AVCaptureDevice.requestAccess(for: .audio) }

    private static func makeTranscriber() async throws -> SpeechTranscriber {
        guard SpeechTranscriber.isAvailable,
              let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en_US")) else { throw ListenError.unavailable }
        return SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
    }
    /// Downloads Apple's speech model if this Mac doesn't have it yet.
    public static func prepare() async throws {
        let t = try await makeTranscriber()
        if let r = try await AssetInventory.assetInstallationRequest(supporting: [t]) { try await r.downloadAndInstall() }
    }

    private func open(_ s: Session, vocabulary: [String]) async throws -> AVAudioFormat {
        let t = try await Self.makeTranscriber()
        if let r = try await AssetInventory.assetInstallationRequest(supporting: [t]) { try await r.downloadAndInstall() }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]) else { throw ListenError.unavailable }
        s.names = vocabulary
        var modules: [any SpeechModule] = [t]
        // A second engine that can be told which names to expect. Skipped on small Macs, where one is enough work.
        if !vocabulary.isEmpty, ProcessInfo.processInfo.physicalMemory > 9 << 30 {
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
    @discardableResult public func start(vocabulary: [String] = [], playing: URL? = nil) async throws -> Bool {
        guard now == nil else { return true }
        guard playing != nil || Self.hasMicrophone else { throw ListenError.noMicrophone }
        let s = Session(); now = s
        do {
            if playing == nil, !Self.microphoneAllowed { guard await Self.askForMicrophone() else { throw ListenError.noPermission } }
            guard now === s else { return false }
            // Start hearing first. Waking the speech engine can take a second, and people start talking right away.
            let from: AVAudioFormat
            if let playing {
                let f = try AVAudioFile(forReading: playing); from = f.processingFormat
                Task { @MainActor [weak self] in
                    while self?.now === s, let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 2048) {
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
            onReady?()
            let want = try await open(s, vocabulary: vocabulary)
            guard !s.cancelled else { await discard(s); return false }
            guard let conv = AVAudioConverter(from: from, to: want) else { throw ListenError.noMicrophone }
            let feed = s.feed, tape = keepsTape ? Tape(want) : nil; s.tape = tape
            s.intake.connect { b in if let out = Self.convert(b, conv, want) { tape?.add(out); feed?.yield(AnalyzerInput(buffer: out)) } }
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
        guard let d = b.floatChannelData?[0], b.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(b.frameLength) { sum += d[i] * d[i] }
        let db = 20 * log10(max(sqrt(sum / Float(b.frameLength)), 1e-6))
        return Double(min(max((db + 50) / 40, 0), 1))
    }
}
