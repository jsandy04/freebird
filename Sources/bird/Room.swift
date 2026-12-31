import AVFoundation
import Foundation
import FreebirdCore

/// Made-up rooms: someone close to the Mac, a TV further away, or nobody. Shows whose words get through when the microphone came on by itself.
/// The voices are the Mac's own, mixed at different loudness. That checks the logic. It can't stand in for a real room, a real TV and a real microphone.
@MainActor
enum Room {
    private static let rate = 16000.0
    private static func voice(_ who: String, _ words: String) -> [Float] {
        let f = FileManager.default.temporaryDirectory.appending(path: "bird-voice-\(UUID().uuidString).wav"), p = Process(); defer { try? FileManager.default.removeItem(at: f) }
        p.executableURL = URL(fileURLWithPath: "/usr/bin/say"); p.arguments = ["-v", who, "-o", f.path, "--data-format=LEF32@16000", words]; try? p.run(); p.waitUntilExit()
        guard let a = try? AVAudioFile(forReading: f), let b = AVAudioPCMBuffer(pcmFormat: a.processingFormat, frameCapacity: AVAudioFrameCount(a.length)), (try? a.read(into: b)) != nil else { return [] }
        return Array(UnsafeBufferPointer(start: b.floatChannelData![0], count: Int(b.frameLength)))
    }
    /// Makes the loud part of it this loud.
    private static func at(_ want: Double, _ x: [Float]) -> [Float] {
        func level(_ i: Int) -> Double { var sum = 0.0; for k in i..<i + 720 { sum += Double(x[k] * x[k]) }; return 10 * log10(max(1e-12, sum / 720)) }
        let d = stride(from: 0, to: max(0, x.count - 720), by: 720).map(level).sorted()
        guard !d.isEmpty else { return x }; let g = Float(pow(10, (want - d[d.count * 9 / 10]) / 20)); return x.map { $0 * g }
    }
    /// Across a room: duller, with echoes.
    private static func across(_ x: [Float]) -> [Float] {
        var d = x, s: Float = 0; for i in d.indices { s += 0.35 * (d[i] - s); d[i] = s }
        var y = d + [Float](repeating: 0, count: 5000)
        for (t, g) in [(370, 0.5), (910, 0.4), (1700, 0.3), (2900, 0.22), (4700, 0.12)] as [(Int, Float)] { for i in d.indices { y[i + t] += d[i] * g } }
        return y
    }
    private static func save(_ to: URL, _ seconds: Double, _ parts: [(Double, [Float])], hiss: Double = -58) {
        var o = (0..<Int(seconds * rate)).map { _ in Float.random(in: -1...1) * Float(pow(10, hiss / 20)) * 1.7 }
        for (when, x) in parts { let s = Int(when * rate); for i in x.indices where s + i < o.count { o[s + i] += x[i] } }
        let f = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!, b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(o.count))!
        b.frameLength = AVAudioFrameCount(o.count); for i in o.indices { b.floatChannelData![0][i] = max(-1, min(1, o[i])) }
        if let a = try? AVAudioFile(forWriting: to, settings: f.settings) { try? a.write(from: b) }
    }
    struct Result { var end = Ears.Next.listen, words = "", after = 0.0, tape: Double? }
    /// They turned the microphone on: everything counts, and it learns how they sound.
    static func onPurpose(_ f: URL) async -> (String, Ears.Sound?) {
        let l = Listener(), long = (try? AVAudioFile(forReading: f)).map { Double($0.length) / rate } ?? 0
        _ = try? await l.start(playing: f); try? await Task.sleep(for: .seconds(long)); let w = await l.finish(); return (w, l.sound)
    }
    /// It came on by itself: the same steps as the app takes.
    static func byItself(_ f: URL, _ usual: Ears.Sound, asking q: String) async -> Result {
        let l = Listener(); l.keepsTape = true; var r = Result(), words = "", changed = Date(); let t0 = Date()
        l.onWords = { if $0 != words { words = $0; changed = Date() } }
        _ = try? await l.start(playing: f, byItself: usual)
        while r.end == .listen, let g = l.glance {
            try? await Task.sleep(for: .milliseconds(150))
            r.end = Ears.next(g, on: Date().timeIntervalSince(t0), gone: Date().timeIntervalSince(changed), window: Ears.window(q), patience: Patience.seconds(heard: g.words, yesNo: false, gettingToKnow: false)).next
        }
        r.after = Date().timeIntervalSince(t0)
        if r.end == .answered { r.words = await l.finish() } else { await l.cancel() }
        if let t = l.takeTape() { r.tape = (try? AVAudioFile(forReading: t)).map { Double($0.length) / $0.fileFormat.sampleRate } ?? 0; try? FileManager.default.removeItem(at: t) }
        return r
    }
    private static var recordings: Int { ((try? FileManager.default.contentsOfDirectory(atPath: FileManager.default.temporaryDirectory.path)) ?? []).filter { $0.hasPrefix("freebird-heard-") }.count }

    /// bird ears [FOLDER to keep the recordings in]      or "bird ears her" and "bird ears him" side by side, which takes half as long.
    static func check(_ keep: URL?, only: String? = nil) async -> Bool {
        let d = keep ?? FileManager.default.temporaryDirectory.appending(path: "bird-ears-\(UUID().uuidString)"); try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); defer { if keep == nil { try? FileManager.default.removeItem(at: d) } }
        var bad = 0; func expect(_ ok: Bool, _ what: String) { print(ok ? "ok  " : "FAIL", what); if !ok { bad += 1 } }
        let q = "Which day works better, Thursday or Friday?", before = recordings
        let show = "And coming up after the break, we visit a farm in Vermont. Yes, you heard that right. Friday is the big day, so stay with us. Yes. Send it in, and you could win. Tomorrow will be sunny and warm across the valley."
        func tv(_ under: Double) -> [Float] { at(-25 - under, across(voice("Daniel", show))) }
        for (who, name) in [("Samantha", "her"), ("Fred", "him")] where only == nil || only == name {
            func me(_ s: String, _ level: Double = -25) -> [Float] { at(level, voice(who, s)) }
            func clip(_ n: String, _ s: Double, _ p: [(Double, [Float])]) -> URL { let u = d.appending(path: "\(name)-\(n).wav"); save(u, s, p); return u }
            let ask = me("Find the email from Maria and tell me what day she wants to come by.")
            let first = await onPurpose(clip("asks", 6, [(0.4, ask)])); guard let sound = first.1 else { expect(false, "\(name): learned how they sound"); continue }
            expect(first.0.contains("Maria") && !sound.noisy && abs(sound.talking + 25) < 5, "\(name): learns how they sound when they turn it on (\(Int(sound.talking)) and \(Int(sound.room)))")
            let loudTV = await onPurpose(clip("asks-over-loud-tv", 6, [(0.4, ask), (0, tv(8))])).1
            expect(loudTV?.noisy == true, "\(name): with a loud TV going, it won't listen by itself next time")
            // Two or three at a time, at speaking speed.
            func hear(_ u: URL) -> Task<Result, Never> { Task { await byItself(u, sound, asking: q) } }
            let a = hear(clip("answers-right-away", 9, [(0.05, me("Thursday works better for me."))]))
            let b = hear(clip("answers-over-tv", 16, [(0, tv(18)), (5, me("Thursday works better for me."))]))
            let c = hear(clip("only-tv", 20, [(0, tv(18))]))
            let (now, over, only) = (await a.value, await b.value, await c.value)
            expect(now.end == .answered && now.words.contains("Thursday") && now.words.contains("me"), "\(name): answering the instant it's their turn: \"\(now.words)\"")
            expect(over.end == .answered && over.words.contains("Thursday") && !["break", "farm", "Yes", "Friday", "sunny", "win"].contains(where: over.words.contains), "\(name): answering with the TV on, only their words: \"\(over.words)\"")
            expect((over.tape ?? 99) < 4 && (now.tape ?? 0) > 1, String(format: "%@: the recording is only the part where they talk (%.1fs of %.1fs)", name, over.tape ?? 0, over.after))
            expect(only.end != .answered && only.words.isEmpty && only.tape == nil, String(format: "%@: the TV by itself, saying yes and Friday: nothing gets through, off after %.0fs", name, only.after))
            let e = hear(clip("nobody", 20, []))
            let f = hear(clip("slow-reader", 18, [(11.5, me("Let's do Friday, not Thursday."))]))
            let g = hear(clip("leaned-back", 12, [(2, me("Thursday works better for me.", -37))]))
            let (none, slow, soft) = (await e.value, await f.value, await g.value)
            expect(none.end == .nobody && none.tape == nil && none.after < 17, String(format: "%@: nobody there, off after %.0fs", name, none.after))
            expect(slow.end == .answered && slow.words.contains("Friday") && slow.words.contains("not"), "\(name): a slow reader: \"\(slow.words)\"")
            expect(soft.end == .cantTell && soft.tape == nil, String(format: "%@: too quiet to be sure, so it asks them to click (after %.0fs)", name, soft.after))
            let h = hear(clip("tv-a-bit-quieter", 20, [(0, tv(13))]))
            let i = hear(clip("tv-as-loud", 20, [(0, tv(0))]))
            let (close, same) = (await h.value, await i.value)
            expect(close.end != .answered && close.tape == nil, String(format: "%@: a TV only a little quieter than they are: nothing gets through (%@, %.0fs)", name, "\(close.end)", close.after))
            print("note", "\(name): a TV as loud as they are, switched on since they last talked, can pass for them: \(same.end), \"\(same.words.prefix(60))\". A yes still wouldn't count.")
        }
        if only == nil { expect(recordings == before, "no recording is left on this Mac") }
        print(bad == 0 ? "It knows who is talking." : "\(bad) failed"); return bad == 0
    }
}
