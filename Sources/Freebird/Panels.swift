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
                Text("What I remember").font(.round(28, .bold)).foregroundStyle(Look.ink)
                Text("Just tell me when something is wrong, or remove it here.").font(.system(size: 16)).foregroundStyle(Look.soft)
                if notes.values.allSatisfy(\.isEmpty), lessons.isEmpty { Text("Nothing yet. I'll learn as we go.").font(.system(size: 18)).foregroundStyle(Look.ink) }
                ForEach(Memory.Kind.allCases, id: \.self) { k in
                    if let n = notes[k], !n.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(k.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.calm)
                            ForEach(n, id: \.self) { line in
                                HStack(alignment: .firstTextBaseline) {
                                    Text(line).font(.system(size: 17)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                                    Spacer()
                                    Button { memory.forget(line); notes = Self.load(memory) } label: { Text("Remove").font(.round(15)).foregroundStyle(Look.listen).padding(.leading, 14).padding(.vertical, 4).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("Remove: \(line)")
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
                VStack(alignment: .leading, spacing: 8) {
                    Text("Already use ChatGPT?").font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.calm)
                    Text("I can ask it what it knows about you while you watch. You pick what I keep.").font(.system(size: 15)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
                    Big("Bring it over from ChatGPT", wide: false, bring)
                }.padding(.top, 4)
            }.padding(28).frame(maxWidth: .infinity, alignment: .leading)
        }.background(Look.paper).frame(minWidth: 480, minHeight: 420)
    }
}

/// What was said lately, so nothing is gone just because the card moved on.
struct TalkView: View {
    /// Newest first, so the last thing said is right there without scrolling.
    let lines: [Memory.Line]
    init(lines: [Memory.Line]) { self.lines = lines.reversed() }
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) { Text("What we said").font(.round(28, .bold)).foregroundStyle(Look.ink); Text("Newest first.").font(.system(size: 15)).foregroundStyle(Look.soft) }
                    if lines.isEmpty { Text("Nothing yet.").font(.system(size: 17)).foregroundStyle(Look.ink) }
                    ForEach(Array(lines.enumerated()), id: \.element.id) { i, l in
                        if i == 0 || lines[i - 1].day != l.day { Text(l.day).font(.system(size: 15, weight: .semibold)).foregroundStyle(Look.calm) }
                        VStack(alignment: .leading, spacing: 8) {
                            if !l.asked.isEmpty { Text("You, \(l.time)").font(.round(14)).foregroundStyle(Look.soft); Text(l.asked).font(.system(size: 17)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true) }
                            Text("Freebird").font(.round(14)).foregroundStyle(Look.soft)
                            Text(l.said).font(.system(size: 18)).lineSpacing(3).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                        }.textSelection(.enabled).id(l.id)
                    }
                }.padding(28).frame(maxWidth: .infinity, alignment: .leading)
            }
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
                Text("What ChatGPT knows about you").font(.round(28, .bold)).foregroundStyle(Look.ink)
                Text("Uncheck anything that's wrong or that you'd rather I didn't keep.").font(.system(size: 16)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            }.padding(.horizontal, 28).padding(.top, 26).padding(.bottom, 14)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(Memory.Kind.allCases, id: \.self) { k in group(k.title, "", offers.filter { $0.kind == k && !$0.personal }) }
                    group("More personal", "These start unchecked. Check any you want me to know.", offers.filter(\.personal))
                }.padding(.horizontal, 28).padding(.bottom, 16).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 12) {
                Big(on.isEmpty ? "Keep none" : "Keep these \(on.count)", wide: false) { keep(offers.filter { on.contains($0.id) }) }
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
