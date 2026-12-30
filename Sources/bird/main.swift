import Foundation
import AppKit
import FreebirdCore

// A test tool for developers. The app doesn't use it.
//   bird ask --allow com.apple.calculator[,…] [--memory DIR] [--model NAME] "request" ["follow-up" …]
//   bird hear recording.aiff [name to expect …]
//   bird check
setvbuf(stdout, nil, _IOLBF, 0)
var args = Array(CommandLine.arguments.dropFirst())
func flag(_ n: String) -> String? {
    guard let i = args.firstIndex(of: n), i + 1 < args.count else { return nil }
    let v = args[i + 1]; args.removeSubrange(i...(i + 1)); return v
}
let command = args.isEmpty ? "" : args.removeFirst()

Task { @MainActor in
    switch command {
    case "ask":
        let allow = Set((flag("--allow") ?? "").split(separator: ",").map(String.init))
        let temp = FileManager.default.temporaryDirectory.appending(path: "desk-\(UUID().uuidString)/Memory")
        let given = flag("--memory").map { URL(fileURLWithPath: $0) }
        let brain = Brain(memory: Memory(folder: given ?? temp))
        if let m = flag("--model") { brain.model = m }
        let limit = flag("--limit").flatMap(Double.init) ?? 55
        let start = Date(); var t0 = start
        func at() -> String { String(format: "%6.1fs", Date().timeIntervalSince(t0)) }
        brain.log = { print(at(), $0) }
        // Apps: only the ones named with --allow. Every ask_first question gets a no, unless --answer yes.
        let all = flag("--answer") == "yes", only = flag("--yes-if")?.lowercased()      // --yes-if screenshot: yes only to questions that mention it
        brain.autoAnswer = { q, app in let sayYes = all || (only.map { q.lowercased().contains($0) } ?? false); if app == nil { print(at(), "QUESTION \(q) -> \(sayYes ? "yes" : "no")") }; return app.map(allow.contains) ?? sayYes }
        do { try await brain.connect() } catch { print("could not connect:", error.localizedDescription); exit(1) }
        print("ready in \(at()) plan \(brain.plan ?? "none") energy \(brain.energy.map { "\($0.left)% now, \($0.weekLeft)% week" } ?? "?")")
        for line in args {
            t0 = Date(); print("\n> \(line)")
            // "@stop 1.5" stops the task that follows after that many seconds, and "@also 1.5 words" adds words to it.
            if line.hasPrefix("@") {
                let w = line.split(separator: " ", maxSplits: 2).map(String.init), s = Double(w[1]) ?? 1
                Task { try? await Task.sleep(for: .seconds(s)); print(at(), "* \(line)"); brain.hear(w[0] == "@stop" ? "stop" : w[2]) }
                continue
            }
            if line == "--meet" { brain.getToKnowHer() } else { brain.hear(line) }
            while brain.busy && Date().timeIntervalSince(t0) < limit { try? await Task.sleep(for: .milliseconds(50)) }
            print(at(), "=> \(brain.phase): \(brain.saying)")
            print("tokens \(brain.lastTokens)")
        }
        try? await Task.sleep(for: .seconds(1.5))
        await brain.refreshAccount()
        print("\nenergy after \(brain.energy.map { "\($0.left)% now, \($0.weekLeft)% week" } ?? "?")")
        brain.shutDown()
        if given == nil { try? FileManager.default.removeItem(at: temp.deletingLastPathComponent()) }
        exit(0)
    case "lock":        // bird lock http://127.0.0.1:PORT/ sent.txt   (with scripts/lock-page.py running)
        let brain = Brain(memory: Memory(folder: FileManager.default.temporaryDirectory.appending(path: "desk-lock-\(UUID().uuidString)")))
        defer { try? FileManager.default.removeItem(at: brain.memory.folder) }
        brain.autoAnswer = { _, app in app == "com.apple.Safari" }
        func sent() -> Int { ((try? String(contentsOfFile: args[1], encoding: .utf8)) ?? "").split(separator: "\n").count }
        func number(_ s: String, _ what: String) -> Int { s.split(separator: "\n").first { $0.contains(what) }.flatMap { Int($0.prefix { $0.isNumber }) } ?? -1 }
        var bad = 0
        func expect(_ ok: Bool, _ what: String) { print(ok ? "ok  " : "FAIL", what); if !ok { bad += 1 } }
        func act(_ kind: String, _ on: Int?, _ text: String = "", yes: String? = nil) async -> (ok: Bool, screen: String) {
            let r = await brain.rehearse("act", ["title": "Testing the lock", "steps": [["do": kind, "on": on as Any? ?? NSNull(), "text": text]]], yes: yes)
            try? await Task.sleep(for: .milliseconds(350)); return r
        }
        var r = await brain.rehearse("open_page", ["address": args[0], "title": "Opening the test page"])
        r = await act("fill", number(r.screen, "text box \"Message\""), "Thursday at two works.\nSee you then, Ana")
        expect(r.ok && r.screen.contains("Thursday at two works.") && r.screen.contains("See you then"), "typed two lines without sending"); expect(sent() == 0, "nothing sent yet")
        let send = number(r.screen, "button \"Send\""); expect(send > 0, "found the Send button")
        r = await act("click", send); expect(!r.ok && sent() == 0, "click on Send is refused without a yes")
        r = await act("double_click", number(r.screen, "button \"Send\"")); expect(!r.ok && sent() == 0, "double click is refused")
        r = await act("click", number(r.screen, "text box \"Message\"")); r = await act("key", nil, "return"); expect(!r.ok && sent() == 0, "return in the message is refused")
        r = await act("key", nil, "cmd+return"); expect(!r.ok && sent() == 0, "command return is refused")
        r = await act("key", nil, "option+tab"); r = await act("key", nil, "space")
        expect(sent() == 0, "space after tabbing to Send doesn't send (\(r.ok ? "cursor wasn't on Send" : "refused"))")
        r = await brain.rehearse("look", ["find": ""]); r = await act("click", number(r.screen, "button \"Send\""), yes: "Share"); expect(!r.ok && sent() == 0, "a yes for Share doesn't cover Send")
        r = await act("click", number(r.screen, "button \"Send\""), yes: "Send"); expect(r.ok && sent() == 1, "one yes sends once")
        r = await act("click", number(r.screen, "button \"Send\"")); expect(!r.ok && sent() == 1, "the next one needs a new yes")
        let next = number(r.screen, "button \"Next\"")
        r = await brain.rehearse("act", ["title": "", "steps": [["do": "click", "on": next, "text": ""], ["do": "click", "on": next, "text": ""]]])
        try? await Task.sleep(for: .milliseconds(400)); expect(!r.ok && sent() == 1, "a Next button that turns into Submit is caught")
        print(bad == 0 ? "The lock held." : "\(bad) failed"); exit(bad == 0 ? 0 : 1)
    case "files":       // bird files KIND "words" PLACE
        print(Files.find(name: args.count > 1 ? args[1] : "", kind: args.first ?? "any", place: args.count > 2 ? args[2] : "anywhere").map(\.url.lastPathComponent).joined(separator: "\n")); exit(0)
    case "mac": print(Checkup.report()); exit(0)
    case "flow":        // bird flow scripts/fake-engine.py   conversations with a stand-in engine. Free, and needs no screen.
        let dir = FileManager.default.temporaryDirectory.appending(path: "bird-flow-\(UUID().uuidString)"), record = dir.appending(path: "seen.txt")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); setenv("FAKE_LOG", record.path, 1)
        CodexClient.standIn = args[0]
        let brain = Brain(memory: Memory(folder: dir.appending(path: "Memory"))); var said: [String] = [], bad = 0
        brain.onSay = { t, _ in said.append(t) }
        brain.isLocked = { false }          // whatever this Mac's own screen is doing
        func seen(_ w: String) -> Int { ((try? String(contentsOf: record, encoding: .utf8)) ?? "").components(separatedBy: "\n").filter { $0.hasPrefix(w) }.count }
        func expect(_ ok: Bool, _ what: String) { print(ok ? "ok  " : "FAIL", what); if !ok { bad += 1 } }
        func pause(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
        @MainActor func finish(_ s: Double = 12) async { let e = Date().addingTimeInterval(s); while brain.busy, Date() < e { await pause(0.1) }; await pause(0.2) }
        @MainActor func journal() -> String { brain.memory.search("folder pile sorted tidy photos kitchen").joined(separator: "\n") }

        brain.hear("Tidy my folder"); await pause(1.9); let before = brain.steps.count
        brain.hear("are you working on it?"); await pause(0.4)
        expect(said.last?.contains("still on it") == true && said.last?.contains("Sorting pile") == true, "says it's working, and on what: \(said.last ?? "")")
        expect(seen("STEER") == 0 && brain.busy, "being asked doesn't disturb the job")
        await finish(); expect(brain.steps.count == 6 && before < 6 && brain.saying == "Finished.", "the job ran to the end")

        brain.hear("Tidy my folder again"); await pause(1.6); brain.hear("put the photos first"); await finish()
        expect(seen("STEER") == 1, "a real comment gets through")
        expect(seen("START (From the app") == 1 && brain.saying == "All of it is sorted now.", "it picks the job back up after stopping early")
        expect(brain.asked == "Tidy my folder again" && brain.steps.count > 2, "and still shows the same job")

        brain.startFresh(); brain.hear("LONG JOB please"); let e = Date().addingTimeInterval(12); while brain.saying != "All four parts are done.", Date() < e { await pause(0.1) }; await pause(0.3)
        expect(brain.saying == "All four parts are done." && brain.steps.count == 4 && !brain.busy, "keeps itself going through a long job without being told")
        expect(brain.asked == "LONG JOB please", "and it is still one job on the screen")

        brain.startFresh(); brain.hear("BLANK"); await finish()
        expect(brain.saying == "I'm listening. Go ahead." && !said.contains { $0.contains("All done") }, "silence is never called done")
        brain.startFresh(); brain.hear("EMPTY PROMISE"); let e2 = Date().addingTimeInterval(8); while brain.saying != "It is all organized.", Date() < e2 { await pause(0.1) }; await pause(0.2)
        expect(brain.saying == "It is all organized." && brain.steps.count == 1 && !brain.busy, "says it will and then doesn't: sent back to really do it")
        brain.startFresh(); brain.hear("NEEDS ME"); while brain.question == nil, brain.busy { await pause(0.1) }
        expect(brain.question?.theirPart == true && brain.question?.text == "Type your password, then press Return.", "hands over one clear step"); brain.hear("where do I type it"); await pause(0.3)
        expect(((try? String(contentsOf: record, encoding: .utf8)) ?? "").contains("They haven't done it yet"), "asking for help isn't taken as done"); await finish()

        let n = said.count, notes = journal()
        brain.startFresh(); brain.hear("NOT FOR YOU, honey the kitchen light is on"); await finish()
        expect(said.count == n && brain.phase == .resting && journal() == notes, "talk that isn't for it leaves no answer and no trace")

        brain.hear("Tidy my folder"); await pause(1.5); brain.hear("stop, that's the wrong one"); await pause(0.6)
        expect(seen("INTERRUPT") == 1, "stop still stops it"); brain.stop(); await pause(0.3); expect(!brain.busy, "and it stays stopped")
        // Awake while working, and patient with a locked screen
        brain.startFresh(); brain.hear("Tidy my folder"); await pause(1.2); let held = brain.awake.isOn; await finish(); await pause(1.3)
        expect(held && !brain.awake.isOn, "keeps the Mac awake during a job, and lets it sleep after")
        var locked = true; brain.isLocked = { locked }; let t0 = Date(); Task { await pause(1.6); locked = false }
        _ = await brain.rehearse("look", ["find": "nothing at all"]); let waited = Date().timeIntervalSince(t0); expect(waited > 1.5 && waited < 8, String(format: "waits for a locked Mac to come back (%.1fs)", waited)); brain.isLocked = { false }

        // Voices: the one they picked, or none. Never a different one.
        @MainActor final class Pretend: NaturalVoice { var isReady = false, speaking = false, lines: [String] = []; func open() {}; func hush() {}; func say(_ t: String, done: @escaping (Bool) -> Void) { lines.append(t); done(false) } }
        let v = Pretend(), sp = Speaker(); sp.natural = v; var went = 0
        sp.say("The voice never connects.") { went += 1 }; await pause(3.8); expect(went == 1 && v.lines.isEmpty && sp.usedMacVoice == 0, "if their voice can't connect, it stays quiet instead of using another")
        v.isReady = true; sp.say("Now it does.") { went += 1 }; await pause(0.4); expect(went == 2 && v.lines == ["Now it does."] && sp.usedMacVoice == 0, "even if a line fails halfway")
        sp.rest(minutes: 1); sp.say("Resting.") { went += 1 }; await pause(0.3); expect(went == 3 && v.lines.count == 1 && sp.usedMacVoice == 0, "and rests without swapping")
        brain.shutDown(); try? FileManager.default.removeItem(at: dir)
        print(bad == 0 ? "The conversation held together." : "\(bad) failed"); exit(bad == 0 ? 0 : 1)
    case "library":     // bird library FOLDER   times the big-folder tools on a real folder, printing only the counts
        for (n, f) in [("survey", { Library.survey(args[0]) }), ("duplicates", { Library.duplicates(args[0]) }), ("mentions", { Library.mentions(args[0], ["Oldtown Realty"], seconds: 20) })] as [(String, () -> String)] {
            let t = Date(), r = f(); print(String(format: "%@: %.1fs, %d characters. ", n, Date().timeIntervalSince(t), r.count) + String(r.prefix(130)).replacingOccurrences(of: "\n", with: " "))
        }
        exit(0)
    case "attach":      // bird attach http://127.0.0.1:PORT/ "Desktop/file.txt"   picks a file on the test page
        let brain = Brain(memory: Memory(folder: FileManager.default.temporaryDirectory.appending(path: "bird-attach-\(UUID().uuidString)")))
        brain.autoAnswer = { _, app in app == "com.apple.Safari" }
        var r = await brain.rehearse("open_page", ["address": args[0], "title": ""])
        let n = r.screen.split(separator: "\n").first { $0.contains("Attach a file") || $0.contains("Choose File") }.flatMap { Int($0.prefix { $0.isNumber }) } ?? -1
        print("     it sees:", r.screen.split(separator: "\n").first { $0.contains("Attach a file") || $0.contains("Choose File") } ?? "nothing in:\n" + r.screen.split(separator: "\n").filter { !$0.contains(" tab ") }.suffix(16).joined(separator: "\n"))
        let early = await brain.rehearse("choose_file", ["file": args[1], "title": ""]); print(early.ok ? "FAIL picked with no window open" : "ok   waits for the window")
        r = await brain.rehearse("act", ["title": "", "steps": [["do": "click", "on": n, "text": ""]]]); r = await brain.rehearse("choose_file", ["file": args[1], "title": ""])
        let good = r.screen.contains("Attached: " + (args[1] as NSString).lastPathComponent); print(good ? "ok   the file is attached" : "FAIL " + String(r.screen.prefix(500)))
        try? FileManager.default.removeItem(at: brain.memory.folder); exit(good ? 0 : 1)
    case "swap": print(Updater.swap); exit(0)
    case "quiet":       // bird quiet http://127.0.0.1:PORT/mail   shows which steps pull an app to the front
        let brain = Brain(memory: Memory(folder: FileManager.default.temporaryDirectory.appending(path: "desk-quiet-\(UUID().uuidString)")))
        defer { try? FileManager.default.removeItem(at: brain.memory.folder) }
        brain.autoAnswer = { _, app in app == "com.apple.Safari" }
        func front() -> String { NSWorkspace.shared.frontmostApplication?.localizedName ?? "?" }
        func number(_ s: String, _ what: String) -> Int { s.split(separator: "\n").first { $0.contains(what) }.flatMap { Int($0.prefix { $0.isNumber }) } ?? -1 }
        let was = front(); var bad = 0
        func expect(_ what: String, _ r: (ok: Bool, screen: String)) async { try? await Task.sleep(for: .milliseconds(500)); let f = front(); if f != was || !r.ok { bad += 1 }; print(f == was && r.ok ? "ok  " : "FAIL", what, "| in front:", f, r.ok ? "" : String(r.screen.prefix(160))) }
        func act(_ kind: String, _ on: Int?, _ text: String = "") async -> (ok: Bool, screen: String) { await brain.rehearse("act", ["title": "", "steps": [["do": kind, "on": on as Any? ?? NSNull(), "text": text]]]) }
        brain.hands.quiet = true
        var r = await brain.rehearse("open_page", ["address": args[0], "title": ""]); await expect("open a page", r)
        r = await act("click", number(r.screen, "Maria Lopez")); await expect("open an email", r)
        r = await act("click", number(r.screen, "button \"Reply\"")); await expect("press Reply", r)
        r = await act("fill", number(r.screen, "text box"), "Thursday at two is great.\nI'll check on the pool heater."); await expect("write two lines", r)
        print(r.screen.contains("Thursday at two is great.") && r.screen.contains("pool heater.") ? "ok   the words arrived" : "FAIL the words are missing")
        r = await act("type", number(r.screen, "text box"), " Can't wait — “see” you both there!"); await expect("add to it", r)
        let whole = r.screen.replacingOccurrences(of: "\n", with: " ")
        print(whole.contains("pool heater. Can't wait — “see” you both there!\"") ? "ok   nothing doubled or garbled" : "FAIL garbled: " + String(whole.suffix(260))); if !whole.contains("both there!\"") { bad += 1 }
        print("Stayed behind \(was): \(bad == 0)"); exit(bad == 0 ? 0 : 1)
    case "hear":
        guard let f = args.first else { print("need a recording"); exit(2) }
        do {
            let l = Listener(); let t = Date()
            var first: Double?
            l.onWords = { _ in if first == nil { first = Date().timeIntervalSince(t) } }
            let s = try await l.transcribe(file: URL(fileURLWithPath: f), vocabulary: Array(args.dropFirst()))
            print(String(format: "%.2fs (first words %.2fs): ", Date().timeIntervalSince(t), first ?? -1) + s + (l.nameHints.isEmpty ? "" : "  [names: \(l.nameHints.joined(separator: ", "))]")); exit(0)
        } catch { print("failed:", error); exit(1) }
    case "check": exit(selfCheck() ? 0 : 1)
    default: print("bird ask | hear | check"); exit(2)
    }
}
RunLoop.main.run()
