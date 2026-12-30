import AVFoundation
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
    private final class Session {
        var engine: AVAudioEngine?, analyzer: SpeechAnalyzer?, feed: AsyncStream<AnalyzerInput>.Continuation?
        var reader: Task<Void, Never>?, nameReader: Task<String, Never>?
        var settled = "", guess = "", names: [String] = []
        var heard: String { (settled + guess).trimmingCharacters(in: .whitespacesAndNewlines) }
        func closeMicrophone() { engine?.inputNode.removeTap(onBus: 0); engine?.stop(); engine = nil; feed?.finish(); feed = nil }
    }
    private var now: Session?
    public var isListening: Bool { now != nil }
    /// True only while the microphone is really on.
    public var microphoneIsOn: Bool { now?.engine != nil }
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
        let a = SpeechAnalyzer(modules: modules)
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
    private func discard(_ s: Session) async { s.closeMicrophone(); await s.analyzer?.cancelAndFinishNow(); s.reader?.cancel(); s.nameReader?.cancel() }

    /// Returns false if it was ended before the microphone came on, which is normal and not an error.
    @discardableResult public func start(vocabulary: [String] = []) async throws -> Bool {
        guard now == nil else { return true }
        guard Self.hasMicrophone else { throw ListenError.noMicrophone }
        let s = Session(); now = s
        do {
            if !Self.microphoneAllowed { guard await Self.askForMicrophone() else { throw ListenError.noPermission } }
            guard now === s else { return false }
            let want = try await open(s, vocabulary: vocabulary)
            guard now === s else { await discard(s); return false }
            let e = AVAudioEngine(), mic = e.inputNode, have = mic.outputFormat(forBus: 0)
            guard have.sampleRate > 0, have.channelCount > 0, let conv = AVAudioConverter(from: have, to: want) else { throw ListenError.noMicrophone }
            let feed = s.feed
            mic.installTap(onBus: 0, bufferSize: 2048, format: have) { [weak self] b, _ in
                if let out = Self.convert(b, conv, want) { feed?.yield(AnalyzerInput(buffer: out)) }
                let l = Self.loudness(b)
                DispatchQueue.main.async { self?.onLevel?(l) }
            }
            e.prepare(); try e.start(); s.engine = e
            return true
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
        s.closeMicrophone()
        guard let a = s.analyzer else { return "" }     // it never got as far as listening
        try? await a.finalizeAndFinishThroughEndOfInput()
        await s.reader?.value
        let second = await s.nameReader?.value ?? "", first = s.heard
        nameHints = s.names.filter { second.localizedCaseInsensitiveContains($0) && !first.localizedCaseInsensitiveContains($0) }
        return first
    }
    public func cancel() async { guard let s = now else { return }; now = nil; await discard(s) }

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
        if now === s { now = nil }
        return await close(s)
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
