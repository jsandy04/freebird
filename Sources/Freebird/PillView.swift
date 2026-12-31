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
    static let calm = c(0x1F7A72, 0x4FB8AC), listen = c(0xC2573A, 0xEE8460), ask = c(0xB27A12, 0xE9B44C)
    static let onAccent = c(0xFFFFFF, 0x14191A)
}

/// Apple's glass, with enough of our own paper behind the words that they stay easy to read over anything.
struct GlassBack: View {
    let radius: CGFloat, solid: Bool
    @Environment(\.accessibilityReduceTransparency) private var plain
    var body: some View {
        if solid || plain {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Look.paper).overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Look.line)).shadow(color: .black.opacity(0.18), radius: 18, y: 8)
        } else {
            // Glass takes on whatever is behind it, so the paper on top keeps the words readable over any page.
            ZStack { Glass26(radius: radius); RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Look.paper.opacity(0.84)); RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.22)) }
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

/// The bird bobs and chirps along while it is talking, and sits still when it isn't.
struct TalkingBird: View {
    let on: Bool
    var body: some View {
        if on {
            TimelineView(.animation(minimumInterval: 1 / 15)) { c in
                let t = c.date.timeIntervalSinceReferenceDate
                BirdView().rotationEffect(.degrees(sin(t * 9) * 7), anchor: .bottom).offset(y: -abs(sin(t * 7)) * 5)
            }
        } else { BirdView() }
    }
}

struct PillView: View {
    @ObservedObject var desk: Desk
    @State private var draft = ""
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    private var brain: Brain { desk.brain }

    private var small: Bool { brain.phase == .resting && !desk.listening && !desk.typing && desk.note == nil && desk.pickUp == nil && !desk.showPlan && desk.news == nil && brain.studio.job == nil && brain.studio.ready == nil }

    var body: some View {
        Group { if small { resting } else { card } }
            .overlay(alignment: .topTrailing) {
                if desk.birdHome {
                    Button { desk.toggle() } label: { TalkingBird(on: desk.sounding && !still).frame(width: small ? 34 : 46, height: small ? 27 : 36).contentShape(Rectangle()) }
                        .buttonStyle(.plain).help("Put me away").accessibilityLabel("Put away").offset(x: small ? -52 : -34, y: small ? -23 : -31).transition(.opacity)
                }
            }
            .background { GlassBack(radius: small ? 27 : 28, solid: desk.solid) }
            .animation(still ? nil : .smooth(duration: 0.28), value: small)
            .padding(.top, 38).padding([.horizontal, .bottom], 28)
            .fixedSize()
    }

    private var resting: some View {
        HStack(spacing: 12) {
            orb(34)
            Button { desk.startTyping() } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Type to me here").font(.system(size: 15, weight: .medium)).foregroundStyle(Look.ink)
                    Text(desk.mostlyTypes ? "or tap \(desk.keyChoice.label)" : "or hold \(desk.keyChoice.label) and talk").font(.system(size: 12)).foregroundStyle(Look.soft)
                }
                .frame(width: 226, alignment: .leading).padding(.horizontal, 14).frame(height: 42)
                .background(Look.line.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous)).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Type to Freebird")
            battery
            if desk.update != nil { updateChip }
            speakerButton
            Button { desk.openMenu?() } label: { Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold)).foregroundStyle(Look.soft).frame(width: 30, height: 34).contentShape(Rectangle()) }
                .buttonStyle(.plain).help("More").accessibilityLabel("More")
        }.padding(.leading, 9).padding(.trailing, 8).padding(.vertical, 8)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                orb(48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline).font(.system(size: 19, weight: .semibold)).foregroundStyle(Look.ink)
                    if let s = under, s.count <= 60 { Text(s).font(.system(size: 14)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
                battery
                speakerButton
                if brain.busy || [.thinking, .working, .asking].contains(brain.phase) || making { stopButton } else if !live { closeButton }
            }
            // A long request gets the whole width, written out in full.
            if let s = under, s.count > 60 { Text(s).font(.system(size: 14)).lineSpacing(2).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
            if !making { content }
            studio
            if desk.showPlan { plan }
            typeBox
            if let e = brain.energy, e.least <= 20, brain.phase != .trouble, !desk.showPlan { low(e) }
            if desk.update != nil, !brain.busy, !desk.listening, !making, brain.question == nil {
                HStack(spacing: 10) { Text("A new version of me is ready.").font(.system(size: 14)).foregroundStyle(Look.soft); Spacer(minLength: 0); updateChip }
            }
        }
        .padding(20).frame(width: 460, alignment: .leading)
    }

    private var updateChip: some View {
        Button { desk.updateNow() } label: {
            Text("Update").font(.system(size: 14, weight: .semibold)).foregroundStyle(Look.onAccent).padding(.horizontal, 13).frame(height: 30).background(Look.calm, in: Capsule()).contentShape(Capsule())
        }.buttonStyle(.plain).help("Takes about ten seconds").accessibilityLabel("Update Freebird")
    }

    // MARK: What it says

    private var headline: String {
        if making, !live { return "Making \(brain.studio.job?.title ?? "it")" }
        if live { return desk.hearing ? "I'm listening" : "One second…" }
        switch brain.phase {
        case .thinking: return "One moment"
        case .working: return brain.inBackground ? "Working in the background" : appName.map { "Working in \($0)" } ?? "Working on it"
        case .asking: return brain.question?.theirPart == true ? "Your turn" : "Your turn: yes or no?"
        case .done: return brain.studio.ready != nil ? "It's ready" : asksBack ? "Your turn" : "Done"
        case .trouble: return "Hang on"
        case .resting: return desk.news != nil && desk.note == nil ? "I just got better!" : desk.pickUp != nil ? "Welcome back" : desk.showPlan ? "Here's what's left" : desk.typing ? "Type to me" : "Hi there"
        }
    }
    /// They are talking, or about to. Not when it only listens quietly while they read its question.
    private var live: Bool { desk.listening && !desk.reading }
    /// What it said last, kept in view while they answer.
    private var lastSaid: String? { brain.question?.text ?? ([.done, .trouble].contains(brain.phase) && !brain.saying.isEmpty ? brain.saying : nil) }
    /// The designer is at work and nothing else is going on.
    private var making: Bool { brain.studio.job != nil && [.done, .resting].contains(brain.phase) && desk.note == nil }
    /// It finished by asking something, so it is waiting on them.
    private var asksBack: Bool { brain.phase == .done && brain.studio.ready == nil && brain.saying.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("?") }
    private var under: String? {
        if live { return !desk.hearing ? "Getting my ears ready." : desk.waitForDone ? "I'll wait until you say “I'm done.”" : "Take your time. Pausing is fine." }
        return brain.asked.isEmpty || brain.phase == .resting ? nil : "“\(brain.asked)”"
    }
    @ViewBuilder private var content: some View {
        if live {
            // What they are answering stays right above their words.
            if let s = lastSaid {
                HStack(spacing: 11) { RoundedRectangle(cornerRadius: 1.5).fill(Look.line).frame(width: 3); Text(Speaker.spoken(s)).font(.system(size: 16)).lineSpacing(3).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true) }.fixedSize(horizontal: false, vertical: true)
            }
            Waveform(levels: desk.wave, color: Look.listen).frame(height: 44)
            heard
            if desk.holdingKey {
                Text("Keep holding. Let go when you're done.").font(.system(size: 15, weight: .medium)).foregroundStyle(Look.soft)
            } else { doneButton }
        } else if let n = desk.note, brain.question == nil, !asksBack { say(n) } else if brain.phase == .resting, let n = desk.news { say(n) } else if let q = brain.question {
            say(q.text)
            if let n = desk.note { aside(n) }
            if !q.press.isEmpty, q.press != "quit" { Text("If you say yes, I'll press “\(q.press)”.").font(.system(size: 14)).foregroundStyle(Look.soft) }
            HStack(spacing: 12) {
                if q.theirPart {
                    big("I did it", Look.ask, filled: true) { desk.press("done") }
                    big("I need help", Look.ask, filled: false) { desk.press("I need help with this") }
                } else {
                    big("Yes, go ahead", Look.ask, filled: true) { desk.press("yes") }
                    big("No", Look.ask, filled: false) { desk.press("no") }
                }
            }
            if q.offersAll { big("Yes, to all my apps", Look.ask, filled: false) { desk.press("yes to all") } }
            if desk.reading { noHurry }
        } else if let p = desk.pickUp {
            say(p)
            HStack(spacing: 12) {
                big("Pick it up", Look.calm, filled: true) { desk.takePickUp(true) }
                big("Not now", Look.calm, filled: false) { desk.takePickUp(false) }
            }
        } else if brain.phase == .working || brain.phase == .thinking {
            if brain.inBackground, !brain.saying.isEmpty { say(brain.saying) }
            if brain.steps.isEmpty, !brain.saying.isEmpty, !brain.inBackground { say(brain.saying) }
            if !brain.steps.isEmpty { trail }
            progress
        } else if brain.phase == .done || brain.phase == .trouble {
            say(brain.saying)
            if let n = desk.note { aside(n) }
            if desk.reading { noHurry } else { HStack(alignment: .firstTextBaseline) { turn; Spacer(minLength: 8); earlier } }
            if brain.putBackable > 0 { big("Put it all back", Look.calm, filled: false) { brain.putBack() } }
        }
    }
    /// A small message from the app that never takes the place of a question.
    private func aside(_ s: String) -> some View { Text(s).font(.system(size: 14)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true) }
    private var noHurry: some View {
        HStack(spacing: 8) {
            Image(systemName: "mic.fill").font(.system(size: 14)).foregroundStyle(Look.listen).symbolEffect(.pulse, isActive: !still)
            Text("Take your time reading. I'm listening whenever you're ready.").font(.system(size: 14, weight: .medium)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
    private var earlier: some View {
        Button { desk.openTalk?() } label: { Text("Earlier").font(.system(size: 14, weight: .medium)).foregroundStyle(Look.calm).contentShape(Rectangle()) }.buttonStyle(.plain).help("Read back what we said").accessibilityLabel("Read back what we said")
    }
    /// Her words as she says them. The newest few are still being worked out, so they are lighter.
    private var heard: some View {
        let w = desk.words.split(separator: " "), sure = w.dropLast(2).joined(separator: " "), fresh = w.suffix(2).joined(separator: " ")
        return Text("\(Text(sure).foregroundStyle(Look.ink)) \(Text(fresh).foregroundStyle(Look.soft))")
            .font(.system(size: 21, weight: .medium)).lineSpacing(4).frame(maxWidth: .infinity, minHeight: 28, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            .animation(still ? nil : .easeOut(duration: 0.18), value: desk.words)
    }
    /// Fills up slowly in a long silence, so it is never a surprise when it answers. Talking empties it again.
    private var doneButton: some View {
        Button { desk.imDone() } label: {
            Text("I'm done").font(.system(size: 17, weight: .semibold)).foregroundStyle(desk.fuse > 0.55 ? Look.onAccent : Look.ink)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(alignment: .leading) { GeometryReader { g in Look.listen.frame(width: g.size.width * desk.fuse) } }
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Look.listen, lineWidth: 1.5)).contentShape(Rectangle())
        }.buttonStyle(.plain).animation(still ? nil : .linear(duration: 0.15), value: desk.fuse)
    }
    private func say(_ s: String) -> some View {
        Text(Speaker.spoken(s)).font(.system(size: 18)).lineSpacing(3).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
    /// Whose turn it is now that it has answered, in one line.
    private var turn: some View {
        let asks = asksBack
        return HStack(spacing: 7) {
            Image(systemName: asks ? "hand.point.right.fill" : "checkmark.circle.fill").font(.system(size: 14)).foregroundStyle(asks ? Look.ask : Look.calm)
            Text(brain.studio.ready != nil ? "It's saved in Documents, in Made by Freebird." : asks ? (desk.mostlyTypes ? "Type your answer below." : "Hold \(desk.keyChoice.label) and tell me, or type it below.") : brain.phase == .trouble ? "Try again whenever you like." : "Nothing you need to do.")
                .font(.system(size: 14, weight: .medium)).foregroundStyle(asks ? Look.ink : Look.soft).fixedSize(horizontal: false, vertical: true)
        }
    }
    /// Always moving while it works, so nobody has to wonder whether it stopped.
    private var progress: some View {
        TimelineView(.periodic(from: .now, by: 1)) { c in
            HStack(spacing: 9) {
                ProgressView().controlSize(.small)
                let s = brain.startedAt.map { Int(c.date.timeIntervalSince($0)) } ?? 0, n = brain.steps.count
                VStack(alignment: .leading, spacing: 1) {
                    Text("You don't need to do anything.").font(.system(size: 15, weight: .semibold)).foregroundStyle(Look.ink)
                    Text(brain.note ?? ("Working" + (s >= 60 ? " for \(s / 60) min" : "") + (n > 1 ? ", \(n) steps so far" : "")))
                        .font(.system(size: 13)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
    /// The last few things it did, newest at the bottom, so she can follow along.
    private var trail: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(brain.steps.suffix(4)) { s in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: s.finished ? "checkmark" : "arrow.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Look.calm).frame(width: 14)
                    Text(s.text).font(.system(size: 16, weight: s.finished ? .regular : .semibold)).foregroundStyle(s.finished ? Look.soft : Look.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
    private func low(_ e: Brain.Energy) -> some View {
        let when = e.leastRefills.map { " More at \($0.formatted(date: Calendar.current.isDateInToday($0) ? .omitted : .abbreviated, time: .shortened))." } ?? ""
        return Text("Your ChatGPT plan is running low.\(when)").font(.system(size: 13)).foregroundStyle(Look.soft)
    }

    // MARK: What it is making

    /// The page itself, appearing and getting better while they watch.
    @ViewBuilder private var studio: some View {
        let j = brain.studio.job, r = brain.studio.ready
        if let i = j?.preview ?? r?.preview, !live {
            let k = min(420 / max(1, i.size.width), 270 / max(1, i.size.height))        // the frame hugs the page
            Button { if let f = r?.made.file { desk.openFile(f) } } label: {
                Image(nsImage: i).resizable().interpolation(.high).frame(width: i.size.width * k, height: i.size.height * k)
                    .clipShape(RoundedRectangle(cornerRadius: 5)).overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Look.line)).shadow(color: .black.opacity(0.18), radius: 9, y: 4)
                    .id(j?.draft ?? 0).transition(.opacity)
            }.buttonStyle(.plain).allowsHitTesting(r != nil).frame(maxWidth: .infinity).animation(still ? nil : .easeInOut(duration: 0.45), value: j?.draft)
                .accessibilityLabel(r == nil ? "The page so far" : "Open it")
        }
        if let j {
            HStack(spacing: 9) {
                ProgressView().controlSize(.small)
                VStack(alignment: .leading, spacing: 1) {
                    Text("You don't need to do anything.").font(.system(size: 15, weight: .semibold)).foregroundStyle(Look.ink)
                    Text("\(j.stage). This takes a minute or two, and you can ask me other things.").font(.system(size: 13)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
        } else if let r, brain.phase == .done, !live {
            HStack(spacing: 12) {
                big("Open it", Look.calm, filled: true) { desk.openFile(r.made.file) }
                big("Change something", Look.calm, filled: false) { if desk.mostlyTypes { desk.startTyping() } else { desk.tapOrb() } }
            }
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
                    Text("\(e.least)%").font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(e.least <= 20 ? Look.listen : Look.soft)
                }.frame(height: 34).padding(.horizontal, 3).contentShape(Rectangle())
            }.buttonStyle(.plain).help("What's left of your ChatGPT plan").accessibilityLabel("ChatGPT plan, \(e.least) percent left")
        }
    }
    private func tone(_ left: Int) -> Color { left <= 20 ? Look.listen : left <= 45 ? Look.ask : Look.calm }
    @ViewBuilder private var plan: some View {
        if let e = brain.energy {
            VStack(alignment: .leading, spacing: 13) {
                Text("Your ChatGPT plan").font(.system(size: 17, weight: .semibold)).foregroundStyle(Look.ink)
                bar("Right now", e.left, e.refills)
                bar("This week", e.weekLeft, e.weekRefills)
                Text((brain.lastJob.map { $0 == 0 ? "The last thing you asked used less than 1%. " : "The last thing you asked used about \($0)%. " } ?? "") + "Using ChatGPT or Codex yourself counts too.")
                    .font(.system(size: 13)).foregroundStyle(Look.soft).fixedSize(horizontal: false, vertical: true)
            }
            .padding(15).background(Look.line.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }
    private func bar(_ t: String, _ left: Int, _ refills: Date?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(t).font(.system(size: 15, weight: .medium)).foregroundStyle(Look.ink)
                Text("\(left)% left").font(.system(size: 15, weight: .semibold)).monospacedDigit().foregroundStyle(left <= 20 ? Look.listen : Look.ink)
                Spacer()
                if let d = refills { Text("Full again \(Self.when(d))").font(.system(size: 13)).foregroundStyle(Look.soft) }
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

    // MARK: Controls

    private var color: Color { live ? Look.listen : brain.phase == .asking || brain.phase == .trouble || asksBack && !making ? Look.ask : Look.calm }
    private func orb(_ d: CGFloat) -> some View {
        Button { desk.tapOrb() } label: {
            ZStack {
                Circle().fill(color)
                if live { bars(d) } else if let i = appIcon, brain.phase == .working { Image(nsImage: i).resizable().frame(width: d * 0.78, height: d * 0.78) }
                else { Image(systemName: symbol).font(.system(size: d * 0.4, weight: .semibold)).foregroundStyle(Look.onAccent) }
            }.frame(width: d, height: d).contentShape(Circle())
        }.buttonStyle(.plain).accessibilityLabel(live ? "Done talking" : "Talk")
    }
    private var symbol: String {
        switch brain.phase {
        case .asking: return "questionmark"
        case .done: return making ? "paintbrush.pointed.fill" : asksBack ? "questionmark" : "checkmark"
        case .trouble: return "exclamationmark"
        case .thinking: return "ellipsis"
        default: return "mic.fill"
        }
    }
    private func bars(_ d: CGFloat) -> some View {
        HStack(spacing: d * 0.07) {
            ForEach(0..<4, id: \.self) { i in
                Capsule().fill(Look.onAccent).frame(width: d * 0.08, height: d * (0.14 + (still ? 0.2 : desk.level) * [0.34, 0.5, 0.42, 0.28][i]))
            }
        }.animation(still ? nil : .easeOut(duration: 0.12), value: desk.level)
    }
    private func big(_ t: String, _ c: Color, filled: Bool, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            Text(t).font(.system(size: 17, weight: .semibold)).foregroundStyle(filled ? Look.onAccent : Look.ink)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(filled ? c : .clear, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(filled ? .clear : Look.line, lineWidth: 1.5))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var stopButton: some View {
        Button { desk.stop() } label: {
            Label("Stop", systemImage: "stop.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(Look.listen)
                .padding(.horizontal, 15).frame(height: 40).overlay(Capsule().strokeBorder(Look.listen, lineWidth: 1.5)).contentShape(Capsule())
        }.buttonStyle(.plain)
    }
    /// Voice on or off, always in reach. The words stay on the screen either way.
    @ViewBuilder private var speakerButton: some View {
        if desk.sounding {
            Button { desk.hush() } label: {
                HStack(spacing: 6) { Image(systemName: "waveform").symbolEffect(.variableColor.iterative, isActive: !still); Text("Talking") }
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(Look.onAccent).padding(.horizontal, 12).frame(height: 34)
                    .background(Look.calm, in: Capsule()).contentShape(Capsule())
            }.buttonStyle(.plain).help("Click to stop reading this out loud").accessibilityLabel("Talking. Click to stop.")
        } else {
        Button { desk.openVoices?() } label: {
            Image(systemName: desk.talksBack ? "speaker.wave.2.fill" : "speaker.slash.fill").font(.system(size: 15)).foregroundStyle(desk.talksBack ? Look.calm : Look.soft).frame(width: 34, height: 34).contentShape(Rectangle())
        }.buttonStyle(.plain).help("My voice").accessibilityLabel(desk.talksBack ? "Voice is on" : "Voice is off")
        }
    }
    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Look.soft).frame(width: 34, height: 34).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Close")
    }
    private func close() { desk.micOff(); desk.news = nil; desk.showPlan = false; desk.note = nil; desk.typing = false; desk.pickUp = nil; desk.speaker.stop(); brain.rest() }
    private var typeBox: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(hint, text: $draft, axis: .vertical)
                .textFieldStyle(.plain).font(.system(size: 17)).foregroundStyle(Look.ink).lineLimit(1...5).focused($focused)
                .padding(.vertical, 12)
                .onSubmit(send)
                .onExitCommand { focused = false; desk.typing = false; if !brain.busy, draft.isEmpty { close() } }
            Button(action: send) { Image(systemName: "arrow.up.circle.fill").font(.system(size: 26)).foregroundStyle(draft.isEmpty ? Look.soft.opacity(0.45) : Look.calm) }
                .buttonStyle(.plain).disabled(draft.isEmpty).padding(.bottom, 8).accessibilityLabel("Send to Freebird")
        }
        .padding(.leading, 14).padding(.trailing, 9)
        .background(Look.line.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(focused ? Look.calm : .clear, lineWidth: 2))
        .contentShape(Rectangle()).onTapGesture { desk.startTyping() }
        .onAppear { if desk.typing { focused = true } }
        .onChange(of: desk.focusAsk) { focused = true }
        .onChange(of: desk.wantsKeyboard) { _, on in focused = on }
        .onChange(of: draft) { _, d in desk.draftWaiting = !d.isEmpty; if desk.listening, !d.isEmpty { desk.startTyping() } }      // started typing instead of talking
    }
    private func send() { let t = draft; draft = ""; focused = false; desk.type(t) }
    private var hint: String {
        if live { return "or start typing" }
        switch brain.phase {
        case .asking: return "or type your answer"
        case .working, .thinking: return "Add something, or type stop"
        case .done, .trouble: return brain.studio.ready != nil ? "Tell me what to change" : asksBack ? "Type your answer" : "What's next?"
        case .resting: return "What can I do for you?"
        }
    }

    private var appURL: URL? { brain.app.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) } }
    private var appName: String? { appURL.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } }
    private var appIcon: NSImage? { appURL.map { NSWorkspace.shared.icon(forFile: $0.path) } }
}
