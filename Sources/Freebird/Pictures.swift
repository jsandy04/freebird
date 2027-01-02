import AppKit
import SwiftUI
import FreebirdCore

/// Draws every state to image files, so the design can be checked without using the screen.
@MainActor
enum Pictures {
    static func make(_ dir: String) async {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let tmp = FileManager.default.temporaryDirectory.appending(path: "desk-pictures-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let mem = Memory(folder: tmp)
        mem.remember("Goes by Ana", as: .about); mem.remember("Likes emails short and friendly, signed Ana", as: .preferences)
        mem.remember("Maria Lopez is a buyer moving from Chicago", as: .people)
        mem.remember("Open house flyers start from last month's copy in Pages", as: .howto)
        func desk(_ f: (Desk) -> Void) -> Desk { let d = Desk(brain: Brain(memory: mem)); d.speaker.isOn = false; d.solid = true; d.compact = false; d.offersIdeas = true; f(d); return d }
        let ask = "Find Maria's email and tell her Thursday at two works", plan = "I can sort it into active clients by last name, then listings, marketing, forms and closed files by year. Extra copies would go in one folder for you to check. Does that sound right?"
        func st(_ t: String, _ done: Bool) -> Brain.Step { .init(id: t, text: t, finished: done, app: nil) }
        let sent = [st("Opening Mail", true), st("Writing your reply", true)]
        // A made-up flyer, for the pictures of it being made
        let press = Press(), spot = FileManager.default.temporaryDirectory.appending(path: "freebird-pictures-\(UUID().uuidString)"); try? FileManager.default.createDirectory(at: spot, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: spot) }
        let page = try? await press.proof("<style>body{width:816px;height:1056px;background:#f6efe4;color:#1f3b38;font-family:'Avenir Next';position:relative}.t{background:linear-gradient(170deg,#f2b27a,#d9674a 55%,#5b3a55);height:560px}h1{font:700 104px/1 Didot;margin:44px 60px 16px}p{font-size:27px;margin:10px 60px}.f{position:absolute;left:0;bottom:48px;font-size:16px}</style><div class=t></div><h1>Open Saturday</h1><p>11 to 2, coffee on us</p><p>14 Saguaro Lane</p><p class=f>Ana Reyes, Saguaro Realty. Equal Housing Opportunity.</p>", size: Press.sizes["flyer"]!, folder: spot).picture
        func making(_ title: String, _ stage: String, _ n: Int, _ i: NSImage?, done: Bool = false) -> Desk { desk { $0.brain.pose(.done, asked: "Make a flyer for my open house Saturday", saying: done ? "Your flyer is ready! Want anything changed?" : "I'm making it now."); $0.brain.studio.pose(title: title, stage: stage, draft: n, page: i, done: done) } }
        let soon = Date().addingTimeInterval(5400), later = Date().addingTimeInterval(400000), full = Brain.Energy(left: 74, weekLeft: 80, refills: nil)
        let states: [(String, Desk)] = [
            // Nothing going on
            ("1-resting", desk { _ in }),
            ("15-resting-battery", desk { $0.brain.pose(.resting, energy: .init(left: 72, weekLeft: 64, refills: nil)) }),
            ("26-update-small", desk { $0.update = "9.9.9"; $0.brain.pose(.resting, energy: full) }),
            ("32-idea", desk { $0.pretendIdea("Which of these emails need an answer from me?"); $0.brain.pose(.resting, energy: full) }),
            ("6-welcome-back", desk { $0.pickUp = "The open house flyer is drafted in Pages. Next: add the kitchen photo." }),
            ("33-news", desk { $0.news = "You can always tell whose turn it is now, and there's a Settings window." }),
            ("34-didnt-catch", desk { $0.note = "I didn't catch that. Take your time, then hold Control + Space and tell me." }),
            ("7-no-mic", desk { $0.typing = true; $0.note = ListenError.noMicrophone.errorDescription }),
            // The microphone
            ("2-listening-start", desk { $0.listening = true; $0.wave = $0.wave.map { _ in 0 } }),
            ("49-mac-asks", desk { $0.pretendMacAsks() }),
            ("50-lapsed", desk { $0.note = "No rush. When you're ready, hold Control + Space and talk for as long as you like." }),
            ("35-listening-idea", desk { $0.pretendListening(""); $0.wave = $0.wave.map { _ in 0.04 }; $0.pretendIdea("What are the main points on this page?") }),
            ("18-listening-new", desk { $0.pretendListening("So what I need is, um, all the pictures from") }),
            ("36-listening-hold", desk { $0.pretendHolding("Find Maria's email and tell her Thursday") }),
            ("37-listening-finished", desk { $0.pretendListening("Find Maria's email and tell her Thursday at two works", quiet: 0.7) }),
            ("38-got-it", desk { $0.pretendGotIt(ask) }),
            // The bird is busy
            ("39-thinking", desk { $0.brain.pose(.thinking, asked: ask) }),
            ("3-working", desk { $0.brain.pose(.working, asked: ask, saying: "I'll find her email first, then write back.", steps: [st("Opening Mail", true), st("Looking for Maria's email", true), st("Writing your reply", false)], app: "com.apple.mail") }),
            ("16-tidying", desk { $0.brain.pose(.working, asked: "Organize my downloads folder", steps: [st("Looking through your downloads", true), st("Putting the listing photos together", true), st("Sorting contracts by address", false)], app: "com.apple.finder", since: Date().addingTimeInterval(-130)) }),
            ("40-talking-over-work", desk { $0.brain.pose(.working, asked: ask, steps: sent, app: "com.apple.mail"); $0.pretendListening("Are you still working on") }),
            ("41-talking", desk { $0.pretendTalking(); $0.brain.pose(.done, asked: "What do I have this week?", saying: "Three showings and a closing. The first is Tuesday at ten, on Saguaro Lane.") }),
            ("22-making-start", making("Saturday open house flyer", "Picking the look", 0, nil)),
            ("23-making", making("Saturday open house flyer", "Making it better", 2, page)),
            // Waiting for them
            ("4-asking", desk { $0.brain.pose(.asking, asked: ask, app: "com.apple.mail", question: "Send this to Maria Lopez?") }),
            ("29-back-to-a-question", desk { $0.brain.pose(.asking, asked: ask, question: "Is it okay to send this email to Maria Lopez at maria@example.com?"); $0.pretendBack() }),
            ("51-couldnt-tell", desk { $0.brain.pose(.done, asked: "Organize my downloads folder", saying: "They're all sorted. Which house do the four photos without names belong to?"); $0.pretendDoubt(.cantTell) }),
            ("52-needs-a-click", desk { $0.brain.pose(.done, asked: "Write back to Maria", saying: "Your reply to Maria is ready. Want me to send it?"); $0.pretendDoubt(.needsClick) }),
            ("53-couldnt-tell-yes-no", desk { $0.brain.pose(.done, asked: "Organize my work folder", saying: plan); $0.pretendDoubt(.cantTell) }),
            ("19-your-turn", desk { $0.brain.pose(.asking, asked: "Check my MLS messages", app: "com.apple.Safari", question: "Type your password, then press Return.", theirPart: true) }),
            ("19-teaching", desk { $0.brain.pose(.asking, asked: "Show me how to add a task in monday", steps: [.init(id: "1", text: "Click Open Houses, on the left", finished: true, app: "com.apple.Safari"), .init(id: "2", text: "Click New item", finished: false, app: "com.apple.Safari")], app: "com.apple.Safari", question: "Click New item. That's how you add a task.", theirPart: true, teaching: true) }),
            ("20-asks", desk { $0.brain.pose(.done, asked: "Organize my downloads folder", saying: "They're all sorted. Which house do the four photos without names belong to?") }),
            ("42-asks-yes-no", desk { $0.brain.pose(.done, asked: "Organize my work folder", saying: plan) }),
            ("28-reading", desk { $0.brain.pose(.done, asked: "Organize my work folder", saying: plan); $0.pretendReading() }),
            ("30-answering", desk { $0.brain.pose(.done, asked: "Organize my work folder", saying: plan); $0.pretendListening("Yes, but put the closed ones") }),
            // Finished
            ("5-done", desk { $0.brain.pose(.done, asked: ask, saying: "Sent. Maria knows Thursday at two works.", steps: sent, energy: full) }),
            ("43-answer", desk { $0.brain.pose(.done, asked: "What do I have this week?", saying: "Three showings and a closing. The first is Tuesday at ten, on Saguaro Lane.", energy: full) }),
            ("17-tidied", desk { $0.brain.pose(.done, asked: "Organize my downloads folder", saying: "All sorted. Your listing photos, contracts and receipts each have their own folder now, and I left four things I wasn't sure about.", steps: sent, app: "com.apple.finder", energy: full, putBackable: 1) }),
            ("24-made", making("Saturday open house flyer", "", 2, page, done: true)),
            ("47-long-ask", desk { $0.brain.pose(.working, asked: String(repeating: "Make sure our website is current, all the links are working, and the seminar campaign goes out every month. ", count: 9), saying: "I'm checking every link on your website first.", steps: [Brain.Step(id: "1", text: "Opening your website", finished: true, app: "com.apple.Safari"), Brain.Step(id: "2", text: "Checking the links", finished: false, app: "com.apple.Safari")]) }),
            ("48-mixed", desk { $0.pretendListening("and then tell him I said"); $0.draft = "Send Tom the gate code, it's 4419" }),
            ("49-choices", desk { $0.brain.pose(.done, asked: "Can you just handle all my marketing", saying: "I can plan it and make it, and I'll always ask before anything goes public. What should I start with?", choices: ["Make a flyer for a listing", "Write a week of posts", "Check my website for broken links"]) }),
            ("44-picture", desk { $0.typing = true; $0.hand.pose(Self.sample(), offer: nil) }),
            ("45-copied-one", desk { $0.pretendListening("Can you put this on the"); $0.hand.pose([], offer: .picture) }),
            ("46-with-picture", desk { $0.brain.pose(.done, asked: "Who is this from?", saying: "It's from Saguaro Title. They want your signature on page 3.", given: Self.sample()) }),
            ("40-send-letter", desk { $0.brain.pose(.asking, asked: "Tell Maria Thursday at two works", question: "Send this email to maria@example.com?", detail: "To: maria@example.com\nThursday showing\n\nHi Maria,\n\nThursday at two works. I'll meet you at the front door on Via Montoya. And yes, the pool heater stays.\n\nTalk soon,\nAna") }),
            ("41-reminder", desk { $0.arrived = Arrival(title: "Call Tom about the signature page", text: "He needs it by noon.", reminder: true, routine: nil) }),
            ("42-brief", desk { $0.arrived = Arrival(title: "Your morning brief", text: "Two showings today: Saguaro Lane at 10:00 and Ocotillo Way at 2:30.\n\nMaria Lopez asked if the pool heater stays. She'd like to know before the showing.\n\nTom Hendricks needs your signature page by noon tomorrow, or closing moves to Monday.\n\nYou left off on the Saturday flyer. It still needs a kitchen photo.", reminder: false, routine: nil) }),
            ("43-suggest", desk { $0.brain.pose(.done, asked: "Did Maria write me back?", saying: "Yes, this morning. Thursday at two works for her."); $0.suggested = Connections.known[0] }),
            ("21-long", desk { $0.brain.pose(.done, asked: "Now, with that said, we need to organize a folder I have with all my work documents, completely from start to finish so that it makes more sense. There are tons of files, there might be some duplicates, and I want to make sure we keep the correct versions.", saying: "It's all in order. Active clients are by last name, then listings, marketing, forms and closed files by year. Extra copies are in one folder for you to check.", steps: sent, energy: full) }),
            ("27-update", desk { $0.update = "9.9.9"; $0.brain.pose(.done, asked: ask, saying: "Sent. Maria knows Thursday at two works.", steps: sent, energy: full) }),
            ("44-note-under-answer", desk { $0.brain.pose(.done, asked: ask, saying: "Sent. Maria knows Thursday at two works.", steps: sent, energy: full); $0.note = "I didn't catch that. Take your time, then hold Control + Space and tell me." }),
            ("45-stopped", desk { $0.brain.pose(.done, asked: ask, saying: "Okay, stopped.", energy: full) }),
            // The plan, and things going wrong
            ("14-plan", desk { $0.brain.pose(.resting, energy: .init(left: 38, weekLeft: 64, refills: soon, weekRefills: later), lastJob: 2); $0.showPlan = true }),
            ("8-running-low", desk { $0.brain.pose(.done, asked: ask, saying: "Sent. Maria knows Thursday at two works.", steps: sent, energy: .init(left: 14, weekLeft: 60, refills: soon)) }),
            ("46-all-used", desk { $0.brain.pose(.trouble, asked: ask, saying: "I've used up what your ChatGPT plan allows for now. I'll be back at \(soon.formatted(date: .omitted, time: .shortened)).", energy: .init(left: 0, weekLeft: 52, refills: soon, weekRefills: later)) }),
            ("47-went-wrong", desk { $0.brain.pose(.trouble, asked: ask, saying: "Something went wrong on my end. Ask me again in a moment.", energy: full) }),
            ("48-sign-in", desk { $0.openSetup = {}; $0.brain.pose(.trouble, asked: ask, saying: "I need you to sign in to ChatGPT first.") }),
        ]
        // The same things, small. A question opens it by itself, so there it only shows small if they shrank it anyway.
        let little: [(String, Desk)] = [
            ("60-small-resting", desk { _ in }),
            ("61-small-update", desk { $0.update = "9.9.9" }),
            ("62-small-listening", desk { $0.pretendListening("Find Maria's email") }),
            ("63-small-holding", desk { $0.pretendHolding("Find Maria's email") }),
            ("64-small-got-it", desk { $0.pretendGotIt(ask) }),
            ("65-small-thinking", desk { $0.brain.pose(.thinking, asked: ask) }),
            ("66-small-working", desk { $0.brain.pose(.working, asked: ask, steps: [st("Opening Mail", true), st("Writing your reply", false)], app: "com.apple.mail") }),
            ("67-small-making", making("Saturday open house flyer", "Making it better", 2, page)),
            ("68-small-talking", desk { $0.pretendTalking(); $0.brain.pose(.done, asked: "What do I have this week?", saying: "Three showings and a closing. The first is Tuesday at ten, on Saguaro Lane.") }),
            ("69-small-done", desk { $0.brain.pose(.done, asked: ask, saying: "Sent. Maria knows Thursday at two works.", steps: sent) }),
            ("70-small-made", making("Saturday open house flyer", "", 2, page, done: true)),
            ("71-small-didnt-catch", desk { $0.note = "I didn't catch that. Take your time, then hold Control + Space and tell me." }),
            ("72-small-note", desk { $0.note = "It's on your Desktop, called Freebird report. It has what you asked me lately, so look it over before you share it." }),
            ("73-small-opens-to-ask", desk { $0.brain.pose(.asking, asked: ask, app: "com.apple.mail", question: "Send this to Maria Lopez?") }),
            ("74-small-opens-when-wrong", desk { $0.brain.pose(.trouble, asked: ask, saying: "Something went wrong on my end. Ask me again in a moment.") }),
            ("76-small-couldnt-tell", desk { $0.brain.pose(.done, asked: "Organize my downloads folder", saying: "Which house do the four photos belong to?"); $0.pretendDoubt(.cantTell); $0.resize() }),
            ("75-small-question-shrunk", desk { $0.brain.pose(.asking, asked: ask, app: "com.apple.mail", question: "Send this to Maria Lopez?"); $0.resize() }),
        ]
        for (_, d) in little { d.compact = true }
        for look in [NSAppearance.Name.aqua, .darkAqua] {
            NSAppearance(named: look)!.performAsCurrentDrawingAppearance {
                for (n, c, title) in [("11-pointer", Look.calm, "Writing back to Maria"), ("12-pointer-asking", Look.ask, "Send to Maria?")] {
                    let img = Stage.drawing(NSColor(c).usingColorSpace(.sRGB)!, title: title, button: CGRect(x: 60, y: 120, width: 96, height: 36), size: CGSize(width: 460, height: 190), back: NSColor(white: look == .aqua ? 0.95 : 0.15, alpha: 1))
                    if let img { try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(n)-\(look == .aqua ? "light" : "dark").png")) }
                }
            }
            let t = look == .aqua ? "light" : "dark"
            for (n, d) in states + little { shot(PillView(desk: d), look, "\(dir)/\(n)-\(t).png") }
            for p in SetupView.Page.allCases { shot(SetupView(desk: desk { $0.mostlyTypes = false; $0.talksBack = true }, done: {}, preview: p), look, "\(dir)/9-setup-\(p.rawValue + 1)-\(p)-\(t).png") }
            for p in SettingsView.Part.allCases { shot(SettingsView(desk: desk { Self.fill($0); $0.mostlyTypes = false; $0.talksBack = true }, levers: .init(version: { "Freebird 9.9.9. The newest, checked today at 9:41 AM" }), part: p).frame(width: 820, height: 620), look, "\(dir)/13-settings-\(p)-\(t).png") }
            shot(ReportView(memory: mem, version: "9.9.9", pose: ("It kept stopping in the middle, and I couldn't tell if it was done.", false), done: {}, saved: { _ in }), look, "\(dir)/32-report-\(t).png")
            shot(ReportView(memory: mem, version: "9.9.9", pose: ("", true), done: {}, saved: { _ in }), look, "\(dir)/33-report-sent-\(t).png")
            shot(TalkView(lines: [.init(day: "Wednesday, December 30, 2026", time: "2:10 PM", asked: "Find Maria's email and tell her Thursday at two works", said: "Sent. Maria knows Thursday at two works."), .init(day: "Wednesday, December 30, 2026", time: "2:31 PM", asked: "Make a flyer for my open house Saturday", said: "Your flyer is ready! Want anything changed?")]).frame(width: 520, height: 460), look, "\(dir)/31-talk-\(t).png")
            shot(OfferView(offers: [.init(fact: "Sells homes in Tucson and the towns around it", kind: .about, personal: false), .init(fact: "Works most Saturdays", kind: .about, personal: false), .init(fact: "Likes emails short and friendly, signed Ana", kind: .preferences, personal: false), .init(fact: "Maria Lopez is a buyer moving from Chicago", kind: .people, personal: false), .init(fact: "Sees a heart doctor every March", kind: .about, personal: true)], keep: { _ in }).frame(width: 540, height: 600), look, "\(dir)/25-offer-\(t).png")
        }
    }
    /// The rules the pictures can't show: who the turn belongs to, and when the small card opens and closes by itself.
    static func rules() -> Bool {
        let tmp = FileManager.default.temporaryDirectory.appending(path: "desk-rules-\(UUID().uuidString)"); defer { try? FileManager.default.removeItem(at: tmp) }
        let d = Desk(brain: Brain(memory: Memory(folder: tmp))); d.speaker.isOn = false; d.solid = true; d.compact = true
        var held = 0, broken: [String] = []
        func expect(_ ok: Bool, _ what: String) { if ok { held += 1 } else { broken.append(what) } }
        expect(!d.open, "small stays small at rest")
        d.brain.pose(.working, asked: "a", steps: [.init(id: "1", text: "Looking", finished: false, app: nil)]); expect(!d.open && d.turn.side == .bird, "small stays small while it works")
        d.brain.pose(.asking, asked: "a", question: "Send this?"); expect(d.open && d.turn.side == .you, "a question opens it")
        d.resize(); expect(!d.open && d.compact && d.turn.side == .you, "they can still shrink a question, and it says it's their turn")
        d.resize(); expect(d.open && d.compact, "opening a shrunk question doesn't change the size they picked")
        d.resize(); d.brain.pose(.asking, asked: "a", question: "Send this?"); expect(d.open, "the next question opens it again, even with the same words")
        d.brain.pose(.working, asked: "a"); expect(!d.open, "and it goes back to small after")
        d.brain.pose(.trouble, asked: "a", saying: "Something went wrong on my end."); expect(d.open, "it opens when something went wrong")
        d.brain.pose(.done, asked: "a", saying: "Which one?"); expect(d.open && d.turn.side == .you, "it opens when an answer ends by asking")
        d.brain.pose(.done, asked: "a", saying: "Sent.", steps: [.init(id: "1", text: "Sending", finished: true, app: nil)]); expect(!d.open && d.turn.title == "Done", "a plain answer fits in the small one")
        d.typing = true; expect(d.open, "typing needs the box, so it opens"); d.typing = false; expect(!d.open, "and closes after")
        d.resize(); expect(d.open && !d.compact, "Bigger makes it big"); d.brain.pose(.resting); expect(d.open, "and it stays big")
        d.brain.pose(.done, asked: "a", saying: "It's 564."); expect(d.turn.title != "Done", "never says Done when nothing was done")
        d.brain.pose(.done, asked: "a", saying: "Go ahead, I'm ready."); expect(d.turn.side == .you, "never looks finished when it is waiting for them")
        for (q, yes) in [("Does that sound right?", true), ("Want me to send it?", true), ("Should I do Thursday or Friday?", false), ("Which day works?", false), ("All sorted.", false)] { d.brain.pose(.done, asked: "a", saying: q); expect(d.wantsYesOrNo == yes, "yes and no buttons for: \(q)") }
        d.brain.pose(.done, asked: "a", saying: "Sent."); d.listening = true; expect(d.turn.side == .nobody, "no coral until the microphone is on")
        d.pretendListening("hello"); expect(d.turn.side == .hearing, "coral when it is"); d.pretendReading(); d.listening = false
        // When it may listen, and what the card says after
        d.brain.pose(.asking, asked: "a", question: "Send this?"); expect(d.turn.side == .you && d.turn.line.contains("Click Yes or No"), "a question that needs a click is gold and says to click")
        d.brain.pose(.done, asked: "a", saying: "Which one?"); d.pretendReading(); expect(d.turn.side == .hearing && !d.wantsKeyboard && !d.live, "coral when it listens by itself, with the question still full size, and it doesn't take the keyboard")
        d.tapOrb(); expect(!d.byItself && d.live && d.turn.title == "I'm listening", "clicking Talk makes it theirs"); d.listening = false
        d.pretendReading(); d.micOff(); expect(d.turn.side == .you && d.brain.saying == "Which one?" && d.open, "when it goes off by itself, the question is still there, in gold")
        for x in [Desk.Doubt.cantTell, .needsClick] { d.pretendDoubt(x); expect(d.turn.side == .you && d.turn.line.lowercased().contains("click talk") && d.brain.saying == "Which one?", "a doubt says what to do and leaves the question up") }
        d.brain.pose(.done, asked: "a", saying: "Want me to send it?"); d.pretendDoubt(.needsClick); expect(d.turn.title == "This one needs a click" && d.wantsYesOrNo, "a yes that can't count says to click, with the buttons right there")
        d.pretendDoubt(.cantTell); expect(d.wantsYesOrNo && !d.turn.title.contains("?"), "never puts its own question above the Yes and No buttons")
        d.press("no"); expect(d.doubt == nil, "and that goes away once they do"); d.brain.pose(.done, asked: "a", saying: "Sent.")
        d.note = "I didn't catch that. Try again."; expect(d.turn.title == "I didn't catch that" && d.brain.saying == "Sent.", "a missed word says so without hiding the answer")
        // What it keeps the Mac on for. Picking a choice looks again right away.
        let was = d.staysOn, r = d.brain.routines; defer { d.staysOn = was }; d.brain.pose(.resting); d.note = nil; d.listening = false
        d.staysOn = .working; expect(d.upFor == nil, "nothing to do, so the Mac may rest, but it says \(d.upFor ?? "")")
        _ = r.add(title: "Check email", what: "x", kind: .job, rule: .every(hours: 1)); d.staysOn = .working; expect(d.upFor == nil, "a check that repeats all day doesn't keep it on")
        _ = r.add(title: "Bread", what: "", kind: .remind, rule: .once(Date().addingTimeInterval(600))); d.staysOn = .working; expect(d.upFor?.hasPrefix("Bread, ") == true, "a timer does, and it says which")
        r.all.forEach { r.remove($0.id) }; d.staysOn = .working; expect(d.upFor == nil, "and it lets go after")
        d.pretendListening("hello"); d.staysOn = .working; let talking = d.upFor; d.listening = false; d.staysOn = .working; expect((talking == "we're talking" || Awake.idle >= 1800) && d.upFor == nil, "stays up while they talk")
        if !Awake.onBattery { d.staysOn = .pluggedIn; expect(d.upFor == "it's plugged in", "and while it's plugged in, if they picked that") }
        print(broken.isEmpty ? "\(held) card rules hold" : "BROKEN: " + broken.joined(separator: "; ")); return broken.isEmpty
    }
    private static func sample() -> [Handed] {
        let c = CGContext(data: nil, width: 240, height: 240, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        for (r, k) in [(CGRect(x: 0, y: 0, width: 240, height: 240), NSColor.systemTeal), (CGRect(x: 0, y: 0, width: 240, height: 90), .systemGreen), (CGRect(x: 60, y: 70, width: 120, height: 80), .white), (CGRect(x: 105, y: 70, width: 30, height: 50), .brown)] { c.setFillColor(k.cgColor); c.fill(r) }
        return [Handed(kind: .picture, name: "House.png", file: URL(fileURLWithPath: "/tmp/House.png"), seen: nil, thumb: c.makeImage())]
    }
    /// A few made-up accounts and reminders, so the pages aren't empty.
    private static func fill(_ d: Desk) {
        func one(_ app: String) -> JSON { ["description": "x", "annotations": ["readOnlyHint": true], "inputSchema": [:] as JSON, "_meta": ["connector_name": app]] }
        d.brain.connections.take([["name": "codex_apps", "tools": ["gmail.a": one("Gmail"), "canva.a": one("Canva"), "slack.a": one("Slack")]]]); d.connecting = "Google Calendar"
        if d.brain.filing.all.isEmpty { d.brain.filing.pose() }
        let r = d.brain.routines; r.all.forEach { r.remove($0.id) }; let c = Calendar.current
        _ = r.add(title: "Morning brief", what: "x", kind: .job, rule: .daily(hour: 8, minute: 0, days: [2, 3, 4, 5, 6])); _ = r.add(title: "Call Tom about the signature page", what: "", kind: .remind, rule: .once(c.date(byAdding: .day, value: 1, to: c.date(bySettingHour: 11, minute: 0, second: 0, of: Date())!)!)); _ = r.add(title: "Check for a reply from the title company", what: "x", kind: .job, rule: .every(hours: 3), onlyNews: true)
    }
    private static func shot<V: View>(_ v: V, _ look: NSAppearance.Name, _ path: String) {
        let back = look == .aqua ? NSColor(white: 0.86, alpha: 1) : NSColor(white: 0.08, alpha: 1)
        let h = NSHostingView(rootView: v.background(Color(nsColor: back)))
        let w = NSWindow(contentRect: .init(origin: .zero, size: h.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: look); w.contentView = h; h.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        // Twice the size, so small words can be judged on any screen.
        guard let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(h.bounds.width * 2), pixelsHigh: Int(h.bounds.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        r.size = h.bounds.size; h.cacheDisplay(in: h.bounds, to: r)
        try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
