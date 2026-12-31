import SwiftUI
import FreebirdCore

enum Look {
    static func c(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            let v = a.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
        })
    }
    static let paper = c(0xFFFCF7, 0x1E2324), ink = c(0x1F2A2C, 0xF3EFE8), soft = c(0x5C686A, 0xA9B3B3), line = c(0xE4DED3, 0x363E3F)
    static let calm = c(0x1F7A72, 0x4FB8AC), listen = c(0xC2573A, 0xEE8460), ask = c(0xB27A12, 0xE9B44C), edge = c(0xCFC7B9, 0x4B5556)
    static let onAccent = c(0xFFFFFF, 0x14191A)
    /// The two warm colors that mean "you": gold like the beak when it waits for them, coral like the bird when the microphone is on. Both carry dark words.
    static let yours = c(0xF3B93F, 0xE9B44C), mic = c(0xF08C6C, 0xEE8460), night = c(0x1F2A2C, 0x14191A)
    static let key = c(0xFFFFFF, 0x2C3435)
}

extension Font {
    /// Titles and buttons are a little rounder than the words, like the bird.
    static func round(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font { .system(size: size, weight: w, design: .rounded) }
}

/// The big buttons, the same everywhere.
struct Big: View {
    enum Kind { case filled(Color, Color), outline }
    let text: String, kind: Kind, go: () -> Void
    var wide = true
    init(_ text: String, _ kind: Kind = .filled(Look.calm, Look.onAccent), wide: Bool = true, _ go: @escaping () -> Void) { self.text = text; self.kind = kind; self.wide = wide; self.go = go }
    private var fill: Color { if case .filled(let c, _) = kind { return c }; return .clear }
    private var ink: Color { if case .filled(_, let i) = kind { return i }; return Look.ink }
    private var edge: Color { if case .outline = kind { return Look.edge }; return .clear }
    var body: some View {
        Button(action: go) {
            Text(text).font(.round(18)).foregroundStyle(ink).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, wide ? 12 : 26).padding(.vertical, 11).frame(maxWidth: wide ? .infinity : nil, minHeight: 48)
                .background(fill, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(edge, lineWidth: 1.5)).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// Apple's glass, with enough of our own paper behind the words that they stay easy to read over anything.
struct GlassBack: View {
    let radius: CGFloat, solid: Bool
    @Environment(\.accessibilityReduceTransparency) private var plain
    var body: some View {
        if solid || plain {
            RoundedRectangle(cornerRadius: radius, style: .circular).fill(Look.paper).overlay(RoundedRectangle(cornerRadius: radius, style: .circular).strokeBorder(Look.line)).shadow(color: .black.opacity(0.18), radius: 18, y: 8)
        } else {
            // Glass takes on whatever is behind it, so the paper on top keeps the words readable over any page.
            ZStack { Glass26(radius: radius); RoundedRectangle(cornerRadius: radius, style: .circular).fill(Look.paper.opacity(0.84)); RoundedRectangle(cornerRadius: radius, style: .circular).strokeBorder(.white.opacity(0.22)) }
                .shadow(color: .black.opacity(0.22), radius: 16, y: 7)
        }
    }
}
private struct Glass26: NSViewRepresentable {
    let radius: CGFloat
    func makeNSView(context: Context) -> NSGlassEffectView { let g = NSGlassEffectView(); g.style = .regular; g.cornerRadius = radius; return g }
    func updateNSView(_ g: NSGlassEffectView, context: Context) { g.cornerRadius = radius }
}

/// A soft wave that follows her voice.
struct Waveform: View {
    let levels: [Double], color: Color
    var body: some View {
        Canvas { c, s in
            let n = levels.count, step = s.width / CGFloat(n), w = step * 0.55
            for (i, l) in levels.enumerated() {
                let edge = min(1, Double(min(i, n - 1 - i)) / 6 + 0.25), h = max(4, s.height * CGFloat(l) * edge)
                let r = CGRect(x: CGFloat(i) * step + (step - w) / 2, y: (s.height - h) / 2, width: w, height: h)
                c.fill(Path(roundedRect: r, cornerRadius: w / 2), with: .color(color.opacity(0.35 + 0.65 * min(1, l * 1.6))))
            }
        }.accessibilityHidden(true)
    }
}

struct PillView: View {
    @ObservedObject var desk: Desk
    private var draft: String { get { desk.draft } nonmutating set { desk.draft = newValue } }
    @State private var dropping = false
    /// A long request shows two lines until they ask for all of it, so the card never grows past the screen.
    @State private var wholeAsk = ""
    @Environment(\.accessibilityReduceMotion) private var still
    private var brain: Brain { desk.brain }

    private static let radius: CGFloat = 30, wide: CGFloat = 500, narrow: CGFloat = 430
    /// Nothing going on, so it is only the row to talk or type in. The rest of the card grows on top of that row, which never moves.
    private var idle: Bool { brain.phase == .resting && !desk.listening && !desk.gotIt && desk.note == nil && desk.pickUp == nil && desk.arrived == nil && !desk.showPlan && desk.news == nil && brain.studio.job == nil && brain.studio.ready == nil }

    var body: some View {
        let t = desk.turn, open = desk.open, small = !open, plain = t.side == .nobody || idle
        VStack(alignment: .leading, spacing: 0) {
            if open {
                if !idle {
                    header(t)
                    inside(t).padding(.horizontal, 22).padding(.top, t.side == .nobody ? 2 : 16).padding(.bottom, 7).frame(maxWidth: .infinity, alignment: .leading)
                }
                if idle || t.side == .nobody && !desk.live { strip }
                HandRow(hand: desk.hand, offers: desk.live && !desk.reading || desk.typing, talking: desk.live)
                reply(t)
            } else {
                if idle { tiny } else { snug(t) }
                HandRow(hand: desk.hand, offers: desk.live && !desk.reading, talking: desk.live).padding(.bottom, desk.hand.items.isEmpty && !(desk.live && desk.hand.offer != nil) ? 0 : 14)
            }
        }
        .frame(width: open ? Self.wide : !idle ? Self.narrow : desk.update == nil ? 228 : 330)       // even numbers, so it never drifts sideways as it changes size
        .overlay {
            // The same color runs around the whole card, so it can be told from across the room.
            if !plain { RoundedRectangle(cornerRadius: Self.radius, style: .circular).strokeBorder(t.fill, lineWidth: 3).allowsHitTesting(false) }
        }
        .overlay(alignment: .topLeading) { sizeTab(t, open, plain) }
        .overlay(alignment: .topTrailing) {
            if desk.birdHome {
                Button { desk.toggle() } label: { TalkingBird(on: desk.sounding && !still).frame(width: 46, height: 36).contentShape(Rectangle()) }
                    .buttonStyle(.plain).help("Put me away. I'll be up by the clock.").accessibilityLabel("Put away").offset(x: -34, y: -31).transition(.opacity)
            }
        }
        .overlay { if dropping { RoundedRectangle(cornerRadius: Self.radius, style: .circular).fill(Look.paper.opacity(0.93)).overlay { Label("Drop it right here", systemImage: "photo.badge.plus").font(.round(20)).foregroundStyle(Look.ink) }.overlay { RoundedRectangle(cornerRadius: Self.radius, style: .circular).strokeBorder(Look.calm, style: .init(lineWidth: 4, dash: [11, 8])) }.allowsHitTesting(false) } }
        .background { GlassBack(radius: Self.radius, solid: desk.solid) }
        .onDrop(of: [.fileURL, .image], isTargeted: $dropping) { desk.hand.drop($0) }
        .animation(still ? nil : .smooth(duration: 0.28), value: idle)
        .animation(still ? nil : .smooth(duration: 0.28), value: small)
        .animation(still ? nil : .easeInOut(duration: 0.22), value: t.side)
        .padding(.top, 38).padding([.horizontal, .bottom], 28)
        .fixedSize()
        .onChange(of: t.title) { _, now in if !idle { AccessibilityNotification.Announcement("\(now). \(t.line)").post() } }
    }

    // MARK: Big or small

    /// Always on the same corner, in every state, and it says what it does. The bird on the other corner is the one that puts everything away.
    private func sizeTab(_ t: Turn, _ open: Bool, _ plain: Bool) -> some View {
        Button { desk.resize() } label: {
            HStack(spacing: 6) {
                Image(systemName: open ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right").font(.system(size: 11.5, weight: .heavy))
                Text(open ? "Smaller" : "Bigger").font(.round(14)).fixedSize()
            }
            .foregroundStyle(plain ? Look.soft : t.ink).padding(.horizontal, 13).frame(height: 26)
            .background(plain ? Look.paper.opacity(desk.solid ? 1 : 0.94) : t.fill, in: UnevenRoundedRectangle(topLeadingRadius: 12, topTrailingRadius: 12)).contentShape(Rectangle())
        }.buttonStyle(.plain).offset(x: 34, y: -25).help(open ? "Make this card smaller" : "Show everything").accessibilityLabel(open ? "Make the card smaller" : "Make the card bigger")
    }
    /// Small, with nothing going on.
    private var tiny: some View {
        HStack(spacing: 8) {
            soft("Talk", "mic.fill", loud: true) { desk.tapOrb() }
            soft("Type", "keyboard", loud: false) { desk.startTyping() }
            if desk.update != nil { chip("Update") { desk.updateNow() }.help("Takes about ten seconds").accessibilityLabel("Update Freebird").padding(.horizontal, 4) }
        }.padding(10)
    }
    private func soft(_ word: String, _ icon: String, loud: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack(spacing: 7) { Image(systemName: icon).font(.system(size: 16, weight: .bold)); Text(word).font(.round(18)).fixedSize() }
                .foregroundStyle(loud ? Look.night : Look.ink).padding(.horizontal, 17).frame(height: 46).background(loud ? Look.mic : Look.line.opacity(0.5), in: Capsule()).contentShape(Capsule())
        }.buttonStyle(.plain)
    }
    /// Small, with something going on: whose turn it is, the one thing happening right now, and one button.
    private func snug(_ t: Turn) -> some View {
        let words = small(t)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 12) {
                sign(t).scaleEffect(0.88).frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 0) {
                    Text(t.title).font(.round(19, .bold)).fixedSize(horizontal: false, vertical: true)
                    if !words.line.isEmpty { Text(words.line).font(.system(size: 15, weight: .medium)).foregroundStyle(plainInk(t)).fixedSize(horizontal: false, vertical: true) }
                }.accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                HStack(spacing: 7) {
                    if desk.live && !desk.askingMac { micMute(t, words: false); corner("I'm done", "checkmark", t) { desk.imDone() } }
                    else if desk.needsThem { corner("Open", "arrow.up.left.and.arrow.down.right", t) { desk.resize() } }
                    else if !desk.gotIt {
                        if t.side == .nobody || desk.missed || desk.reading { Button { desk.tapOrb() } label: { Image(systemName: "mic.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(Look.night).frame(width: 38, height: 38).background(Look.mic, in: Circle()).overlay(Circle().strokeBorder(Look.night.opacity(t.side == .nobody ? 0 : 0.35), lineWidth: 1.5)).contentShape(Circle()) }.buttonStyle(.plain).help("Talk").accessibilityLabel("Talk") }
                        control(t)
                    }
                }
            }
            if !words.said.isEmpty { Text(words.said).font(.system(size: 17)).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.leading, 2).padding(.trailing, 6) }
        }
        .foregroundStyle(t.ink).padding(.leading, 14).padding(.trailing, 14).padding(.vertical, 13).frame(maxWidth: .infinity, alignment: .leading)
        .background(t.fill, in: RoundedRectangle(cornerRadius: Self.radius, style: .circular))
    }
    private func plainInk(_ t: Turn) -> Color { t.side == .nobody ? Look.soft : t.ink }
    /// The line under the title, and anything they'd want to read. Small never means cut short.
    private func small(_ t: Turn) -> (line: String, said: String) {
        if desk.live { return (desk.holdingKey ? "Let go when you're done." : desk.fuse > 0.5 && !desk.words.isEmpty ? "Finished? Or keep talking." : t.line, "") }
        if desk.gotIt { return (t.line, "") }
        if desk.needsThem { return ("I have something for you to read.", "") }
        let note = desk.missed || desk.lapsed ? "" : desk.note ?? ""
        switch brain.phase {
        case .thinking, .working, .asking: return (brain.note ?? brain.steps.last?.text ?? t.line, note)
        case .done, .trouble:
            if desk.making, let j = brain.studio.job { return ("\(j.stage).", note) }
            return (t.side == .you ? t.line : "", [Speaker.spoken(brain.saying), note].filter { !$0.isEmpty }.joined(separator: "\n\n"))
        case .resting:
            if let j = brain.studio.job { return ("\(j.stage).", note) }
            return (note.isEmpty && desk.news == nil ? t.line : "", note.isEmpty ? desk.news ?? "" : note)
        }
    }

    // MARK: Whose turn it is

    private func header(_ t: Turn) -> some View {
        HStack(spacing: 14) {
            sign(t).frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(t.title).font(.round(23, .bold)).fixedSize(horizontal: false, vertical: true)
                Text(t.line).font(.system(size: 15.5, weight: .medium)).foregroundStyle(t.side == .nobody ? Look.soft : t.ink).fixedSize(horizontal: false, vertical: true)
            }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            control(t)
        }
        .foregroundStyle(t.ink)
        .padding(.leading, 18).padding(.trailing, 16).padding(.top, 15).padding(.bottom, 13)
        .background(t.fill, in: UnevenRoundedRectangle(topLeadingRadius: Self.radius, topTrailingRadius: Self.radius, style: .circular))
    }
    @ViewBuilder private func sign(_ t: Turn) -> some View {
        ZStack {
            // Grows a little with their voice, right where it says it is listening.
            if t.side == .hearing, !still { Circle().fill(Color.white.opacity(0.28)).scaleEffect(1 + desk.level * 0.32).animation(.easeOut(duration: 0.12), value: desk.level) }
            Circle().fill(t.side == .nobody ? Look.calm.opacity(0.14) : t.side == .bird ? Look.onAccent.opacity(0.18) : Color.white.opacity(0.42))
            switch t.sign {
            case .app(let path): Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: 36, height: 36)
            case .symbol(let n): Image(systemName: n).font(.system(size: 21, weight: .semibold)).foregroundStyle(t.side == .nobody ? Look.calm : t.ink)
            }
        }.accessibilityHidden(true)
    }
    /// One thing in the corner: quiet while it talks, stop while it works, close when it's done.
    @ViewBuilder private func control(_ t: Turn) -> some View {
        let busy = brain.busy || [.thinking, .working, .asking].contains(brain.phase) || desk.making
        // Its voice, whenever it's the bird's turn. The picture shows how it is now.
        if (desk.sounding || busy), !desk.live { corner(desk.sounding && !busy ? "Mute" : nil, desk.talksBack ? "speaker.wave.2.fill" : "speaker.slash.fill", t) { desk.muteVoice() }.help(desk.talksBack ? "Mute my voice" : "Turn my voice back on").accessibilityLabel(desk.talksBack ? "Mute my voice" : "Turn my voice back on") }
        // While they talk, the only things here are about their microphone. A Stop button there reads as "stop listening", and it stopped the whole job.
        if busy, !desk.live { corner("Stop", "stop.fill", t) { desk.stop() } }
        else if desk.live { micMute(t, words: true); corner(nil, "xmark", t) { desk.micOff() }.help("Never mind").accessibilityLabel("Never mind, stop listening") }
        else if !desk.sounding, !desk.gotIt { corner(nil, "xmark", t, close).help("Close").accessibilityLabel("Close") }
    }
    /// Mutes them in the middle of their turn, for a phone call or someone at the door. Not while they hold the keys, since letting go already does it.
    @ViewBuilder private func micMute(_ t: Turn, words: Bool) -> some View {
        if desk.hearing, !desk.holdingKey, !desk.askingMac { corner(words || desk.muted ? (desk.muted ? "Unmute" : "Mute") : nil, desk.muted ? "mic.fill" : "mic.slash.fill", t) { desk.muteMic() }.help(desk.muted ? "Go on talking" : "Stop hearing me for a moment").accessibilityLabel(desk.muted ? "Unmute" : "Mute the microphone") }
    }
    private func corner(_ word: String?, _ icon: String, _ t: Turn, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack(spacing: 7) { Image(systemName: icon).font(.system(size: 13, weight: .bold)); if let word { Text(word).font(.round(16)).fixedSize() } }
                .foregroundStyle(t.side == .nobody ? Look.soft : Look.ink).padding(.horizontal, word == nil ? 0 : 15).frame(minWidth: 38, minHeight: 38)
                .background(t.side == .nobody ? Look.line.opacity(0.5) : Look.paper.opacity(0.92), in: Capsule()).contentShape(Capsule())
        }.buttonStyle(.plain)
    }

    // MARK: What it says

    /// What it said last, kept in view while they answer.
    private var lastSaid: String? { brain.question?.text ?? ([.done, .trouble].contains(brain.phase) && !brain.saying.isEmpty ? brain.saying : nil) }

    private func inside(_ t: Turn) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            if desk.live { listening }
            else if desk.gotIt { youSaid(desk.words) }
            else {
                content
                if let n = desk.note, !desk.missed, !desk.lapsed { if brain.phase == .resting, !desk.making { say(n) } else { aside(n) } }
                if desk.needsSetup, let go = desk.openSetup { Big("Show me where", .filled(Look.yours, Look.night)) { go() } }
                studio
                if desk.showPlan || desk.allUsedUp { plan }
                asked
            }
        }
    }
    @ViewBuilder private var content: some View {
        if let a = desk.arrived, brain.question == nil {
            ArrivalView(a: a, desk: desk)
        } else if let q = brain.question {
            say(q.text)
            if !q.detail.isEmpty { Page(text: q.detail) }       // exactly what would go out
            answers(q)
        } else if let p = desk.pickUp {
            say(p)
            pair("Yes, keep going", "Not now", .filled(Look.calm, Look.onAccent)) { desk.takePickUp($0) }
        } else {
            switch brain.phase {
            case .resting: if let n = desk.news, desk.note == nil { say(n) }
            case .thinking, .working, .asking:
                if brain.saying.isEmpty, brain.steps.isEmpty { if !brain.asked.isEmpty { youSaid(brain.asked) } }
                else if !brain.saying.isEmpty { if brain.steps.isEmpty { say(brain.saying) } else { Text(Speaker.spoken(brain.saying)).font(.system(size: 17)).lineSpacing(3).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true) } }
                if !brain.steps.isEmpty { trail }
                progress
            case .done, .trouble:
                say(brain.saying)
                if !brain.choices.isEmpty, brain.phase == .done { VStack(spacing: 9) { ForEach(brain.choices, id: \.self) { c in Big(c, .outline) { desk.reply(c) } } } }
                else if desk.wantsYesOrNo { pair("Yes", "No", .filled(Look.yours, Look.night)) { desk.reply($0 ? "Yes, please." : "No, thank you.") } }
                if brain.phase == .trouble, !desk.allUsedUp, !desk.needsSetup, !brain.asked.isEmpty { Big("Try that again") { desk.reply(brain.asked) } }
                let filed = brain.studio.ready == nil && brain.studio.job == nil && brain.filing.latest != nil
                if brain.putBackable > 0, filed { pair("Show me where", "Put it all back", .outline) { $0 ? desk.showWhere() : brain.putBack() } }
                else if brain.putBackable > 0 { Big("Put it all back", .outline) { brain.putBack() } }
                else if filed { Big("Show me where", .outline) { desk.showWhere() } }
                if let s = brain.stoppedJob, brain.phase == .done { pair("Keep going", "That's all", .filled(Look.calm, Look.onAccent)) { if $0 { desk.reply("Keep going. I didn't mean to stop you. Carry on with what I asked: " + s) } else { brain.letItStop() } } }
                if let k = desk.suggested, brain.phase == .done {
                    aside("I can do this much faster if you connect \(k.name).")
                    pair("Connect \(k.name)", "Not now", .filled(Look.calm, Look.onAccent)) { if $0 { desk.connect(k) } else { desk.suggested = nil } }
                }
            }
        }
    }
    /// The buttons say what will happen. Yes still covers only the one button named in it.
    @ViewBuilder private func answers(_ q: Brain.Question) -> some View {
        let gold = Big.Kind.filled(Look.yours, Look.night), named = !q.press.isEmpty && q.press != "quit"
        if q.theirPart { pair("I did it", "I need help", gold) { desk.press($0 ? "done" : "I need help with this") } }
        else if !q.detail.isEmpty { pair(q.press == "Yes" ? "Yes, go ahead" : "Yes, \(q.press.lowercased()) it", "No, don't", gold) { desk.press($0 ? "yes" : "no") } }
        else if named, q.press.count <= 14 { pair("Yes, press “\(q.press)”", "No, don't", gold) { desk.press($0 ? "yes" : "no") } }
        else {
            if named { aside("If you say yes, I'll press “\(q.press)”.") }
            pair(q.isAppAccess ? "Yes, that's okay" : "Yes, go ahead", "No, don't", gold) { desk.press($0 ? "yes" : "no") }
        }
        if q.offersAll { Big("Yes, to all my apps", .outline) { desk.press("yes to all") } }
    }
    private func pair(_ yes: String, _ no: String, _ kind: Big.Kind, _ go: @escaping (Bool) -> Void) -> some View {
        HStack(spacing: 12) { Big(yes, kind) { go(true) }; Big(no, .outline) { go(false) } }
    }
    @ViewBuilder private var listening: some View {
        // What they are answering stays right above their words.
        if let s = lastSaid {
            HStack(spacing: 12) { RoundedRectangle(cornerRadius: 1.5).fill(Look.edge).frame(width: 3); Text(Speaker.spoken(s)).font(.system(size: 17)).lineSpacing(3).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true) }.fixedSize(horizontal: false, vertical: true)
        } else if [.thinking, .working].contains(brain.phase) { aside("I'm still working while you talk.") }
        if !desk.askingMac { Waveform(levels: desk.wave, color: Look.listen).frame(height: 40) }
        if desk.words.isEmpty { if desk.idea != nil { suggestion } } else { heard }
    }
    /// Their words as they say them. The newest few are still being worked out, so they are lighter.
    private var heard: some View {
        let w = desk.words.split(separator: " "), sure = w.dropLast(2).joined(separator: " "), fresh = w.suffix(2).joined(separator: " ")
        return Text("\(Text(sure).foregroundStyle(Look.ink)) \(Text(fresh).foregroundStyle(Look.soft))")
            .font(.system(size: 21, weight: .medium)).lineSpacing(4).frame(maxWidth: .infinity, minHeight: 28, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            .animation(still ? nil : .easeOut(duration: 0.18), value: desk.words)
    }
    private func say(_ s: String) -> some View {
        Text(Speaker.spoken(Desk.plainer[s] ?? s)).font(.system(size: 20)).lineSpacing(4).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
    /// Proof that it heard them right, big enough to check at a glance.
    private func youSaid(_ s: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("You said").font(.round(15)).foregroundStyle(Look.soft)
            if s.count > 420 { Page(text: s, size: 16, most: 190) } else { Text("“\(s)”").font(.system(size: s.count > 200 ? 16 : 19)).lineSpacing(3).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    /// A small message from the app. It never takes the place of an answer or a question.
    private func aside(_ s: String) -> some View { Text(s).font(.system(size: 15)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true) }
    /// What this is about, and the way back to everything before it. Always last, always quiet.
    @ViewBuilder private var asked: some View {
        let over = [.done, .trouble].contains(brain.phase), started = !brain.steps.isEmpty || !brain.saying.isEmpty
        if !brain.asked.isEmpty, over || brain.question != nil || [.thinking, .working].contains(brain.phase) && started {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                if !brain.given.isEmpty { HStack(spacing: 6) { ForEach(brain.given) { Thumb(h: $0, side: 40) } }.accessibilityElement(children: .combine).accessibilityLabel("With what you gave me") }
                VStack(alignment: .leading, spacing: 4) {
                    Text("You asked: “\(brain.asked)”").font(.system(size: 14)).lineSpacing(2).foregroundStyle(Look.soft).lineLimit(wholeAsk == brain.asked ? 12 : 2).truncationMode(.tail).fixedSize(horizontal: false, vertical: true)
                    if brain.asked.count > 130 { Button(wholeAsk == brain.asked ? "Less" : "All of it") { wholeAsk = wholeAsk == brain.asked ? "" : brain.asked }.buttonStyle(.plain).font(.system(size: 14, weight: .medium)).foregroundStyle(Look.calm) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                if over { Button { desk.openTalk?() } label: { Text("Earlier").font(.round(15)).foregroundStyle(Look.calm).contentShape(Rectangle()) }.buttonStyle(.plain).help("Read back what we said").accessibilityLabel("Read back what we said") }
            }
        }
    }
    /// The last few things it did, newest at the bottom. The one it is on now has the moving wheel.
    private var trail: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(brain.steps.suffix(4)) { s in
                HStack(alignment: .firstTextBaseline, spacing: 11) {
                    if s.finished { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Look.calm).frame(width: 16).accessibilityLabel("Done") }
                    else { ProgressView().controlSize(.small).frame(width: 16, height: 12).accessibilityLabel("Doing now") }
                    Text(s.text).font(.system(size: 17, weight: s.finished ? .regular : .semibold)).foregroundStyle(s.finished ? Look.soft : Look.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
    /// Something always moves while it works, so nobody has to wonder whether it stopped.
    private var progress: some View {
        TimelineView(.periodic(from: .now, by: 1)) { c in
            let s = brain.startedAt.map { Int(c.date.timeIntervalSince($0)) } ?? 0, n = brain.steps.count, now = brain.steps.last.map { !$0.finished } ?? false
            HStack(alignment: .firstTextBaseline, spacing: 11) {
                if !now { ProgressView().controlSize(.small).frame(width: 16, height: 12) }
                Text(brain.note ?? (n == 0 ? "This takes a few seconds." : (s >= 60 ? "\(s / 60) min so far, " : "") + (n == 1 ? "1 step" : "\(n) steps") + (s >= 60 ? "" : " so far")))
                    .font(.system(size: 15)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: One small extra, never two

    /// A line above the row to talk in: a new version, an idea, or the plan running low. Only when nothing else is going on.
    @ViewBuilder private var strip: some View {
        if desk.update != nil {
            line { Text("A new version of me is ready.").font(.system(size: 15)).foregroundStyle(Look.ink); Spacer(minLength: 0); chip("Update") { desk.updateNow() }.help("Takes about ten seconds").accessibilityLabel("Update Freebird") }
        } else if desk.idea != nil { line { suggestion } }
        else if let e = brain.energy, e.least <= 20, !desk.showPlan, !desk.allUsedUp {
            line { Text("Your ChatGPT plan is running low." + (e.leastRefills.map { " It fills up again \(Self.when($0))." } ?? "")).font(.system(size: 15)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true) }
        }
    }
    private func line<V: View>(@ViewBuilder _ v: () -> V) -> some View {
        HStack(spacing: 10) { v() }.padding(.horizontal, 22).padding(.top, 14).padding(.bottom, 3).frame(maxWidth: .infinity, alignment: .leading)
    }
    private var suggestion: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("You could ask me").font(.round(14)).foregroundStyle(Look.soft)
                Text("“\(desk.idea ?? "")”").font(.system(size: 17)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            chip("Try it") { desk.tryIdea() }
            Button { desk.dropIdea() } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Look.soft).frame(width: 28, height: 32).contentShape(Rectangle()) }.buttonStyle(.plain).help("Not now").accessibilityLabel("Not now")
        }
    }
    private func chip(_ t: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Text(t).font(.round(16)).fixedSize().foregroundStyle(Look.onAccent).padding(.horizontal, 15).frame(height: 34).background(Look.calm, in: Capsule()).contentShape(Capsule()) }.buttonStyle(.plain)
    }

    // MARK: What it is making

    /// The page itself, appearing and getting better while they watch.
    @ViewBuilder private var studio: some View {
        let j = brain.studio.job, r = brain.studio.ready
        if let j {
            VStack(alignment: .leading, spacing: 3) {
                Text(j.title).font(.round(18)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline, spacing: 11) {
                    ProgressView().controlSize(.small).frame(width: 16, height: 12)
                    Text("\(j.stage). It takes a minute or two. " + (brain.busy ? "I'm doing both at once." : "Ask me for anything else. It won't stop this.")).font(.system(size: 15)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        if let i = j?.preview ?? r?.preview {
            let k = min(440 / max(1, i.size.width), 270 / max(1, i.size.height))        // the frame hugs the page
            Button { if let f = r?.made.file { desk.openFile(f) } } label: {
                Image(nsImage: i).resizable().interpolation(.high).frame(width: i.size.width * k, height: i.size.height * k)
                    .clipShape(RoundedRectangle(cornerRadius: 5)).overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Look.line)).shadow(color: .black.opacity(0.18), radius: 9, y: 4)
                    .id(j?.draft ?? 0).transition(.opacity)
            }.buttonStyle(.plain).allowsHitTesting(r != nil).frame(maxWidth: .infinity).animation(still ? nil : .easeInOut(duration: 0.45), value: j?.draft)
                .accessibilityLabel(r == nil ? "The page so far" : "Open it")
        }
        if j == nil, let r, brain.phase == .done {
            pair("Open it", "Change something", .filled(Look.calm, Look.onAccent)) { if $0 { desk.openFile(r.made.file) } else if desk.mostlyTypes { desk.startTyping() } else { desk.tapOrb() } }
            if let u = brain.filing.latest.flatMap(brain.filing.place) { Label("In \(Filing.trail(u))", systemImage: "folder.fill").font(.system(size: 15)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true) }
            if desk.toCanva { HStack(spacing: 11) { ProgressView().controlSize(.small); Text("Putting it in your Canva. About 20 seconds.").font(.system(size: 15)).foregroundStyle(Look.soft) } }
            else if brain.connections.names.contains("Canva") { pair("Show me where it is", "Edit it in Canva", .outline) { $0 ? desk.showWhere() : desk.editInCanva(r.made) } }
            else { Big("Show me where it is", .outline) { desk.showWhere() } }
        }
    }

    // MARK: The plan

    /// Everyone knows how to read a battery.
    @ViewBuilder private var battery: some View {
        if let e = brain.energy {
            Button { desk.showPlan.toggle() } label: {
                HStack(spacing: 4) {
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3.5).strokeBorder(Look.soft, lineWidth: 1.3).frame(width: 23, height: 12)
                        RoundedRectangle(cornerRadius: 1.8).fill(tone(e.least)).frame(width: max(2, 18.4 * CGFloat(e.least) / 100), height: 7.4).padding(.leading, 2.3)
                    }
                    Text("\(e.least)%").font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(e.least <= 20 ? Look.listen : Look.soft)
                }.frame(height: 44).padding(.horizontal, 2).contentShape(Rectangle())
            }.buttonStyle(.plain).help("What's left of your ChatGPT plan").accessibilityLabel("ChatGPT plan, \(e.least) percent left")
        }
    }
    private func tone(_ left: Int) -> Color { left <= 20 ? Look.listen : left <= 45 ? Look.ask : Look.calm }
    @ViewBuilder private var plan: some View {
        if let e = brain.energy {
            VStack(alignment: .leading, spacing: 13) {
                if brain.phase != .resting { Text("Your ChatGPT plan").font(.round(17)).foregroundStyle(Look.ink) }
                bar("Right now", e.left, e.refills)
                bar("This week", e.weekLeft, e.weekRefills)
                Text((brain.lastJob.map { $0 == 0 ? "The last thing you asked used less than 1%. " : "The last thing you asked used about \($0)%. " } ?? "") + "Using ChatGPT or Codex yourself counts too. If you run out a lot, you can add more in ChatGPT, under Settings, then Usage.")
                    .font(.system(size: 14)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16).background(Look.line.opacity(0.35), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
    private func bar(_ t: String, _ left: Int, _ refills: Date?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(t).font(.system(size: 16, weight: .medium)).foregroundStyle(Look.ink)
                Text("\(left)% left").font(.system(size: 16, weight: .semibold)).monospacedDigit().foregroundStyle(left <= 20 ? Look.listen : Look.ink)
                Spacer()
                if let d = refills { Text("Full again \(Self.when(d))").font(.system(size: 14)).foregroundStyle(Look.soft) }
            }
            GeometryReader { g in
                Capsule().fill(Look.line)
                Capsule().fill(tone(left)).frame(width: max(8, g.size.width * CGFloat(left) / 100))
            }.frame(height: 9)
        }.accessibilityElement(children: .combine)
    }
    private static func when(_ d: Date) -> String {
        let c = Calendar.current, t = d.formatted(date: .omitted, time: .shortened)
        if c.isDateInToday(d) { return "at \(t)" }
        if c.isDateInTomorrow(d) { return "tomorrow at \(t)" }
        return d.formatted(.dateTime.weekday(.wide)) + " at \(t)"
    }

    // MARK: The row to talk or type in

    /// Always in the same place, in every state. This is their part of the card.
    private func reply(_ t: Turn) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            talk(t)
            typeBox
            if !writing, idle || t.side == .nobody && !desk.live {
                HStack(spacing: 2) {
                    battery
                    Button { desk.muteVoice() } label: {
                        Image(systemName: desk.talksBack ? "speaker.wave.2.fill" : "speaker.slash.fill").font(.system(size: 15)).foregroundStyle(desk.talksBack ? Look.calm : Look.soft).frame(width: 32, height: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(desk.talksBack ? "Mute my voice" : "Turn my voice back on").accessibilityLabel(desk.talksBack ? "Mute my voice" : "Turn my voice back on")
                    Button { desk.openMenu?() } label: { Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold)).foregroundStyle(Look.soft).frame(width: 30, height: 44).contentShape(Rectangle()) }
                        .buttonStyle(.plain).help("Settings and more").accessibilityLabel("Settings and more")
                }
            }
        }.padding(.horizontal, 10).padding(.vertical, 10)
    }
    /// The same button starts and ends their turn. It is always there, and quieter when something else is the main thing to do.
    private func talk(_ t: Turn) -> some View {
        let on = desk.live && !desk.askingMac, quiet = on ? !desk.hearing : t.side == .bird || desk.reading || desk.wantsYesOrNo || brain.question != nil && !desk.missed
        return Button { if on { desk.imDone() } else { desk.tapOrb() } } label: {
            HStack(spacing: 7) { Image(systemName: on ? "checkmark" : "mic.fill").font(.system(size: 16, weight: .bold)); Text(on ? "I'm done" : "Talk").font(.round(18)).fixedSize() }
                .foregroundStyle(quiet ? Look.ink : Look.night).padding(.horizontal, 17).frame(minWidth: on ? 168 : 0).frame(height: 46)
                .background(quiet ? Look.mic.opacity(0.22) : Look.mic, in: Capsule()).contentShape(Capsule())
        }.buttonStyle(.plain).accessibilityLabel(on ? "I'm done talking" : "Talk")
    }
    private func close() { desk.hand.clear(); if desk.arrived != nil { desk.gotArrival(); return }; desk.micOff(); desk.news = nil; desk.showPlan = false; desk.note = nil; desk.typing = false; desk.pickUp = nil; desk.speaker.stop(); brain.rest() }
    /// At rest and untouched, the box also says how to talk without clicking anything.
    private var invites: Bool { idle && draft.isEmpty && !desk.wantsKeyboard }
    private var typeBox: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Button { desk.chooseFiles() } label: { Image(systemName: "paperclip").font(.system(size: 19, weight: .medium)).foregroundStyle(Look.calm).frame(width: 34, height: 46).contentShape(Rectangle()) }
                .buttonStyle(.plain).help("Attach a picture or file").accessibilityLabel("Attach a picture or file")
            TypeBox(text: $desk.draft, wants: desk.wantsKeyboard, ask: desk.focusAsk, hint: hint, onClick: desk.startTyping, onSend: send,
                    onEscape: { desk.typing = false; if !brain.busy, draft.isEmpty { close() } }, hasPicture: { Handed.waiting(desk.hand.board) != nil }, addPicture: desk.hand.add, pasteWords: { guard desk.listening, !desk.muted else { return false }; desk.hand.addWords(); return true })
                .overlay(alignment: .topLeading) { if draft.isEmpty, !invites { Text(hint).font(.system(size: 17)).foregroundStyle(Look.soft).lineLimit(1).minimumScaleFactor(0.8).padding(.top, 12.5).allowsHitTesting(false).accessibilityHidden(true) } }
            if writing || !idle {
                Button(action: send) { Image(systemName: "arrow.up.circle.fill").font(.system(size: 28)).foregroundStyle(empty ? Look.soft.opacity(0.4) : Look.calm) }
                    .buttonStyle(.plain).disabled(empty).padding(.bottom, 8).accessibilityLabel("Send to Freebird")
            }
        }
        .padding(.leading, 7).padding(.trailing, 9).frame(minHeight: 46)
        .overlay(alignment: .leading) {
            if invites {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Type to me here").font(.system(size: 16, weight: .medium)).foregroundStyle(Look.ink)
                    Text(desk.mostlyTypes ? "or tap \(desk.keyChoice.label)" : "or hold \(desk.keyChoice.label) and talk").font(.system(size: 13)).foregroundStyle(Look.soft).lineLimit(1).minimumScaleFactor(0.7)
                }.padding(.leading, 49).padding(.trailing, 6).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .background(Look.line.opacity(0.5), in: RoundedRectangle(cornerRadius: 23, style: .circular))
        .overlay(RoundedRectangle(cornerRadius: 23, style: .circular).strokeBorder(desk.wantsKeyboard ? Look.calm : .clear, lineWidth: 2))
        .contentShape(Rectangle()).onTapGesture { desk.startTyping() }
        .onChange(of: desk.hand.items) { desk.draftWaiting = !empty }
        .onChange(of: desk.draft) { was, d in if desk.listening, d.count > was.count { desk.typeInstead() }; desk.draftWaiting = !empty; desk.hand.heard(d) }      // started typing instead of talking
    }
    /// From the first moment they are typing the box is as wide as it gets, so it never changes under their words.
    private var writing: Bool { desk.wantsKeyboard || !empty }
    private var empty: Bool { draft.isEmpty && desk.hand.items.isEmpty }
    private func send() { let t = draft; guard !empty else { return }; draft = ""; desk.type(t) }
    private var hint: String {
        if desk.live { return "or start typing" }
        if desk.gotIt { return "Add or ask. I'll keep going." }
        switch brain.phase {
        case .asking: return "or type your answer"
        case .working, .thinking: return "Add or ask. I'll keep going."
        case .done, .trouble: return brain.studio.ready != nil ? "Tell me what to change" : desk.asksBack ? "or type your answer" : "What's next?"
        case .resting: return "What can I do for you?"
        }
    }
}
