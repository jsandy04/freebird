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
    var yours: NSWindow?, setup: NSWindow?, notes: NSWindow?, offer: NSWindow?, talk: NSWindow?, report: NSWindow?
    var bag = Set<AnyCancellable>()
    let menu = NSMenu()
    private var asked = 0
    private var keeper: Keeper!
    private var windowOpen: Bool { [setup, yours, notes].contains { $0?.isVisible == true } }
    private var leaving = false, escapeWatch: Any?
    private var icon = "", escape = Date.distantPast

    @objc func pressIcon() { if NSApp.currentEvent?.type == .rightMouseUp { desk.openMenu?() } else { desk.toggle() } }
    func applicationDidFinishLaunching(_ n: Notification) {
        if Bundle.main.bundleIdentifier == nil, let i = CommandLine.arguments.firstIndex(of: "--engine"), i + 1 < CommandLine.arguments.count { CodexClient.standIn = CommandLine.arguments[i + 1] }     // only while developing
        desk = Desk(); panel = PillPanel(desk)
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Bird.menuIcon
        item.button?.toolTip = "Show or hide your helper"
        item.button?.target = self; item.button?.action = #selector(pressIcon); item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        menu.delegate = self
        desk.openVoices = { [weak self] in guard let self else { return }; let m = NSMenu(); self.fillVoices(m); m.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) }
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
        desk.brain.remark = { [weak self] place, words in
            guard let self else { return }
            await self.point(place, "")
            self.stage.speak(words, from: self.doorstep)
            try? await Task.sleep(for: .seconds(0.5 + Double(words.count) / 30))
        }
        desk.brain.point = { [weak self] place, title in await self?.point(place, title) }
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
        }
        if Bundle.main.bundleIdentifier == nil, CommandLine.arguments.contains("--bring") { desk.brain.bringOver() }
        if Bundle.main.bundleIdentifier == nil, let i = CommandLine.arguments.firstIndex(of: "--answer"), i + 1 < CommandLine.arguments.count { desk.pretendToAnswer(URL(fileURLWithPath: CommandLine.arguments[i + 1])) }
        if let i = CommandLine.arguments.firstIndex(of: "--ask"), i + 1 < CommandLine.arguments.count { let t = CommandLine.arguments[i + 1]; if CommandLine.arguments.contains("--answer") { desk.brain.hear(t) } else { desk.type(t) } }      // as if said out loud, or as if typed
        // Clicking in the box, or clicking away from it, counts too.
        for (n, on) in [(NSWindow.didBecomeKeyNotification, true), (NSWindow.didResignKeyNotification, false)] {
            NotificationCenter.default.addObserver(forName: n, object: panel, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { guard let d = self?.desk, !d.listening, d.typing != on else { return }; d.typing = on }
            }
        }
        if !UserDefaults.standard.bool(forKey: "setUp") { openSetup() } else if !UserDefaults.standard.bool(forKey: "madeItYours") { openYours() }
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
    func applicationWillTerminate(_ n: Notification) { desk.brain.shutDown() }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // A click on the Dock icon opens it, ready to listen.
        desk.shown = true
        if !windowOpen, !desk.brain.busy, !desk.listening { if desk.mostlyTypes { desk.startTyping() } else { desk.tapOrb() } }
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
    private func refresh() {
        if desk.shown != panel.isVisible { if desk.shown { panel.orderFrontRegardless() } else { panel.orderOut(nil) } }
        let now = desk.listening ? "waveform" : desk.brain.busy ? "ellipsis.bubble.fill" : "bird"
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

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        if let e = desk.brain.energy {
            let i = NSMenuItem(title: "ChatGPT plan: \(e.left)% left right now, \(e.weekLeft)% this week", action: nil, keyEquivalent: ""); i.isEnabled = false; m.addItem(i); m.addItem(.separator())
        }
        add(m, "Type to me", #selector(typeInstead)); add(m, "What we said…", #selector(openTalk)); add(m, "What I remember…", #selector(openNotes)); add(m, "Start fresh", #selector(fresh))
        m.addItem(.separator())
        add(m, "Wait until I say “I'm done”", #selector(toggleDone)).state = desk.waitForDone ? .on : .off
        add(m, "Let ChatGPT hear my voice, so it gets me right", #selector(toggleHear)).state = desk.sendsVoice ? .on : .off
        add(m, "Use my apps without asking", #selector(toggleApps)).state = desk.brain.usesAnyApp ? .on : .off
        let voices = NSMenu(); fillVoices(voices)
        let vi = NSMenuItem(title: "My voice", action: nil, keyEquivalent: ""); vi.submenu = voices; m.addItem(vi)
        let keys = NSMenu()
        for c in HotKey.Choice.allCases { let i = add(keys, c.label, #selector(pickKey(_:))); i.representedObject = c.rawValue; i.state = c == desk.keyChoice ? .on : .off }
        let k = NSMenuItem(title: "Key to hold", action: nil, keyEquivalent: ""); k.submenu = keys; m.addItem(k)
        add(m, "Keep this Mac on", #selector(toggleKeepOn)).state = desk.keepsMacOn ? .on : .off
        add(m, "Open when my Mac starts", #selector(toggleLogin)).state = SMAppService.mainApp.status == .enabled ? .on : .off
        add(m, "Talk or type, and my voice…", #selector(openYours)); add(m, "Setup…", #selector(openSetup))
        add(m, desk.update.map { "Update now to \($0)" } ?? "Check for a new version", #selector(checkNow)); add(m, "Update by itself", #selector(toggleUpdates)).state = keeper.on ? .on : .off
        add(m, "Tell us how it's going…", #selector(openReport))
        m.addItem(.separator()); add(m, desk.shown ? "Put away" : "Show", #selector(pressToggle)); add(m, "Quit", #selector(quit))
        m.addItem(.separator()); let v = NSMenuItem(title: keeper.line, action: nil, keyEquivalent: ""); v.isEnabled = false; m.addItem(v)
    }
    /// Everything about the voice in one place: on or off, then which one.
    private func fillVoices(_ m: NSMenu) {
        m.autoenablesItems = false
        add(m, desk.talksBack ? "Voice is on" : "Voice is off (words only)", #selector(toggleVoice)).state = desk.talksBack ? .on : .off
        m.addItem(.separator())
        for v in ChatVoice.voices + ["mac"] {
            let i = add(m, v == "mac" ? "This Mac's voice (doesn't use your plan)" : v.capitalized, #selector(pickVoice(_:)))
            i.representedObject = v; i.state = v == desk.voice ? .on : .off; i.isEnabled = desk.talksBack
        }
        m.addItem(.separator()); add(m, "Hear them all…", #selector(openYours))
    }
    @discardableResult private func add(_ m: NSMenu, _ t: String, _ s: Selector) -> NSMenuItem {
        let i = NSMenuItem(title: t, action: s, keyEquivalent: ""); i.target = self; m.addItem(i); return i
    }
    @objc func typeInstead() { desk.startTyping() }
    @objc func openYours() {
        yours?.close()
        yours = window("Make it yours", YoursView(desk: desk, button: "Done") { [weak self] in UserDefaults.standard.set(true, forKey: "madeItYours"); self?.yours?.close(); self?.yours = nil })
    }
    @objc func fresh() { desk.speaker.stop(); desk.brain.startFresh() }
    @objc func toggleVoice() { desk.talksBack.toggle() }
    @objc func checkNow() { desk.update == nil ? keeper.now() : keeper.updateNow() }
    @objc func toggleUpdates() { keeper.on.toggle() }
    @objc func toggleHear() { desk.sendsVoice.toggle() }
    @objc func toggleKeepOn() { desk.keepsMacOn.toggle() }
    @objc func toggleDone() { desk.waitForDone.toggle() }
    @objc func openReport() {
        report?.close()
        report = window("Tell us how it's going", ReportView(memory: desk.brain.memory, version: Keeper.version.isEmpty ? "dev" : Keeper.version, done: { [weak self] in self?.report?.close(); self?.report = nil }, saved: { [weak self] u in
            NSWorkspace.shared.activateFileViewerSelecting([u]); self?.desk.shown = true; self?.desk.note = "It's on your Desktop, called Freebird report. Look it over before you share it."
        }))
    }
    @objc func toggleApps() { desk.brain.usesAnyApp.toggle() }
    @objc func pickVoice(_ i: NSMenuItem) { if let v = i.representedObject as? String { desk.tryVoice(v) } }
    @objc func pickKey(_ i: NSMenuItem) { if let r = i.representedObject as? String, let c = HotKey.Choice(rawValue: r) { desk.keyChoice = c } }
    @objc func toggleLogin() { if SMAppService.mainApp.status == .enabled { try? SMAppService.mainApp.unregister() } else { try? SMAppService.mainApp.register() } }
    @objc func pressToggle() { desk.toggle() }
    @objc func quit() { NSApp.terminate(nil) }
    @objc func openTalk() { talk?.close(); talk = window("What we said", TalkView(lines: desk.brain.memory.talk())) }
    @objc func openNotes() { notes?.close(); notes = window("What I remember", MemoryView(memory: desk.brain.memory) { [weak self] in guard let self else { return }; self.notes?.close(); self.desk.shown = true; self.desk.note = nil; self.desk.brain.bringOver() }) }
    private func showOffer(_ o: [Brain.Offer]) {
        offer?.close()
        offer = window("What ChatGPT knows about you", OfferView(offers: o) { [weak self] kept in
            guard let self else { return }
            self.offer?.close(); self.offer = nil; self.desk.brain.keep(kept); self.desk.shown = true
            self.desk.note = kept.isEmpty ? "Okay, I didn't keep any of it." : "Got it. I'll remember \(kept.count == 1 ? "that" : "those \(kept.count) things"). You can change them any time in What I remember."
        })
    }
    @objc func openSetup() {
        setup?.close()
        setup = window("Setup", SetupView(desk: desk, done: { [weak self] in if !UserDefaults.standard.bool(forKey: "setUp") { try? SMAppService.mainApp.register() }; UserDefaults.standard.set(true, forKey: "setUp"); UserDefaults.standard.set(true, forKey: "madeItYours"); self?.setup?.close(); self?.setup = nil }))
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
    Task { @MainActor in await Pictures.make(CommandLine.arguments[i + 1]); exit(0) }
    RunLoop.main.run()
    exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--iconset"), i + 1 < CommandLine.arguments.count { MainActor.assumeIsolated { Bird.iconset(CommandLine.arguments[i + 1]) }; exit(0) }
if CommandLine.arguments.contains("--doctor") { exit(Status.report()) }
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
