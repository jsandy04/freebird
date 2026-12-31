import AppKit
import Combine
import FreebirdCore
import SwiftUI
import UniformTypeIdentifiers

/// Pictures and files on their way to the bird. They can paste, drag, click the button that shows up after copying one, or just say "this picture".
@MainActor
final class Handing: ObservableObject {
    @Published private(set) var items: [Handed] = []
    /// They copied one and haven't added it. Only its kind is known. Nothing on the clipboard is read until they add it.
    @Published private(set) var offer: Handed.Kind?
    @Published private(set) var sorry: String?
    /// What was on the clipboard when they started talking. Words count only if they were copied since then, so an old copy never slips in.
    var talkingSince: Int?
    var copiedWords: Bool { talkingSince.map { board.changeCount != $0 && board.changeCount != done } == true && Handed.waiting(board) == nil && board.types?.contains(.string) == true }
    @Published var dragging = false
    var board = NSPasteboard.general
    /// How often the clipboard had changed when it was last looked at, when that was, and the one that has been dealt with.
    private var seen: Int, at = Date.distantPast, done = -1

    init() {
        seen = NSPasteboard.general.changeCount
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.notice() } }
        Hands.putBack = { [weak self] was, now in guard let self else { return }; if self.done == was { self.done = now }; if self.seen == was { self.seen = now } else { self.seen = now; self.at = .distantPast } }
    }
    /// Costs nothing: it reads a number, and the labels only if that number changed.
    func notice() {
        let n = board.changeCount
        if n != seen { seen = n; at = Date(); if sorry != nil { sorry = nil } }
        let kind = copiedWords ? .words : n != done && Date().timeIntervalSince(at) < 600 ? Handed.waiting(board) : nil
        if kind != offer { offer = kind }
    }
    func add() { notice(); if copiedWords { addWords(); return }; guard Handed.waiting(board) != nil else { return }; done = board.changeCount; offer = nil; put(Handed.paste(board)) }
    func addWords() { done = board.changeCount; offer = nil; if let h = board.string(forType: .string).flatMap(Handed.words) { put(([h], nil)) } }
    func take(_ files: [URL]) { put(Handed.take(files)) }
    func take(_ picture: Data) { put(Handed.picture(picture).map { ([$0], nil) } ?? ([], "I couldn't read that picture.")) }
    private func put(_ r: (got: [Handed], sorry: String?)) {
        let room = Handed.most - items.count; r.got.dropFirst(max(0, room)).forEach { $0.putBack() }
        items += r.got.prefix(max(0, room)); sorry = r.got.count > room ? "I can take \(Handed.most) at a time." : r.sorry
        if let last = r.got.last, r.got.count <= room { AccessibilityNotification.Announcement("\(last.kind == .picture ? "Picture" : last.kind == .words ? "Words" : "File") added").post() }
    }
    func remove(_ h: Handed) { items.removeAll { $0 == h }; h.putBack() }
    func clear() { items.forEach { $0.putBack() }; items = []; sorry = nil; done = board.changeCount; offer = nil }
    /// They mentioned it, so it goes on the card right then, where they can see it and take it off.
    func heard(_ words: String) {
        guard items.isEmpty, let m = Handed.meant(words) else { return }
        notice(); guard board.changeCount != done, m == .copied || offer != nil, Handed.waiting(board) != nil else { return }
        add()
    }
    /// Off the card and on its way. An older one they never added isn't offered again.
    func send() -> [Handed] { let i = items; items = []; sorry = nil; if offer != nil { done = board.changeCount; offer = nil }; return i }
    func pose(_ i: [Handed], offer o: Handed.Kind?) { items = i; offer = o }

    func drop(_ from: [NSItemProvider]) -> Bool {
        var any = false
        for p in from.prefix(Handed.most) {
            if p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                any = true; _ = p.loadObject(ofClass: URL.self) { [weak self] u, _ in if let u { Task { @MainActor in self?.take([u]) } } }
            } else if p.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                any = true; p.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] d, _ in if let d { Task { @MainActor in self?.take(d) } } }
            }
        }
        return any
    }
}

/// Sits right above the row to talk or type in.
struct HandRow: View {
    @ObservedObject var hand: Handing
    let offers: Bool
    var talking = false
    var shows: Bool { !hand.items.isEmpty || offers && hand.offer != nil || hand.sorry != nil }
    var body: some View {
        if shows {
            VStack(alignment: .leading, spacing: 8) {
                if !hand.items.isEmpty {
                    HStack(spacing: 10) {
                        ForEach(hand.items) { h in
                            tile(h).overlay(alignment: .topTrailing) {
                                Button { hand.remove(h) } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 21)).symbolRenderingMode(.palette).foregroundStyle(Look.paper, Look.ink).frame(width: 30, height: 30).contentShape(Rectangle()) }
                                    .buttonStyle(.plain).offset(x: 12, y: -12).help("Take this off").accessibilityLabel("Take off \(h.name)")
                            }
                        }
                        if hand.items.count == 1, let h = hand.items.first {
                            Text(h.kind == .picture ? talking ? "I have your picture." : "I have your picture. Now tell me what to do with it." : h.kind == .words ? "“\(h.name)\(h.text.count > 70 ? "…" : "")”" : h.name).font(.system(size: 15)).foregroundStyle(Look.soft).lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.leading, 6)
                        }
                    }.padding(.top, 6)
                }
                if offers, let k = hand.offer {
                    Button { hand.add() } label: {
                        HStack(spacing: 9) {
                            Image(systemName: k == .picture ? "photo.badge.plus" : k == .words ? "text.badge.plus" : "doc.badge.plus").font(.system(size: 18, weight: .medium))
                            Text(k == .picture ? "Add the picture you copied" : k == .words ? "Add the words you copied" : "Add the file you copied").font(.round(16)).fixedSize()
                        }.foregroundStyle(Look.ink).padding(.horizontal, 15).frame(height: 42).overlay(RoundedRectangle(cornerRadius: 21, style: .circular).strokeBorder(Look.calm, lineWidth: 2)).contentShape(Rectangle())
                    }.buttonStyle(.plain).focusEffectDisabled()
                }
                if let s = hand.sorry { Text(s).font(.system(size: 15)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(.horizontal, 22).padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func tile(_ h: Handed) -> some View { Thumb(h: h, side: hand.items.count > 4 ? 52 : 64) }
}
struct Thumb: View {
    let h: Handed, side: CGFloat
    var body: some View {
        Group {
            if let t = h.thumb { Image(decorative: t, scale: 2).resizable().scaledToFill() }
            else { Image(systemName: h.kind == .words ? "text.quote" : "doc.fill").font(.system(size: side * 0.42)).foregroundStyle(Look.calm).frame(width: side, height: side).background(Look.line.opacity(0.6)) }
        }
        .frame(width: side, height: side).clipShape(RoundedRectangle(cornerRadius: side * 0.2, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: side * 0.2, style: .continuous).strokeBorder(Look.line, lineWidth: 1)).accessibilityLabel(h.name)
    }
}

extension Desk {
    /// The paperclip. While the window is up it doesn't count as them having gone quiet.
    func chooseFiles() {
        guard !choosing else { return }
        choosing = true; NSApp.activate()
        let p = NSOpenPanel(); p.allowsMultipleSelection = true; p.canChooseDirectories = false; p.canChooseFiles = true
        p.message = "Pick a picture or file for me. Hold Command to pick more than one."; p.prompt = "Attach"; p.level = .modalPanel
        p.begin { [weak self] r in
            guard let self else { return }
            self.choosing = false; self.gaveTime()
            if r == .OK { self.hand.take(p.urls); if !self.listening { self.startTyping() } }
        }
    }
    /// Hooks up everything that hands something over. Called once.
    func watchForPictures(_ key: HotKey, _ panel: NSPanel) {
        // Command V in the card. Words still paste as words.
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .leftMouseUp]) { [weak self, weak panel] e in
            guard let self, let panel, e.window === panel else { return e }
            if e.type != .keyDown {
                // While they hold Control to talk, the Mac takes a click for a right-click, and buttons do nothing. This makes it a plain click.
                guard e.modifierFlags.contains(.control), self.listening else { return e }
                return NSEvent.mouseEvent(with: e.type, location: e.locationInWindow, modifierFlags: [], timestamp: e.timestamp, windowNumber: e.windowNumber, context: nil, eventNumber: e.eventNumber, clickCount: e.clickCount, pressure: e.pressure) ?? e
            }
            guard e.modifierFlags.intersection([.command, .shift, .option]) == .command, e.charactersIgnoringModifiers?.lowercased() == "v", Handed.waiting(self.hand.board) != nil else { return e }
            self.hand.add(); return nil
        }
        key.onPaste = { [weak self] in self?.hand.add() }
        // While they talk, the keyboard belongs to whatever app they're in. So for those few seconds a copied picture pastes here instead.
        $listening.removeDuplicates().sink { [weak self, weak key] on in
            guard on else { key?.catchPaste(false); self?.hand.talkingSince = nil; return }
            self?.hand.talkingSince = self?.hand.board.changeCount
            Task { @MainActor in
                var front = NSWorkspace.shared.frontmostApplication?.processIdentifier, copied = self?.hand.board.changeCount
                while let self, self.listening {
                    // Off to find or copy something. That isn't being finished, however quiet it gets.
                    let f = NSWorkspace.shared.frontmostApplication?.processIdentifier, c = self.hand.board.changeCount
                    if f != front || c != copied { front = f; copied = c; self.busyUntil = Date().addingTimeInterval(12) }
                    self.hand.notice(); if self.choosing { self.gaveTime() }
                    key?.catchPaste(!self.reading && !self.byItself && (!self.brain.busy || self.brain.question != nil) && (self.hand.copiedWords || Handed.waiting(self.hand.board) != nil))       // never while the bird itself may be pasting
                    try? await Task.sleep(for: .milliseconds(350))
                }
                key?.catchPaste(false)
            }
        }.store(in: &bag)
        $words.removeDuplicates().sink { [weak self] w in guard let self, self.listening, !self.reading, !self.byItself else { return }; self.hand.heard(w) }.store(in: &bag)
        $typing.removeDuplicates().sink { [weak self] on in if on { self?.hand.notice() } }.store(in: &bag)
        hand.$items.map(\.isEmpty).removeDuplicates().sink { [weak self] none in self?.objectWillChange.send(); self?.gaveTime(); if !none { self?.shown = true } }.store(in: &bag)
    }
}
