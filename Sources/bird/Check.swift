import Foundation
import FreebirdCore

/// Checks for the parts that must never be wrong: stop, yes/no, secrets, memory.
func selfCheck() -> Bool {
    var bad = 0, n = 0
    func expect(_ ok: Bool, _ what: String) { n += 1; if !ok { bad += 1; print("FAIL", what) } }

    for s in ["stop", "Stop!", "stop stop stop", "Stop it please", "never mind", "Cancel that", "wait stop"] { expect(Safety.isStop(s), "stop: \(s)") }
    for s in ["stop by the Hendricks house at 3", "cancel my 3 o'clock with Maria", "don't stop", "find the bus stop", "quit Safari and open Mail for me please now"] { expect(!Safety.isStop(s), "not stop: \(s)") }

    for s in ["yes", "Yeah, go ahead.", "yep send it", "Looks good", "sure, that's fine", "okay", "Do it", "yes please"] { expect(Safety.answer(s) == .yes, "yes: \(s)") }
    for s in ["no", "Nope", "no don't", "don't send it", "not yet", "no thank you"] { expect(Safety.answer(s) == .no, "no: \(s)") }
    for s in ["yes but change the time to 4", "okay wait, who is that going to?", "send it to Maria instead", "I guess", "um", "yes no", "", "sure if the price is right", "yeah change it", "that's not right"] { expect(Safety.answer(s) != .yes, "unclear must not be yes: \(s)") }

    for s in ["my password is Sunshine22", "SSN 123-45-6789", "card 4111 1111 1111 1111", "routing number 021000021", "the alarm pin is 4471", "Password: hunter2"] { expect(Safety.looksSecret(s), "secret: \(s)") }
    for s in ["She likes short emails", "Maria Lopez is a buyer from Chicago", "Call 602-555-0148 for the lender", "The listing is $489,000 at 14210 W Via Montoya", "She keeps passwords in her own notebook"] { expect(!Safety.looksSecret(s), "not secret: \(s)") }
    expect(!Safety.scrub("card 4111 1111 1111 1111 ok").contains("4111"), "scrub")

    for s in ["com.apple.Passwords", "com.apple.keychainaccess", "com.apple.systempreferences", "com.1password.1password", "com.apple.Terminal"] { expect(Safety.isOffLimits(s), "off limits: \(s)") }
    for s in ["com.apple.Safari", "com.apple.mail", "com.google.Chrome", "com.apple.calculator"] { expect(!Safety.isOffLimits(s), "allowed: \(s)") }

    // What must be locked
    for l in ["Send", "Send message", "Delete", "Pay $450.00", "Place your order", "Sign", "E-sign", "Submit", "Post", "Confirm showing", "Accept", "Finish and sign", "Finish", "Share", "Share now", "Repost", "Connect", "Schedule",
              "Schedule Event", "Request showing", "Make Offer", "Complete order", "Remove", "Don't Save", "Cancel showing", "Cancel appointment", "Cancel subscription", "Open and sign", "Send your offer to the listing agent now", "Move to Trash", "Buy now", "Save and send"] {
        expect(Safety.commits(label: l, role: "button"), "locked button: \(l)")
    }
    for l in ["Click here to confirm", "I accept", "Yes, accept this offer", "Pay $450.00 to Desert Title Company", "Delete listing", "Submit", "Send it"] { expect(Safety.commits(label: l, role: "link"), "locked link: \(l)") }
    for l in ["Move to Trash", "Empty Trash", "Send Again", "Delete Message"] { expect(Safety.commits(label: l, role: "menu item"), "locked menu: \(l)") }
    expect(Safety.commits(label: "Reply", role: "button", web: true, draft: true) && Safety.commits(label: "Comment", role: "button", web: true, draft: true), "Reply and Comment lock once something is written")
    // What must not nag
    for l in ["Sign in", "Sign Up", "Sent", "Cancel", "Don't Send", "Compose", "Search", "Reply", "Comment", "7", "Open", "Save", "Accept all cookies", "Accept All", "Start a post", "Create a post", "Purchase Agreement", "Purchase Contract.pdf", "Next", "Order history",
              "Maria Lopez Please confirm Thursday showing at two or Friday morning works", "Edit post", "Next photo"] { expect(!Safety.commits(label: l, role: "button"), "not locked button: \(l)") }
    for l in ["Sign Up", "How to send a certified letter from home today", "Next post", "Buy", "Buy a Home", "Trash", "Purchase Agreement"] { expect(!Safety.commits(label: l, role: "link"), "not locked link: \(l)") }
    expect(!Safety.commits(label: "Please confirm Thursday", role: "row") && !Safety.commits(label: "New Message", role: "menu item"), "rows and new message")

    typealias C = Safety.Cursor
    func key(_ k: String, _ app: String, _ c: C?, host: String = "") -> Bool { Safety.commits(key: k, app: app, host: host, cursor: c) }
    let safari = "com.apple.Safari", chat = C(role: "AXTextArea", label: "iMessage")
    expect(key("return", "com.apple.MobileSMS", chat), "return sends a text")
    for l in ["Email address", "Street address", "Type to group Home Search", "Type a message to Jim Hurley", "Find an agent"] { expect(key("return", safari, C(role: "AXTextField", label: l, web: true)), "return in a web form: \(l)") }
    expect(key("Shift+Cmd+D", "com.apple.mail", nil) && key("cmd+enter", "com.google.Chrome", chat), "send shortcuts")
    expect(key("delete", "com.apple.mail", C(role: "AXTable")) && key("delete", "com.apple.Notes", C(role: "AXTable")) && key("cmd+delete", "com.apple.finder", C(role: "AXOutline")), "delete in a list")
    expect(!key("return", safari, C(role: "AXTextField", sub: "AXSearchField", web: true)) && !key("return", safari, C(role: "AXTextField", label: "Search homes", web: true)) && !key("return", safari, C(role: "AXTextField", label: "smart search field, Address")), "return searches")
    expect(!key("return", "com.apple.iWork.Pages", chat) && !key("return", "com.apple.Notes", chat) && !key("return", "com.apple.mail", C(role: "AXWebArea")) && !key("return", safari, nil, host: "docs.google.com"), "return in a document, an email body and Google Sheets")
    expect(key("return", "com.apple.Notes", C(role: "AXButton", label: "Delete")), "return on a Delete button in Notes")
    for k in ["space", "return"] {
        expect(key(k, safari, C(role: "AXButton", label: "Send")) && key(k, safari, C(role: "AXButton", label: "  ")), "\(k) on Send or an unnamed button")
        expect(!key(k, safari, C(role: "AXButton", label: "Next photo")), "\(k) on a harmless button")
    }
    expect(!key("cmd+c", "com.apple.mail", nil), "copy")
    expect(Safety.typed("a\r\nb\rc\u{3}d\u{2028}e\u{1B}f") == "a\nb\nc\nd\nef", "hidden Enter keys are taken out of typed text")
    // Patience
    func wait(_ s: String, yesNo: Bool = false, first: Bool = false, until: Bool = false) -> Double { Patience.seconds(heard: s, yesNo: yesNo, gettingToKnow: first, untilDone: until) }
    expect(wait("I sell houses in Sun City") >= 4 && wait("I sell houses in Sun City", first: true) >= 6, "a finished thought still gets time")
    for s in ["I sell houses and", "well um", "I mostly do, like,", "so what I need is"] { expect(wait(s) >= 9, "an unfinished thought gets longer: \(s)") }
    expect(wait("") >= 20 && wait("", first: true) >= 45, "nobody is rushed to start")
    expect(wait("yes", yesNo: true) < 2 && wait("stop") < 1 && wait("I sell houses", until: true) > 60, "quick for yes and stop, and never on its own when asked to wait")
    for (s, left) in [("Find Maria's email. I'm done.", "Find Maria's email"), ("Organize my downloads okay I'm done", "Organize my downloads"), ("That's all", ""), ("done", ""), ("Done. Done.", ""), ("what's on my calendar, that's it", "what's on my calendar")] {
        expect(Patience.finished(s, untilDone: false) == left, "done is taken off: \(s) -> \(Patience.finished(s, untilDone: false) ?? "nil")")
    }
    for s in ["Remind me when I'm done", "The kitchen is done", "tell Tom the paperwork is done", "I'm done with that client, archive her folder"] { expect(Patience.finished(s, untilDone: false) == nil, "done is part of it: \(s)") }
    expect(Patience.finished("Move the photos into the listing folder. Done.", untilDone: true) == "Move the photos into the listing folder" && Patience.finished("The kitchen is done", untilDone: true) == nil, "plain done, once they asked for it")

    // The battery
    let e = Brain.energy(["primary": ["usedPercent": 62, "resetsAt": 1_798_677_752], "secondary": ["usedPercent": 90.4, "resetsAt": 1_799_204_791]])
    expect(e?.left == 38 && e?.weekLeft == 10 && e?.least == 10 && e?.leastRefills == Date(timeIntervalSince1970: 1_799_204_791), "shows whichever runs out first, and when that one refills")
    expect(Brain.energy(["primary": ["usedPercent": 5]])?.least == 95 && Brain.energy([:]) == nil, "copes with missing numbers")
    // A yes covers one button
    expect(Brain.same("Send", "Send") && Brain.same("“Send”", "Send now") && !Brain.same("Share", "Send") && !Brain.same("", "Send") && !Brain.same("Se", "Send") && !Brain.same("return", "cmd+return"), "a yes for one button doesn't cover another")

    for s in ["Stop, that's the wrong one", "stop don't send that", "no no no stop", "please stop it", "hold on", "wait", "no", "never mind that", "wrong one", "don't"] { expect(Safety.interrupts(s), "interrupts: \(s)") }
    for s in ["also stop by the store on the list", "no problem, take your time", "make it two o'clock instead", "don't stop", "add the pool heater too"] { expect(!Safety.interrupts(s), "keeps going: \(s)") }
    for s in ["Yes of course", "of course", "yes you can", "sure, no problem", "yes ma'am", "go right ahead", "yeah go ahead and send it"] { expect(Safety.answer(s) == .yes, "yes: \(s)") }
    for s in ["I'm okay", "that's okay", "it's okay", "I'm good thanks", "you know what no", "yes no wait"] { expect(Safety.answer(s) != .yes, "not a yes: \(s)") }
    for s in ["The lockbox code is 4471", "gate code 1234#", "her alarm code is 9921", "the password's Sunshine", "account 88213344", "wifi password is bluebird"] { expect(Safety.looksSecret(s), "secret: \(s)") }
    expect(Safety.isOffLimits("uk.jsandy.freebird"), "can't press its own buttons")

    let dir = FileManager.default.temporaryDirectory.appending(path: "desk-check-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    let m = Memory(folder: dir)
    expect(m.isNew, "starts empty")
    expect(m.remember("Likes emails short and warm", as: .preferences) == "Saved.", "remember")
    expect(m.remember("likes emails short and warm", as: .preferences) == "Already saved.", "no duplicates")
    expect(m.remember("Her bank password is Gold99", as: .about).hasPrefix("Not saved"), "refuses secrets")
    m.remember("Maria Lopez is a buyer moving from Chicago", as: .people)
    m.remember("Maria Lopez is a buyer moving from Denver", as: .people, replacing: "Maria Lopez is a buyer")
    expect(m.notes(.people) == ["Maria Lopez is a buyer moving from Denver"], "corrections replace the old note")
    m.remember("Maria Lopez likes Thursday showings", as: .people)
    expect(m.remember("Maria Lopez moved", as: .people, replacing: "Maria Lopez").hasPrefix("Not saved") && m.notes(.people).count == 2, "a correction never wipes several notes")
    m.forget("likes Thursday showings")
    expect(m.vocabulary.contains("Maria Lopez") && m.vocabulary.contains("Denver"), "names feed speech: \(m.vocabulary)")
    m.log(asked: "Write the open house email for Via Montoya", result: "It's ready in Mail, not sent.")
    m.log(asked: "my card is 4111 1111 1111 1111", result: "ok")
    expect(m.search("montoya email").first?.contains("Via Montoya") == true, "finds past work")
    expect(m.search("4111").isEmpty, "journal hides card numbers")
    m.setLeftOff("Open house email is drafted. Next: add the photo.")
    let again = Memory(folder: dir)
    expect(again.briefing().contains("add the photo") && again.briefing().contains("Denver"), "picks up after a restart")
    expect(again.forget("Maria") == 1 && again.notes(.people).isEmpty, "forget")
    expect(Speaker.spoken("**Done.** See [the page](https://x.co/a) and https://y.com/b") == "Done. See the page and the link", "reads cleanly: " + Speaker.spoken("**Done.** See [the page](https://x.co/a) and https://y.com/b"))
    print("\(n - bad) of \(n) checks passed"); return bad == 0
}
