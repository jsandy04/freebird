import AppKit
import Combine
import SwiftUI
import FreebirdCore

/// The pill floats above every app and never takes the keyboard away unless she is typing to it.
final class PillPanel: NSPanel {
    var wantsKeys = false
    override var canBecomeKey: Bool { wantsKeys }
    init(_ desk: Desk) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 400, height: 110), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false; backgroundColor = .clear; hasShadow = false; level = .statusBar; hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]; isMovableByWindowBackground = true
        let v = NSHostingView(rootView: PillView(desk: desk).onGeometryChange(for: CGSize.self) { $0.size } action: { [weak self] s in self?.fit(s) })
        v.sizingOptions = []
        contentView = v
    }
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
    @State private var notes: [Memory.Kind: [String]]
    init(memory: Memory) { self.memory = memory; _notes = State(initialValue: Self.load(memory)) }
    private static func load(_ m: Memory) -> [Memory.Kind: [String]] { Dictionary(uniqueKeysWithValues: Memory.Kind.allCases.map { ($0, m.notes($0)) }) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("What I remember").font(.system(size: 26, weight: .bold)).foregroundStyle(Look.ink)
                Text("Just tell me when something is wrong, or remove it here.").font(.system(size: 15)).foregroundStyle(Look.soft)
                if notes.values.allSatisfy(\.isEmpty) { Text("Nothing yet. I'll learn as we go.").font(.system(size: 17)).foregroundStyle(Look.ink) }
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
            }.padding(28).frame(maxWidth: .infinity, alignment: .leading)
        }.background(Look.paper).frame(minWidth: 480, minHeight: 420)
    }
}

struct SetupView: View {
    @ObservedObject var desk: Desk
    @State private var mic = Listener.microphoneAllowed
    @State private var speech = false
    @State private var problem: String?
    var done: () -> Void
    var preview = false

    private var hasApp: Bool { CodexClient.locate() != nil }
    @State private var hasHands = Hands.allowed
    private var ready: Bool { hasApp && desk.brain.signedIn && hasHands }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Let's get set up").font(.system(size: 26, weight: .bold)).foregroundStyle(Look.ink)
            Text("You only do this once. After that I open when your Mac starts, and the button at the top of your screen shows or hides me.").font(.system(size: 16)).foregroundStyle(Look.soft)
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
                Button { done(); if desk.brain.memory.isNew { desk.brain.getToKnowHer() } } label: {
                    Text(desk.brain.memory.isNew ? "Say hello" : "Done").font(.system(size: 17, weight: .semibold)).foregroundStyle(ready ? Look.onAccent : Look.soft).padding(.horizontal, 26).frame(height: 46)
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
