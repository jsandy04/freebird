import AppKit
import Combine
import SwiftUI
import FreebirdCore

/// The pill floats above every app and never takes the keyboard away unless she is typing to it.
final class PillPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    init(_ desk: Desk) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 400, height: 110), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; hasShadow = false; level = .statusBar; hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]; isMovableByWindowBackground = true; becomesKeyOnlyIfNeeded = true       // only the type box takes the keyboard
        let v = NSHostingView(rootView: PillView(desk: desk).onGeometryChange(for: CGSize.self) { $0.size } action: { [weak self] s in self?.fit(s) })
        v.sizingOptions = []
        contentView = v
    }
    /// Hands the keyboard back to the app they were using, so what it types next goes there.
    func dropKeyboard() { guard isKeyWindow else { return }; makeFirstResponder(nil); orderOut(nil); orderFrontRegardless() }
    private var home: NSRect?
    /// Steps aside when it would cover the thing being worked on.
    func makeRoom(for r: CGRect) {
        guard r.width < 700, frame.insetBy(dx: 10, dy: 10).intersects(r), let a = (screen ?? NSScreen.main)?.visibleFrame else { return }
        if home == nil { home = frame }
        let spots = [NSPoint(x: a.maxX - frame.width, y: a.minY), NSPoint(x: a.minX, y: a.minY), NSPoint(x: a.maxX - frame.width, y: a.maxY - frame.height), NSPoint(x: a.minX, y: a.maxY - frame.height)]
        if let p = spots.first(where: { !NSRect(origin: $0, size: frame.size).intersects(r) }) { setFrameOrigin(p) }
    }
    func goHome() { if let h = home { home = nil; setFrameOrigin(NSPoint(x: h.midX - frame.width / 2, y: h.minY)) } }
    private func fit(_ s: CGSize) {
        guard s.width > 1, let area = (screen ?? NSScreen.main)?.visibleFrame else { return }
        // Grows upward from the same spot, so it stays where she put it.
        let old = frame, placed = isVisible
        let mid = placed ? old.midX : area.midX, bottom = placed ? old.minY : area.minY
        let x = min(max(mid - s.width / 2, area.minX - 20), area.maxX - s.width + 20)
        setFrame(NSRect(x: x, y: min(max(bottom, area.minY - 20), area.maxY - s.height + 20), width: s.width, height: s.height), display: true)
    }
}

struct MemoryView: View {
    let memory: Memory
    let bring: () -> Void
    @ObservedObject private var book: KnowHow
    @State private var notes: [Memory.Kind: [String]]
    init(memory: Memory, bring: @escaping () -> Void) { self.memory = memory; self.bring = bring; book = memory.knowHow; _notes = State(initialValue: Self.load(memory)) }
    private static func load(_ m: Memory) -> [Memory.Kind: [String]] { Dictionary(uniqueKeysWithValues: Memory.Kind.allCases.map { ($0, m.notes($0)) }) }

    var body: some View {
        let lessons = book.all()
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("What I remember").font(.system(size: 26, weight: .bold)).foregroundStyle(Look.ink)
                Text("Just tell me when something is wrong, or remove it here.").font(.system(size: 15)).foregroundStyle(Look.soft)
                if notes.values.allSatisfy(\.isEmpty), lessons.isEmpty { Text("Nothing yet. I'll learn as we go.").font(.system(size: 17)).foregroundStyle(Look.ink) }
                ForEach(Memory.Kind.allCases, id: \.self) { k in
                    if let n = notes[k], !n.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(k.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.calm)
                            ForEach(n, id: \.self) { line in
                                HStack(alignment: .firstTextBaseline) {
                                    Text(line).font(.system(size: 16)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                                    Spacer()
                                    Button("Remove") { memory.forget(line); notes = Self.load(memory) }.buttonStyle(.plain).font(.system(size: 14)).foregroundStyle(Look.listen)
                                }.padding(.vertical, 5)
                            }
                        }
                    }
                }
                if !lessons.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Ways I've learned").font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.calm)
                        ForEach(lessons) { lesson in
                            HStack(alignment: .firstTextBaseline) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(lesson.title + " - " + lesson.state.rawValue).font(.system(size: 16, weight: .medium))
                                    Text(lesson.steps.joined(separator: ". ") + ".\n" + lesson.avoid).font(.system(size: 16)).fixedSize(horizontal: false, vertical: true)
                                }.foregroundStyle(Look.ink)
                                Spacer()
                                Button("Remove") { book.remove(lesson.id) }.buttonStyle(.plain).font(.system(size: 14)).foregroundStyle(Look.listen)
                            }.padding(.vertical, 5)
                        }
                    }
                }
                if Brain.canBringOver { VStack(alignment: .leading, spacing: 8) {
                    Text("Already use ChatGPT?").font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.calm)
                    Text("I can ask it what it knows about you while you watch. You pick what I keep.").font(.system(size: 15)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
                    Button(action: bring) {
                        Text("Bring it over from ChatGPT").font(.system(size: 16, weight: .semibold)).foregroundStyle(Look.onAccent).padding(.horizontal, 20).frame(height: 42).background(Look.calm, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }.padding(.top, 4) }
            }.padding(28).frame(maxWidth: .infinity, alignment: .leading)
        }.background(Look.paper).frame(minWidth: 480, minHeight: 420)
    }
}

/// What was said lately, so nothing is gone just because the card moved on.
struct TalkView: View {
    let lines: [Memory.Line]
    var body: some View {
        ScrollViewReader { r in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("What we said").font(.system(size: 26, weight: .bold)).foregroundStyle(Look.ink)
                    if lines.isEmpty { Text("Nothing yet.").font(.system(size: 17)).foregroundStyle(Look.ink) }
                    ForEach(Array(lines.enumerated()), id: \.element.id) { i, l in
                        if i == 0 || lines[i - 1].day != l.day { Text(l.day).font(.system(size: 15, weight: .semibold)).foregroundStyle(Look.calm) }
                        VStack(alignment: .leading, spacing: 8) {
                            if !l.asked.isEmpty { Text("You, \(l.time)").font(.system(size: 13)).foregroundStyle(Look.soft); Text(l.asked).font(.system(size: 16)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true) }
                            Text("Freebird").font(.system(size: 13)).foregroundStyle(Look.soft)
                            Text(l.said).font(.system(size: 17)).lineSpacing(3).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                        }.textSelection(.enabled).id(l.id)
                    }
                }.padding(28).frame(maxWidth: .infinity, alignment: .leading)
            }.onAppear { if let l = lines.last { r.scrollTo(l.id, anchor: .bottom) } }
        }.background(Look.paper).frame(minWidth: 480, minHeight: 460)
    }
}

/// What ChatGPT knows, with a checkbox by each. Nothing is saved until they click.
struct OfferView: View {
    let offers: [Brain.Offer]
    let keep: ([Brain.Offer]) -> Void
    @State private var on: Set<UUID>
    init(offers: [Brain.Offer], keep: @escaping ([Brain.Offer]) -> Void) { self.offers = offers; self.keep = keep; _on = State(initialValue: Set(offers.filter { !$0.personal }.map(\.id))) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("What ChatGPT knows about you").font(.system(size: 26, weight: .bold)).foregroundStyle(Look.ink)
                Text("Uncheck anything that's wrong or that you'd rather I didn't keep.").font(.system(size: 16)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            }.padding(.horizontal, 28).padding(.top, 26).padding(.bottom, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(Memory.Kind.allCases, id: \.self) { k in group(k.title, "", offers.filter { $0.kind == k && !$0.personal }) }
                    group("More personal", "These start unchecked. Check any you want me to know.", offers.filter(\.personal))
                }.padding(.horizontal, 28).padding(.bottom, 16).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 12) {
                Button { keep(offers.filter { on.contains($0.id) }) } label: { Text(on.isEmpty ? "Keep none" : "Keep these \(on.count)").font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.onAccent).padding(.horizontal, 26).frame(height: 46).background(Look.calm, in: RoundedRectangle(cornerRadius: 13, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain)
                Text("Saved on this Mac. You can remove any of them later.").font(.system(size: 14)).foregroundStyle(Look.soft)
            }.padding(.horizontal, 28).padding(.vertical, 18).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .top) { Look.line.frame(height: 1) }
        }.background(Look.paper).frame(minWidth: 520, minHeight: 480)
    }
    @ViewBuilder private func group(_ title: String, _ about: String, _ list: [Brain.Offer]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.calm)
                if !about.isEmpty { Text(about).font(.system(size: 14)).foregroundStyle(Look.soft) }
                ForEach(list) { o in
                    Button { if on.contains(o.id) { on.remove(o.id) } else { on.insert(o.id) } } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 11) {
                            Image(systemName: on.contains(o.id) ? "checkmark.square.fill" : "square").font(.system(size: 18)).foregroundStyle(on.contains(o.id) ? Look.calm : Look.soft)
                            Text(o.fact).font(.system(size: 16)).foregroundStyle(on.contains(o.id) ? Look.ink : Look.soft).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }.padding(.vertical, 6).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(on.contains(o.id) ? .isSelected : [])
                }
            }
        }
    }
}

/// Talk or type, and which voice. Shown after setup, and any time from the menu.
struct YoursView: View {
    @ObservedObject var desk: Desk
    var button: String, done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Make it yours").font(.system(size: 26, weight: .bold)).foregroundStyle(Look.ink)
            VStack(alignment: .leading, spacing: 10) {
                Text("How will you mostly use me?").font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.ink)
                HStack(spacing: 12) {
                    way("I'll talk", "Hold \(desk.keyChoice.label), say it, and let go.", "mic.fill", !desk.mostlyTypes) { desk.mostlyTypes = false }
                    way("I'll type", "Tap \(desk.keyChoice.label) and start typing.", "keyboard", desk.mostlyTypes) { desk.mostlyTypes = true }
                }
                Text("Both always work. This just sets what a quick tap does.").font(.system(size: 14)).foregroundStyle(Look.soft)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("How should I sound?").font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.ink)
                Text("Click one to hear it. The first takes a couple of seconds.").font(.system(size: 14)).foregroundStyle(Look.soft)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                    ForEach(ChatVoice.voices, id: \.self) { v in chip(v.capitalized, desk.talksBack && desk.voice == v, desk.trying == v) { desk.tryVoice(v) } }
                    chip("Mac's own", desk.talksBack && desk.voice == "mac", desk.trying == "mac") { desk.tryVoice("mac") }
                    chip("Just words", !desk.talksBack, false, quiet: true) { desk.wordsOnly() }
                }
                Text("The named voices use a little of your ChatGPT plan while they talk. My words always show on the screen too.").font(.system(size: 14)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            }
            Button { desk.speaker.stop(); done() } label: {
                Text(button).font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.onAccent).padding(.horizontal, 26).frame(height: 46)
                    .background(Look.calm, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            }.buttonStyle(.plain)
        }
        .padding(30).frame(width: 560, alignment: .leading).background(Look.paper)
    }
    private func way(_ t: String, _ s: String, _ icon: String, _ on: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            VStack(alignment: .leading, spacing: 7) {
                HStack { Image(systemName: icon).font(.system(size: 19)).foregroundStyle(on ? Look.calm : Look.soft); Spacer(); Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 19)).foregroundStyle(on ? Look.calm : Look.soft) }
                Text(t).font(.system(size: 18, weight: .semibold)).foregroundStyle(Look.ink)
                Text(s).font(.system(size: 14)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16).frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(on ? Look.calm : Look.line, lineWidth: on ? 2.5 : 1.5)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func chip(_ t: String, _ on: Bool, _ playing: Bool, quiet: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack(spacing: 7) {
                Image(systemName: quiet ? "text.bubble" : playing ? "speaker.wave.3.fill" : "play.fill").font(.system(size: 12)).symbolEffect(.variableColor.iterative, isActive: playing)
                Text(t).font(.system(size: 15, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(on ? Look.onAccent : Look.ink).frame(maxWidth: .infinity).frame(height: 42)
            .background(on ? Look.calm : Look.line.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct SetupView: View {
    @ObservedObject var desk: Desk
    @State private var permissionsDone = false
    @State private var mic = Listener.microphoneAllowed
    @State private var speech = false
    @State private var problem: String?
    var done: () -> Void
    var preview = false

    private var hasApp: Bool { CodexClient.locate() != nil }
    @State private var hasHands = Hands.allowed
    private var ready: Bool { hasApp && desk.brain.signedIn && hasHands }

    var body: some View {
        if permissionsDone {
            YoursView(desk: desk, button: desk.brain.memory.isNew ? "Say hello" : "Done") { done(); if desk.brain.memory.isNew { desk.brain.getToKnowHer() } }
        } else { permissions }
    }
    private var permissions: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Let's get set up").font(.system(size: 26, weight: .bold)).foregroundStyle(Look.ink)
            Text("You only do this once. After that I open when your Mac starts, keep myself up to date, and keep your Mac on so I'm always ready, and the bird at the top of your screen shows or hides me.").font(.system(size: 16)).foregroundStyle(Look.soft)
            VStack(spacing: 0) {
                row("The ChatGPT app", "It does the thinking, on the plan you already have.", hasApp, "Get it") { NSWorkspace.shared.open(URL(string: "https://chatgpt.com/download")!) }
                row("Signed in to ChatGPT", desk.brain.signedIn ? "You're in." : "Opens your browser. Come back here after.", desk.brain.signedIn, "Sign in") {
                    Task { do { if let u = try await desk.brain.signInPage() { NSWorkspace.shared.open(u) } } catch { problem = error.localizedDescription } }
                }
                row("Using your apps", "Your Mac opens a list called Accessibility. Turn on Freebird.", hasHands, "Allow") { Hands.askForPermission() }
                row("Microphone", Listener.hasMicrophone ? "So I can hear you. What you say is turned into words on this Mac." : "I don't see one, so you can type to me.", mic, Listener.microphoneRefused ? "Open Settings" : "Allow") {
                    if Listener.microphoneRefused { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!) } else { Task { mic = await Listener.askForMicrophone() } }
                }
                row("Seeing pictures", "Optional. Helps with pages that are mostly pictures. Your Mac calls it Screen Recording.", CGPreflightScreenCaptureAccess(), "Allow") { CGRequestScreenCaptureAccess() }
                row("Understanding speech", "A one-time download from Apple.", speech, "Download") { Task { do { try await Listener.prepare(); speech = true } catch { problem = error.localizedDescription } } }
            }
            if let problem { Text(problem).font(.system(size: 15)).foregroundStyle(Look.listen) }
            HStack {
                Button { permissionsDone = true } label: {
                    Text("Next").font(.system(size: 17, weight: .semibold)).foregroundStyle(ready ? Look.onAccent : Look.soft).padding(.horizontal, 26).frame(height: 46)
                        .background(ready ? Look.calm : Look.line, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }.buttonStyle(.plain).disabled(!ready)
                if !ready { Text("Finish the first three to start.").font(.system(size: 14)).foregroundStyle(Look.soft) }
            }
        }
        .padding(30).frame(width: 560, alignment: .leading).background(Look.paper)
        .task {
            if preview { speech = true; return }
            speech = (try? await Listener.prepare()) != nil
            while !Task.isCancelled { try? await desk.brain.connect(); await desk.brain.refreshAccount(); mic = Listener.microphoneAllowed; hasHands = Hands.allowed; Status.save(desk.brain, speech: speech); try? await Task.sleep(for: .seconds(4)) }
        }
    }
    private func row(_ t: String, _ s: String, _ ok: Bool, _ b: String, _ go: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            Image(systemName: ok ? "checkmark.circle.fill" : "circle").font(.system(size: 22)).foregroundStyle(ok ? Look.calm : Look.soft).accessibilityLabel(ok ? "Done" : "Not done")
            VStack(alignment: .leading, spacing: 2) {
                Text(t).font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.ink)
                Text(s).font(.system(size: 14)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if !ok { Button(b, action: go).controlSize(.large) }
        }.padding(.vertical, 12).overlay(alignment: .bottom) { Look.line.frame(height: 1) }
    }
}
