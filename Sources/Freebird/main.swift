import AppKit
import Combine
import ServiceManagement
import SwiftUI
import FreebirdCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var desk: Desk!, panel: PillPanel!, item: NSStatusItem!
    let stage = Stage()
    private var lastPlace = Date.distantPast
    var setup: NSWindow?, settings: NSWindow?, offer: NSWindow?, talk: NSWindow?, report: NSWindow?
    var bag = Set<AnyCancellable>()
    let menu = NSMenu()
    private var asked = 0
    private var keeper: Keeper!
    private var windowOpen: Bool { [setup, settings].contains { $0?.isVisible == true } }
    private var leaving = false, escapeWatch: Any?
    private var icon = "", escape = Date.distantPast

    @objc func pressIcon() { if NSApp.currentEvent?.type == .rightMouseUp { desk.openMenu?() } else { desk.toggle() } }
    func applicationDidFinishLaunching(_ n: Notification) {
        if Bundle.main.bundleIdentifier == nil, let i = CommandLine.arguments.firstIndex(of: "--engine"), i + 1 < CommandLine.arguments.count { CodexClient.standIn = CommandLine.arguments[i + 1] }     // only while developing
        desk = Desk(); panel = PillPanel(desk)
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Bird.menuIcon
        item.button?.toolTip = "Show Freebird, or put it away"
        item.button?.target = self; item.button?.action = #selector(pressIcon); item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        menu.delegate = self
        desk.openVoices = { [weak self] in guard let self else { return }; let m = NSMenu(); self.fillVoices(m); m.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) }
        desk.openSetup = { [weak self] in self?.openSetup() }
        desk.openMenu = { [weak self] in self?.menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) }
        desk.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] in self?.refresh() }.store(in: &bag)
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.orderFrontRegardless()
        desk.caption = { [weak self] t in
            guard let self, !self.desk.brain.inBackground else { return }
            self.stage.speak(Speaker.spoken(t), from: self.doorstep)
        }
        desk.brain.showSpot = { [weak self] place, label in
            guard let self else { return }
            let top = NSScreen.screens.first?.frame.maxY ?? 0, r = CGRect(x: place.minX, y: top - place.maxY, width: place.width, height: place.height)
            self.panel.makeRoom(for: r); Task { await self.stage.stay(on: r, saying: label, from: self.doorstep) }
        }
        desk.brain.onQuiet = { [weak self] t in guard let self, !self.desk.brain.inBackground else { return }; self.stage.speak(t, from: self.doorstep) }
        desk.brain.onNudge = { [weak self] t in guard let self, !self.desk.brain.inBackground else { return }; self.stage.speak(t, from: self.doorstep); if !self.desk.listening { self.desk.speaker.murmur(t) } }
        desk.brain.remark = { [weak self] place, words in
            guard let self else { return }
            await self.point(place, "")
            self.stage.speak(words, from: self.doorstep)
            // Said out loud as well as shown. Before, it flew around a whole page without a sound.
            let from = Date(); if !self.desk.listening { await self.desk.speaker.beside(words) }
            let left = 0.5 + Double(words.count) / 30 - Date().timeIntervalSince(from); if left > 0 { try? await Task.sleep(for: .seconds(left)) }
        }
        desk.brain.point = { [weak self] place, title in await self?.point(place, title) }
        desk.brain.isOurs = { [weak self] p in self.map { $0.panel.isVisible && $0.panel.frame.contains(p) } ?? false }
        // Escape twice stops it, the same as Skydive. Once is often just closing something. Escapes it presses itself don't count.
        watchEscape()
        // macOS only lets this work once Accessibility is allowed, which may happen after we start.
        if !Hands.allowed { Task { while !Hands.allowed { try? await Task.sleep(for: .seconds(2)) }; self.watchEscape() } }
        if CommandLine.arguments.contains("--log") {
            let start = Date(); setvbuf(stdout, nil, _IOLBF, 0)
            desk.brain.log = { print(String(format: "%6.1fs ", Date().timeIntervalSince(start)) + $0) }
        }
        desk.brain.onOffer = { [weak self] in self?.showOffer($0) }
        desk.openTalk = { [weak self] in self?.openTalk() }
        desk.brain.memory.version = Keeper.version; Report.note("STARTED Freebird \(Keeper.version)")
        desk.watchTheClock(); desk.watchForPictures(desk.key, panel)
        desk.brain.watchFront()
        keeper = Keeper(desk: desk, busy: { [weak self] in
            guard let self else { return true }
            return self.desk.brain.busy || self.desk.brain.studio.job != nil || self.desk.brain.question != nil || self.desk.listening || self.desk.typing || self.desk.draftWaiting || self.desk.speaker.isSpeaking || self.windowOpen || self.leaving
        })
        keeper.start()
        desk.turnOn()
        if let i = CommandLine.arguments.firstIndex(of: "--hear"), i + 1 < CommandLine.arguments.count {
            let start = Date(); setvbuf(stdout, nil, _IOLBF, 0)
            if !CommandLine.arguments.contains("--send") { desk.rehearsal = { print(String(format: "%.1fs WOULD SEND: ", Date().timeIntervalSince(start)) + $0) } }       // only shows what it would send, unless told to
            if let k = CommandLine.arguments.firstIndex(of: "--keys"), k + 1 < CommandLine.arguments.count { desk.pretendToPress(CommandLine.arguments[k + 1].split(separator: ",").compactMap { Double($0) }) }
            desk.pretendToHear(URL(fileURLWithPath: CommandLine.arguments[i + 1]))
            if let k = CommandLine.arguments.firstIndex(of: "--leave"), k + 1 < CommandLine.arguments.count, let s = Double(CommandLine.arguments[k + 1]) { Task { try? await Task.sleep(for: .seconds(s)); NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidSleepNotification, object: nil) } }       // as if the screen went dark
        }
        if Bundle.main.bundleIdentifier == nil, let i = CommandLine.arguments.firstIndex(of: "--connect"), i + 1 < CommandLine.arguments.count, let k = Connections.known.first(where: { $0.name == CommandLine.arguments[i + 1] }) { desk.connect(k) }
        // Pasting a picture for testing, from a clipboard of its own: --paste FILE keys|held|click|clip|say
        if Bundle.main.bundleIdentifier == nil, let i = CommandLine.arguments.firstIndex(of: "--paste"), i + 2 < CommandLine.arguments.count, let d = try? Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[i + 1])) {
            let how = CommandLine.arguments[i + 2], b = NSPasteboard(name: .init("freebird-test-\(ProcessInfo.processInfo.processIdentifier)")), number = panel.windowNumber; desk.hand.board = b
            Task { @MainActor in
                if how == "keys" { try? await Task.sleep(for: .seconds(2)); desk.startTyping() }
                try? await Task.sleep(for: .seconds(1)); b.clearContents(); if CommandLine.arguments[i + 1].hasSuffix(".txt") { b.setString(String(decoding: d, as: UTF8.self), forType: .string) } else { b.setData(d, forType: .png) }; try? await Task.sleep(for: .seconds(1))
                desk.brain.log?("BEFORE offers \(desk.hand.offer != nil), has \(desk.hand.items.count), listening \(desk.listening)")
                func mouse(_ t: NSEvent.EventType, _ p: NSPoint) { NSEvent.mouseEvent(with: t, location: p, modifierFlags: .control, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: number, context: nil, eventNumber: 0, clickCount: 1, pressure: 1).map { NSApp.postEvent($0, atStart: false) } }
                switch how {
                case "keys": NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, characters: "v", charactersIgnoringModifiers: "v", isARepeat: false, keyCode: 9).map { NSApp.postEvent($0, atStart: false) }
                case "held": for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: down); e?.flags = [.maskCommand, .maskControl]; e?.post(tap: .cghidEventTap) }
                case "clip": desk.chooseFiles(); try? await Task.sleep(for: .seconds(3))
                case "click": let p = NSPoint(x: 28 + 22 + 90, y: 28 + 66 + 21); mouse(.leftMouseDown, p); mouse(.leftMouseUp, p)
                default: break
                }
                try? await Task.sleep(for: .seconds(1)); desk.brain.log?("AFTER has \(desk.hand.items.count) \(desk.hand.items.first?.name ?? ""), listening \(desk.listening)"); b.releaseGlobally()
            }
        }
        // Talking, typing, then talking again, for testing: --hear A --mix "typed words" B
        if Bundle.main.bundleIdentifier == nil, let i = CommandLine.arguments.firstIndex(of: "--mix"), i + 2 < CommandLine.arguments.count {
            let typed = CommandLine.arguments[i + 1], next = URL(fileURLWithPath: CommandLine.arguments[i + 2]); let d = desk!; d.rehearsal = { d.brain.log?("ONE MESSAGE: \($0)") }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(8)); desk.brain.log?("SAID SO FAR: \(desk.words)")
                for c in typed { if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, characters: String(c), charactersIgnoringModifiers: String(c), isARepeat: false, keyCode: 0) { panel.sendEvent(e) }; try? await Task.sleep(for: .milliseconds(25)) }
                try? await Task.sleep(for: .seconds(3)); desk.brain.log?("IN THE BOX: \(desk.draft) | listening \(desk.listening)"); desk.pretendToHear(next)
                try? await Task.sleep(for: .seconds(7)); desk.brain.log?("TALKING AGAIN: \(desk.words)"); desk.imDone()
            }
        }
        // Muting in the middle of a recording, for testing: --mutes 3,6
        if Bundle.main.bundleIdentifier == nil, let i = CommandLine.arguments.firstIndex(of: "--mutes"), i + 1 < CommandLine.arguments.count {
            for s in CommandLine.arguments[i + 1].split(separator: ",").compactMap({ Double($0) }) { Task { @MainActor in try? await Task.sleep(for: .seconds(s)); desk.brain.log?("BEFORE \(desk.muted) \(desk.words.count)"); desk.muteMic(); try? await Task.sleep(for: .seconds(1.5)); desk.brain.log?("MUTED \(desk.muted) \(desk.words.count) letters: \(desk.turn.title)") } }
        }
        // Real key presses in our own card, for testing: --type "words", with | for Shift + Return
        if Bundle.main.bundleIdentifier == nil, let i = CommandLine.arguments.firstIndex(of: "--type"), i + 1 < CommandLine.arguments.count {
            let s = CommandLine.arguments[i + 1]; Task { @MainActor in
                try? await Task.sleep(for: .seconds(2)); desk.startTyping(); try? await Task.sleep(for: .seconds(1))
                for c in s {
                    let ret = c == "|", k = ret ? "\r" : String(c)
                    for t in [NSEvent.EventType.keyDown, .keyUp] { if let e = NSEvent.keyEvent(with: t, location: .zero, modifierFlags: ret ? .shift : [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil, characters: k, charactersIgnoringModifiers: k, isARepeat: false, keyCode: ret ? 36 : 0) { panel.sendEvent(e) } }
                    try? await Task.sleep(for: .milliseconds(8))
                }
                desk.brain.log?("TYPED")
            }
        }
        // The Mac's voice in real situations, for testing, turned down: --lines
        if CommandLine.arguments.contains("--log"), CommandLine.arguments.contains("--lines") {
            Speaker.volume = 0.03; let d = desk!, s = d.speaker; func say(_ t: String) { d.brain.log?(t) }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(4)); let was = d.voice; d.voice = "mac"; s.isOn = true
                s.murmur("I'll open the Dictation settings and check which microphone is selected."); try? await Task.sleep(for: .seconds(1.2)); say("ANSWER comes in the middle")
                await withCheckedContinuation { c in s.say("Dictation is on. It's using the wrong microphone. Want me to switch it to your iPhone?") { c.resume() } }; say("ANSWER finished")
                for b in ["Your board is here", "New item adds a task", "Filter by person"] { let t = Date(); await s.beside(b); say(String(format: "BUBBLE said in %.1fs", Date().timeIntervalSince(t))) }
                let t = Date(); await withCheckedContinuation { c in s.say("I went through the folder and sorted it. " + String(repeating: "This part has more details about one of the files. ", count: 12)) { c.resume() } }; say(String(format: "LONG one said in %.1fs", Date().timeIntervalSince(t)))
                s.murmur("This one gets stopped in the middle, because they clicked Mute."); try? await Task.sleep(for: .seconds(0.8)); s.stop(); try? await Task.sleep(for: .seconds(0.3)); say("STOPPED, still talking: \(s.isSpeaking)")
                d.voice = was; try? await Task.sleep(for: .seconds(0.5)); exit(0)
            }
        }
        // Each voice says hello, for testing, turned down: --voices marin,vale,mac
        // Works in the packaged app as well, because that's where voices once went silent when the test tool was fine.
        if CommandLine.arguments.contains("--log"), let i = CommandLine.arguments.firstIndex(of: "--voices"), i + 1 < CommandLine.arguments.count {
            ChatVoice.volume = 0.03; Speaker.volume = 0.03; if let k = CommandLine.arguments.firstIndex(of: "--slow"), k + 1 < CommandLine.arguments.count { ChatVoice.slow = Double(CommandLine.arguments[k + 1]) ?? 0 }; let list = CommandLine.arguments[i + 1].split(separator: ",").map(String.init), d = desk!, was = d.voice
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(4))
                for v in list { let t = Date(); var heard: Double?; d.brain.log?("TRY \(v)"); d.tryVoice(v); while d.trying == v, Date().timeIntervalSince(t) < 15 { if heard == nil, d.sounding { heard = Date().timeIntervalSince(t) }; try? await Task.sleep(for: .milliseconds(30)) }
                    d.brain.log?("\(v): sound after \(heard.map { String(format: "%.1fs", $0) } ?? "NEVER"), \(d.trying == v ? "STUCK" : "finished") at \(String(format: "%.1fs", Date().timeIntervalSince(t)))") }
                d.voice = was; try? await Task.sleep(for: .seconds(0.5)); exit(0)
            }
        }
        if Bundle.main.bundleIdentifier == nil, CommandLine.arguments.contains("--bring") { desk.brain.bringOver() }
        if Bundle.main.bundleIdentifier == nil, let i = CommandLine.arguments.firstIndex(of: "--answer"), i + 1 < CommandLine.arguments.count {
            // Several recordings, with commas between them, answer one after another. Nobody is at a test Mac, so a locked screen doesn't count.
            desk.brain.isLocked = { false }; if CommandLine.arguments.contains("--ask") { desk.pretendTheyTalked() }
            desk.pretendToAnswer(CommandLine.arguments[i + 1].split(separator: ",").map { URL(fileURLWithPath: String($0)) })
        }
        if let i = CommandLine.arguments.firstIndex(of: "--ask"), i + 1 < CommandLine.arguments.count { let t = CommandLine.arguments[i + 1]; if CommandLine.arguments.contains("--answer") { desk.brain.hear(t) } else { desk.type(t) } }      // as if said out loud, or as if typed
        // Clicking in the box, or clicking away from it, counts too.
        for (n, on) in [(NSWindow.didBecomeKeyNotification, true), (NSWindow.didResignKeyNotification, false)] {
            NotificationCenter.default.addObserver(forName: n, object: panel, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { guard let d = self?.desk, !d.listening, d.typing != on else { return }; d.typing = on }
            }
        }
        NSApp.mainMenu = menuBar()
        if !UserDefaults.standard.bool(forKey: "setUp") { openSetup() } else if !UserDefaults.standard.bool(forKey: "madeItYours") { UserDefaults.standard.set(true, forKey: "madeItYours"); openSettings(.talking) }
    }
    /// The words at the top of the screen when one of our windows is open. Without them, copy and paste don't work in the type box.
    private func menuBar() -> NSMenu {
        let bar = NSMenu()
        func part(_ t: String, _ items: [(String, Selector, String)]) {
            let m = NSMenu(title: t), i = NSMenuItem(); for (n, s, k) in items { let x = NSMenuItem(title: n, action: s, keyEquivalent: k); if responds(to: s) { x.target = self }; m.addItem(x) }; i.submenu = m; bar.addItem(i)
        }
        part("Freebird", [("Settings…", #selector(openSettingsWindow), ","), ("Quit Freebird", #selector(quit), "")])       // no shortcut for Quit: they'd mean the app behind the card
        part("Edit", [("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")])
        part("Window", [("Close", #selector(NSWindow.performClose(_:)), "w")])
        return bar
    }
    private func watchEscape() {
        if let w = escapeWatch { NSEvent.removeMonitor(w) }
        escapeWatch = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard e.keyCode == 53 else { return }
            MainActor.assumeIsolated {
                guard let me = self, let d = me.desk, d.brain.busy, Date().timeIntervalSince(d.brain.hands.lastEscape) > 0.6 else { return }
                if Date().timeIntervalSince(me.escape) < 1 { d.stop() } else { me.escape = Date() }
            }
        }
    }
    func applicationWillTerminate(_ n: Notification) { desk.brain.shutDown(); Handed.clear() }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // A click on the Dock icon opens it, ready to listen.
        desk.shown = true
        if !windowOpen, !desk.brain.busy, !desk.listening || desk.reading { if desk.mostlyTypes { desk.startTyping() } else { desk.tapOrb() } }
        return false
    }
    func applicationDockMenu(_ a: NSApplication) -> NSMenu? { let m = NSMenu(); menuNeedsUpdate(m); return m }

    private var doorstep: CGPoint { CGPoint(x: panel.frame.minX + 52, y: panel.frame.maxY - 62) }
    /// Accessibility measures from the top left of the main screen. Windows measure from the bottom left.
    private func point(_ place: CGRect?, _ title: String) async {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let r = place.map { CGRect(x: $0.minX, y: top - $0.maxY, width: $0.width, height: $0.height) }
        if let r { panel.makeRoom(for: r) }
        let quick = Date().timeIntervalSince(lastPlace) < 0.6
        await stage.go(to: r, saying: title, from: doorstep, quick: quick)
        lastPlace = Date()
    }
    /// The first few times it also says where it is. After that, seeing it fly there is enough.
    private func flyUp() {
        guard !stage.isOn, let w = item.button?.window?.frame else { return }
        let times = UserDefaults.standard.integer(forKey: "putAway"); UserDefaults.standard.set(times + 1, forKey: "putAway")
        let from = CGPoint(x: panel.frame.maxX - 28 - 34 - 23, y: panel.frame.maxY - 38 - 5), to = CGPoint(x: w.midX, y: w.minY - 34)
        Task { await stage.flyOff(from: from, to: to, saying: times < 3 ? "I'm up here. Click me to come back." : "") }
    }
    private func refresh() {
        if desk.shown != panel.isVisible { if desk.shown { if !stage.isOn { stage.show(nil) }; panel.orderFrontRegardless() } else { panel.orderOut(nil); flyUp() } }
        let now = desk.live ? "waveform" : desk.brain.question != nil ? "arrow.down.circle.fill" : desk.brain.busy ? "ellipsis.bubble.fill" : "bird"
        if now != icon { icon = now; item.button?.image = now == "bird" ? Bird.menuIcon : NSImage(systemSymbolName: now, accessibilityDescription: "Freebird") }
        if desk.wantsKeyboard, desk.focusAsk != asked || desk.listening, !panel.isKeyWindow { panel.makeKeyAndOrderFront(nil) }
        asked = desk.focusAsk
        if !desk.wantsKeyboard, panel.isKeyWindow { panel.dropKeyboard(); if NSApp.isActive, !windowOpen { desk.brain.giveBack() } }
        switch desk.brain.phase {
        case .working, .thinking:
            stage.letGo()
            let fresh = !stage.isOn
            stage.show(NSColor(Look.calm), edge: !desk.brain.inBackground)
            if fresh, !desk.brain.inBackground {
                desk.birdHome = false
                // Answer right away. The thinking takes a few seconds, and silence feels broken.
                stage.speak(["On it!", "Okay!", "Let me see.", "Sure thing!"].randomElement()!, from: doorstep)
            }
        case .asking: stage.show(NSColor(Look.ask))
        case .done where !leaving && stage.isOn:
            leaving = true
            Task {
                try? await Task.sleep(for: .milliseconds(60))      // let the card reach its new size
                await self.stage.goHome(CGPoint(x: self.panel.frame.maxX - 28 - 34 - 23, y: self.panel.frame.maxY - 38 - 5))
                self.leaving = false
                if ![.working, .thinking, .asking].contains(self.desk.brain.phase) { self.stage.show(nil); self.desk.birdHome = true }
            }
        default: if !leaving { stage.show(nil); if !desk.birdHome { desk.birdHome = true }; if desk.brain.phase == .resting { panel.goHome() } }
        }
    }

    /// Only what someone might want on an ordinary day. Everything that is set once and left alone is in Settings.
    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        if !Hands.allowed || CodexClient.locate() == nil || Listener.microphoneRefused && !desk.mostlyTypes { add(m, "Finish Setup…", #selector(openSetup)); m.addItem(.separator()) }
        // Easy to skip in the beginning, and then there was no way back to it.
        else if !Hands.maySee { add(m, "Let me see the screen better…", #selector(openEyes)); m.addItem(.separator()) }
        if let v = desk.update { add(m, "Update now to \(v)", #selector(checkNow)); m.addItem(.separator()) }
        add(m, "What we said…", #selector(openTalk)); add(m, "What I remember…", #selector(openNotes)); add(m, "Start fresh", #selector(fresh))
        m.addItem(.separator())
        add(m, "Tell us how it's going…", #selector(openReport)); add(m, "Where are my files?", #selector(openFiles)); add(m, "Settings…", #selector(openSettingsWindow)); add(m, desk.shown ? "Put away" : "Show", #selector(pressToggle)); add(m, "Quit", #selector(quit))
        m.addItem(.separator()); let v = NSMenuItem(title: keeper.line, action: nil, keyEquivalent: ""); v.isEnabled = false; m.addItem(v)
    }
    /// The speaker button: on, off, or pick another by hearing it.
    private func fillVoices(_ m: NSMenu) {
        add(m, "Talk out loud", #selector(voiceOn)).state = desk.talksBack ? .on : .off
        add(m, "Just show me the words", #selector(voiceOff)).state = desk.talksBack ? .off : .on
        m.addItem(.separator()); add(m, "Pick a voice…", #selector(openVoicePart))
    }
    @discardableResult private func add(_ m: NSMenu, _ t: String, _ s: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: t, action: s, keyEquivalent: ""); i.target = self; m.addItem(i); return i
    }
    @objc func openSettingsWindow() { openSettings(.talking) }
    @objc func openVoicePart() { openSettings(.voice) }
    @objc func openNotes() { openSettings(.memory) }
    @objc func openFiles() { openSettings(.files) }
    private func openSettings(_ part: SettingsView.Part) {
        settings?.close()
        func leave() { settings?.close(); settings = nil; desk.shown = true }
        let levers = SettingsView.Levers(version: { [weak self] in self?.keeper.line ?? "" },
            updatesItself: Binding { [weak self] in self?.keeper.on ?? true } set: { [weak self] in self?.keeper.on = $0; self?.desk.objectWillChange.send() },
            opensAtStart: Binding { SMAppService.mainApp.status == .enabled } set: { [weak self] in if $0 { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }; self?.desk.objectWillChange.send() },
            sendsVoice: Binding { [weak self] in self?.desk.sendsVoice ?? true } set: { [weak self] in self?.desk.sendsVoice = $0 },
            // It never switches versions while a window is open, so this one goes first.
            check: { [weak self] in leave(); self?.checkNow() }, report: { [weak self] in leave(); self?.openReport() }, setup: { [weak self] in leave(); self?.openSetup() },
            bring: { [weak self] in leave(); self?.desk.note = nil; self?.desk.brain.bringOver() })
        settings = window("Freebird Settings", SettingsView(desk: desk, levers: levers, part: part))
        settings?.setContentSize(NSSize(width: 820, height: 620)); settings?.center()
    }
    @objc func fresh() { desk.speaker.stop(); desk.brain.startFresh() }
    @objc func voiceOn() { desk.talksBack = true }
    @objc func voiceOff() { desk.wordsOnly() }
    @objc func checkNow() { desk.update == nil ? keeper.now() : keeper.updateNow() }
    @objc func openReport() {
        report?.close()
        report = window("Tell us how it's going", ReportView(memory: desk.brain.memory, version: Keeper.version.isEmpty ? "dev" : Keeper.version, done: { [weak self] in self?.report?.close(); self?.report = nil }, saved: { [weak self] u in
            NSWorkspace.shared.activateFileViewerSelecting([u]); self?.desk.shown = true; self?.desk.note = "It's on your Desktop, called Freebird report. Look it over before you share it."
        }))
    }
    @objc func pressToggle() { desk.toggle() }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func openTalk() { talk?.close(); talk = window("What we said", TalkView(lines: desk.brain.memory.talk())) }
    private func showOffer(_ o: [Brain.Offer]) {
        offer?.close()
        offer = window("What ChatGPT knows about you", OfferView(offers: o) { [weak self] kept in
            guard let self else { return }
            self.offer?.close(); self.offer = nil; self.desk.brain.keep(kept); self.desk.shown = true
            self.desk.note = kept.isEmpty ? "Okay, I didn't keep any of it." : "Got it. I'll remember \(kept.count == 1 ? "that" : "those \(kept.count) things"). You can change them any time in What I remember."
        })
    }
    /// The Mac asks the first time. After a no it stays quiet, so the right list is opened as well.
    @objc func openEyes() { if !CGRequestScreenCaptureAccess() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!) } }
    @objc func openSetup() {
        setup?.close()
        setup = window("Setup", SetupView(desk: desk, done: { [weak self] in if !UserDefaults.standard.bool(forKey: "setUp") { try? SMAppService.mainApp.register() }; UserDefaults.standard.set(true, forKey: "setUp"); UserDefaults.standard.set(true, forKey: "madeItYours"); self?.setup?.close(); self?.setup = nil }, again: UserDefaults.standard.bool(forKey: "setUp")))
    }
    private func window<V: View>(_ title: String, _ v: V) -> NSWindow {
        let w = NSWindow(contentViewController: NSHostingController(rootView: v))
        w.title = title; w.styleMask = [.titled, .closable, .resizable]; w.isReleasedWhenClosed = false; w.center()
        NSApp.activate(); w.makeKeyAndOrderFront(nil); return w
    }
}

let app = NSApplication.shared
if let i = CommandLine.arguments.firstIndex(of: "--pictures"), i + 1 < CommandLine.arguments.count {
    MainActor.assumeIsolated { _ = NSApplication.shared }
    Task { @MainActor in await Pictures.make(CommandLine.arguments[i + 1]); exit(Pictures.rules() ? 0 : 1) }
    RunLoop.main.run()
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--iconset"), i + 1 < CommandLine.arguments.count { MainActor.assumeIsolated { Bird.iconset(CommandLine.arguments[i + 1]) }; exit(0) }
if CommandLine.arguments.contains("--doctor") { exit(Status.report()) }
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
