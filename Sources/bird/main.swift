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
