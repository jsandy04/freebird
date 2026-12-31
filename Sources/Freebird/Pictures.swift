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
        func desk(_ f: (Desk) -> Void) -> Desk { let d = Desk(brain: Brain(memory: mem)); d.speaker.isOn = false; d.solid = true; f(d); return d }
        let ask = "Find Maria's email and tell her Thursday at two works"
        func st(_ t: String, _ done: Bool) -> Brain.Step { .init(id: t, text: t, finished: done, app: nil) }
        // A made-up flyer, for the pictures of it being made
        let press = Press(), spot = FileManager.default.temporaryDirectory.appending(path: "freebird-pictures-\(UUID().uuidString)"); try? FileManager.default.createDirectory(at: spot, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: spot) }
        let page = try? await press.proof("<style>body{width:816px;height:1056px;background:#f6efe4;color:#1f3b38;font-family:'Avenir Next';position:relative}.t{background:linear-gradient(170deg,#f2b27a,#d9674a 55%,#5b3a55);height:560px}h1{font:700 104px/1 Didot;margin:44px 60px 16px}p{font-size:27px;margin:10px 60px}.f{position:absolute;left:0;bottom:48px;font-size:16px}</style><div class=t></div><h1>Open Saturday</h1><p>11 to 2, coffee on us</p><p>14 Saguaro Lane</p><p class=f>Ana Reyes, Saguaro Realty. Equal Housing Opportunity.</p>", size: Press.sizes["flyer"]!, folder: spot).picture
        func making(_ title: String, _ stage: String, _ n: Int, _ i: NSImage?, done: Bool = false) -> Desk { desk { $0.brain.pose(.done, asked: "Make a flyer for my open house Saturday", saying: done ? "Your flyer is ready! Want anything changed?" : "I'm making it now."); $0.brain.studio.pose(title: title, stage: stage, draft: n, page: i, done: done) } }
        let states: [(String, Desk)] = [
            ("1-resting", desk { _ in }),
            ("2-listening", desk { $0.listening = true; $0.level = 0.7; $0.words = "Find Maria's email and tell her Thursday" }),
            ("3-working", desk { $0.brain.pose(.working, asked: ask, steps: [st("Opening Mail", true), st("Looking for Maria's email", true), st("Writing your reply", false)], app: "com.apple.mail") }),
            ("4-asking", desk { $0.brain.pose(.asking, asked: ask, app: "com.apple.mail", question: "Send this to Maria Lopez?") }),
            ("5-done", desk { $0.brain.pose(.done, asked: ask, saying: "Sent. Maria knows Thursday at two works.", energy: .init(left: 74, weekLeft: 80, refills: nil)) }),
            ("6-welcome-back", desk { $0.pickUp = "The open house flyer is drafted in Pages. Next: add the kitchen photo." }),
            ("7-no-mic", desk { $0.typing = true; $0.note = ListenError.noMicrophone.errorDescription }),
            ("14-plan", desk { $0.brain.pose(.done, asked: ask, saying: "Sent. Maria knows Thursday at two works.", energy: .init(left: 38, weekLeft: 64, refills: Date().addingTimeInterval(7200), weekRefills: Date().addingTimeInterval(400000)), lastJob: 2); $0.showPlan = true }),
            ("15-resting-battery", desk { $0.brain.pose(.resting, energy: .init(left: 72, weekLeft: 64, refills: nil)) }),
            ("16-tidying", desk { $0.brain.pose(.working, asked: "Organize my downloads folder", steps: [st("Looking through your downloads", true), st("Putting the listing photos together", true), st("Sorting contracts by address", false)], app: "com.apple.finder", since: Date().addingTimeInterval(-130)) }),
            ("17-tidied", desk { $0.brain.pose(.done, asked: "Organize my downloads folder", saying: "All sorted. Your listing photos, contracts and receipts each have their own folder now, and I left four things I wasn't sure about.", app: "com.apple.finder", putBackable: 1) }),
            ("18-listening-new", desk { $0.pretendListening("So what I need is, um, all the pictures from") }),
            ("19-your-turn", desk { $0.brain.pose(.asking, asked: "Check my MLS messages", app: "com.apple.Safari", question: "Type your password, then press Return.", theirPart: true) }),
            ("20-asks", desk { $0.brain.pose(.done, asked: "Organize my downloads folder", saying: "They're all sorted. Which house do the four photos without names belong to?") }),
            ("22-making-start", making("Saturday open house flyer", "Picking the look", 0, nil)),
            ("23-making", making("Saturday open house flyer", "Making it better", 2, page)),
            ("24-made", making("Saturday open house flyer", "", 2, page, done: true)),
            ("28-reading", desk { $0.brain.pose(.done, asked: "Organize my work folder", saying: "I can sort it into active clients by last name, then listings, marketing, forms and closed files by year. Extra copies would go in one folder for you to check. Does that sound right?"); $0.pretendReading() }),
            ("29-reading-yes", desk { $0.brain.pose(.asking, asked: ask, question: "Is it okay to send this email to Maria Lopez at maria@example.com?"); $0.pretendReading() }),
            ("30-answering", desk { $0.brain.pose(.done, asked: "Organize my work folder", saying: "I can sort it into active clients by last name, then listings, marketing, forms and closed files by year. Extra copies would go in one folder for you to check. Does that sound right?"); $0.pretendListening("Yes, but put the closed ones") }),
            ("26-update-small", desk { $0.update = "9.9.9" }),
            ("27-update", desk { $0.update = "9.9.9"; $0.brain.pose(.done, asked: ask, saying: "Sent. Maria knows Thursday at two works.") }),
            ("21-long", desk { $0.pretendTalking(); $0.brain.pose(.done, asked: "Now, with that said, we need to organize a folder I have with all my work documents, completely from start to finish so that it makes more sense. There are tons of files, there might be some duplicates, and I want to make sure we keep the correct versions.", saying: "Here's my plan: active clients by last name, then listings, marketing, forms and closed files by year. Extra copies go in one folder for you to check.") }),
            ("8-running-low", desk { $0.brain.pose(.done, asked: ask, saying: "Sent. Maria knows Thursday at two works.", energy: .init(left: 14, weekLeft: 60, refills: Date().addingTimeInterval(5400))) }),
        ]
        for look in [NSAppearance.Name.aqua, .darkAqua] {
            NSAppearance(named: look)!.performAsCurrentDrawingAppearance {
                for (n, c, title) in [("11-pointer", Look.calm, "Writing back to Maria"), ("12-pointer-asking", Look.ask, "Send to Maria?")] {
                    let img = Stage.drawing(NSColor(c).usingColorSpace(.sRGB)!, title: title, button: CGRect(x: 60, y: 120, width: 96, height: 36), size: CGSize(width: 460, height: 190), back: NSColor(white: look == .aqua ? 0.95 : 0.15, alpha: 1))
                    if let img { try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(dir)/\(n)-\(look == .aqua ? "light" : "dark").png")) }
                }
            }
            let t = look == .aqua ? "light" : "dark"
            for (n, d) in states { shot(PillView(desk: d), look, "\(dir)/\(n)-\(t).png") }
            shot(YoursView(desk: desk { $0.mostlyTypes = false; $0.talksBack = true }, button: "Say hello", done: {}), look, "\(dir)/13-yours-\(t).png")
            shot(SetupView(desk: desk { _ in }, done: {}, preview: true), look, "\(dir)/9-setup-\(t).png")
            shot(ReportView(memory: mem, version: "9.9.9", pose: ("It kept stopping in the middle, and I couldn't tell if it was done.", nil), done: {}, saved: { _ in }), look, "\(dir)/32-report-\(t).png")
            shot(ReportView(memory: mem, version: "9.9.9", pose: ("", "K7P2QX"), done: {}, saved: { _ in }), look, "\(dir)/33-report-sent-\(t).png")
            shot(TalkView(lines: [.init(day: "Wednesday, December 30, 2026", time: "2:10 PM", asked: "Find Maria's email and tell her Thursday at two works", said: "Sent. Maria knows Thursday at two works."), .init(day: "Wednesday, December 30, 2026", time: "2:31 PM", asked: "Make a flyer for my open house Saturday", said: "Your flyer is ready! Want anything changed?")]).frame(width: 520, height: 460), look, "\(dir)/31-talk-\(t).png")
            shot(MemoryView(memory: mem, bring: {}).frame(width: 520, height: 620), look, "\(dir)/10-memory-\(t).png")
            shot(OfferView(offers: [.init(fact: "Sells homes in Tucson and the towns around it", kind: .about, personal: false), .init(fact: "Works most Saturdays", kind: .about, personal: false), .init(fact: "Likes emails short and friendly, signed Ana", kind: .preferences, personal: false), .init(fact: "Maria Lopez is a buyer moving from Chicago", kind: .people, personal: false), .init(fact: "Sees a heart doctor every March", kind: .about, personal: true)], keep: { _ in }).frame(width: 540, height: 600), look, "\(dir)/25-offer-\(t).png")
        }
    }
    private static func shot<V: View>(_ v: V, _ look: NSAppearance.Name, _ path: String) {
        let back = look == .aqua ? NSColor(white: 0.86, alpha: 1) : NSColor(white: 0.08, alpha: 1)
        let h = NSHostingView(rootView: v.background(Color(nsColor: back)))
        let w = NSWindow(contentRect: .init(origin: .zero, size: h.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: look); w.contentView = h; h.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        guard let r = h.bitmapImageRepForCachingDisplay(in: h.bounds) else { return }
        h.cacheDisplay(in: h.bounds, to: r)
        try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
