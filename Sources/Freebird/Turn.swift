import AppKit
import SwiftUI
import FreebirdCore

/// Whose turn it is. Every state says it the same way, at the top of the card: a color, a few words, and the one thing to do now.
///   teal    the bird is busy, so sit back
///   coral   the microphone is on, so talk whenever you like
///   gold    it is waiting for you, and the microphone is off, so click something
///   plain   nothing is going on
/// The words always say it too, so nobody has to tell the colors apart.
struct Turn: Equatable {
    enum Side { case bird, hearing, you, nobody }
    enum Sign: Equatable { case symbol(String), app(String) }
    let side: Side, title: String, line: String, sign: Sign
    init(_ side: Side, _ title: String, _ line: String, _ sign: Sign) { self.side = side; self.title = title; self.line = line; self.sign = sign }

    var fill: Color { switch side { case .bird: return Look.calm; case .hearing: return Look.mic; case .you: return Look.yours; case .nobody: return .clear } }
    var ink: Color { switch side { case .bird: return Look.onAccent; case .hearing, .you: return Look.night; case .nobody: return Look.ink } }
}

extension Desk {
    /// They are talking, or about to. Not when it only listens quietly while they read its question.
    var live: Bool { listening && !reading }
    /// The designer is at work and nothing else is going on.
    var making: Bool { brain.studio.job != nil && [.done, .resting].contains(brain.phase) }
    /// It finished by asking something, or by inviting them to say more, so it is waiting on them.
    var asksBack: Bool {
        guard brain.phase == .done, brain.studio.ready == nil else { return false }
        let s = brain.saying.trimmingCharacters(in: .whitespacesAndNewlines); return Quick.asks(s) || Self.plainer[s] != nil
    }
    /// Two things it says that would be wrong on the card. It isn't listening just because it said so.
    static let plainer = ["Go ahead, I'm ready.": "Go ahead, I'm ready.", "I've stopped there. Tell me what you'd like next.": "I've stopped there. What would you like next?"]
    /// A question that a plain yes or no answers, so nobody has to say or type it. "Thursday or Friday?" isn't one.
    var wantsYesOrNo: Bool {
        guard asksBack, !making, let last = brain.saying.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: CharacterSet(charactersIn: ".!?\n")).last(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })?.trimmingCharacters(in: .whitespaces) else { return false }
        return last.range(of: #"(?i)^(does (that|this)|is (that|this|it) (right|okay|ok|good|all right)|should i |shall i |do you want me to |would you like me to |want me to |sound (good|right))"#, options: .regularExpression) != nil
            && last.range(of: #"(?i)\bor\b"#, options: .regularExpression) == nil
    }
    /// The plan is used up for now.
    var allUsedUp: Bool { brain.phase == .trouble && (brain.energy?.least == 0 || brain.saying.contains("used up")) }
    /// Something only Setup can fix.
    var needsSetup: Bool { brain.phase == .trouble && (brain.saying.contains("sign in to ChatGPT") || brain.saying.contains("need the ChatGPT app")) || note?.contains("in Setup") == true }

    /// The two notes about talking are said by the top of the card instead, so they don't need to be there twice.
    var missed: Bool { note?.hasPrefix("I didn't catch that") == true }
    var lapsed: Bool { note?.hasPrefix("No rush.") == true }

    private var appURL: URL? { brain.app.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) } }

    var turn: Turn {
        let sitBack = "You don't need to do anything."
        if live {
            // Coral only once the microphone is really on, so the color is the sign to start.
            if askingMac { return Turn(.you, "Your Mac is asking", "Click Allow, so I can hear you.", .symbol("mic.fill")) }
            guard hearing else { return Turn(.nobody, "One second…", "Getting my ears on.", .symbol("ear")) }
            if muted { return Turn(.you, "You're muted", words.isEmpty ? "I can't hear you. Click Unmute when you're ready." : "I kept what you said. Click Unmute to go on.", .symbol("mic.slash.fill")) }
            let line = holdingKey ? "Keep holding. Let go when you're done." : waitForDone ? "I'll wait until you say “I'm done.”"
                : !words.isEmpty && fuse > 0.5 ? "Finished? I'll get going. Or just keep talking." : "Take your time. Pausing is fine."
            return Turn(.hearing, "I'm listening", line, .symbol("mic.fill"))
        }
        if gotIt { return Turn(.bird, "Got it", sitBack, .symbol("ellipsis")) }
        // They just tried to talk, so say so, even with an old answer or a question still on the card.
        if missed { return Turn(.you, "I didn't catch that", mostlyTypes ? "No hurry. Click Talk, or type it." : "No hurry. Click Talk, or hold \(keyChoice.label).", .symbol("arrow.down")) }
        if let a = arrived, brain.question == nil {
            if sounding { return Turn(.bird, "I'm reading it to you", "It's all written here too.", .symbol("waveform")) }
            return a.reminder ? Turn(.you, "It's time", "Click Got it once you've seen this.", .symbol("bell.fill")) : Turn(.nobody, a.title, "Read it whenever you like.", .symbol(a.title.lowercased().contains("morning") ? "sun.horizon.fill" : "tray.full.fill"))
        }
        // The microphone came on by itself and is off again. The question is still right there.
        let clickable = brain.question != nil || wantsYesOrNo
        if doubt == .needsClick, clickable { return Turn(.you, "This one needs a click", "So I know it's really you. Click Yes or No.", .symbol("arrow.down")) }
        // Never worded as a question: "Was that you?" above a Yes button would get the wrong yes.
        if doubt == .cantTell, clickable || asksBack { return Turn(.you, "I couldn't tell who that was", clickable ? "If it was you, click Yes or No, or click Talk." : "If it was you, click Talk and tell me again.", .symbol("arrow.down")) }
        let yours = cameBack ? "Welcome back. Your turn" : "Your turn"
        if let q = brain.question {
            if sounding { return Turn(.bird, "I'm talking", "Then it's your turn. No hurry.", .symbol("waveform")) }
            if q.teaching { return Turn(.you, yours, "No hurry. I'll see it when you do.", .symbol("arrow.down")) }
            if q.theirPart { return Turn(.you, yours, "One small thing, then click “I did it.”", .symbol("arrow.down")) }
            return Turn(.you, yours, mostlyTypes ? "Click Yes or No, or type it." : "Click Yes or No, or click Talk.", .symbol("arrow.down"))
        }
        if lapsed, !brain.busy { return Turn(.nobody, "Whenever you're ready", "Click Talk, or hold \(keyChoice.label).", .symbol("mic.fill")) }
        switch brain.phase {
        case .thinking: return Turn(.bird, brain.saying.isEmpty ? "I'm thinking" : "I'm on it", sitBack, .symbol("ellipsis"))
        case .working, .asking:
            if brain.inBackground { return Turn(.bird, "I'm working beside you", "Go ahead and use your Mac.", .symbol("person.2.fill")) }
            let u = appURL, name = u.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") }
            return Turn(.bird, name.map { "I'm working in \($0)" } ?? "I'm working on it", sitBack, u.map { .app($0.path) } ?? .symbol("ellipsis"))
        case .done:
            let ready = brain.studio.ready != nil
            if reading { return Turn(.hearing, ready ? "It's ready. I'm listening" : "Your turn, I'm listening", ready ? "Look it over, then tell me what to change." : wantsYesOrNo ? "No hurry. Read it, then click or just talk." : "No hurry. Read it, then just talk.", .symbol("mic.fill")) }
            if sounding { return Turn(.bird, "I'm talking", asksBack ? "Then it's your turn. No hurry." : "It's all written here too.", .symbol("waveform")) }
            if !brain.choices.isEmpty { return Turn(.you, yours, "Pick one, or tell me in your own words.", .symbol("arrow.down")) }
            if asksBack { return Turn(.you, yours, wantsYesOrNo ? "Click Yes or No, or tell me more." : mostlyTypes ? "No hurry. Type your answer below." : "No hurry. Click Talk to answer, or type it.", .symbol("arrow.down")) }
            if ready { return Turn(.nobody, "It's ready", "Saved in Documents, in Made by Freebird.", .symbol("checkmark")) }
            if making { return Turn(.bird, "I'm making it", sitBack, .symbol("paintbrush.pointed.fill")) }
            if brain.saying.hasPrefix("Okay, stopped") || brain.saying.hasPrefix("Okay, I stopped") { return Turn(.nobody, "Stopped", "Nothing more will happen.", .symbol("hand.raised.fill")) }
            // "Done" is only for when something was done. An answer is just an answer.
            return Turn(.nobody, brain.steps.isEmpty ? "Here you go" : "Done", "Nothing you need to do.", .symbol("checkmark"))
        case .trouble:
            if allUsedUp { return Turn(.nobody, "I need a rest", "Nothing is broken. It fills back up by itself.", .symbol("moon.zzz.fill")) }
            if needsSetup { return Turn(.you, "Your turn", "One small thing, and then I can help.", .symbol("arrow.down")) }
            return Turn(.nobody, "That was me, not you", "You didn't do anything wrong.", .symbol("arrow.clockwise"))
        case .resting:
            if making { return Turn(.bird, "I'm making it", sitBack, .symbol("paintbrush.pointed.fill")) }
            if pickUp != nil { return Turn(.nobody, "Welcome back", "Want to keep going with this?", .symbol("bookmark.fill")) }
            if showPlan { return Turn(.nobody, "Your ChatGPT plan", "What's left of it right now.", .symbol("battery.75percent")) }
            if news != nil, note == nil { return Turn(.nobody, "I just got better", "Here's what's new.", .symbol("sparkles")) }
            if typing { return Turn(.nobody, "Type to me", "Press Return when you're done.", .symbol("keyboard")) }
            if note?.contains(keyChoice.label) == true { return Turn(.nobody, "Whenever you're ready", "There's no hurry.", .symbol("mic.fill")) }
            return Turn(.nobody, "A quick note", "Close it whenever you're done reading.", .symbol("text.bubble.fill"))
        }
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

/// The keys to hold, drawn the way they look on the keyboard, so nobody has to know what "Control" is called.
struct Keycaps: View {
    let choice: HotKey.Choice
    var size: CGFloat = 1
    private var names: [(String, String)] {
        choice.label.components(separatedBy: " + ").map { $0 == "Control" ? ("control", "⌃") : $0 == "Option" ? ("option", "⌥") : ("space bar", "") }
    }
    var body: some View {
        HStack(spacing: 7 * size) {
            ForEach(names, id: \.0) { n, mark in
                VStack(alignment: .trailing, spacing: 1) {
                    if !mark.isEmpty { Text(mark).font(.system(size: 14 * size, weight: .medium)) }
                    Text(n).font(.system(size: 13 * size, weight: .medium)).fixedSize()
                }
                .foregroundStyle(Look.ink).frame(width: (mark.isEmpty ? 150 : 66) * size, height: 50 * size)
                .background(Look.key, in: RoundedRectangle(cornerRadius: 9 * size, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 9 * size, style: .continuous).strokeBorder(Look.edge) }
                .background(alignment: .bottom) { RoundedRectangle(cornerRadius: 10 * size, style: .continuous).fill(Look.edge).offset(y: 3.5 * size) }      // the side of the key
            }
        }.accessibilityElement(children: .ignore).accessibilityLabel(choice.label)
    }
}
