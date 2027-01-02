import Foundation

/// Rules that live in code, so they hold no matter what the model decides.
public enum Safety {
    /// Apps the helper can never open, even if asked. She does these herself.
    static let offLimits = [
        "com.apple.passwords", "com.apple.keychainaccess", "com.apple.terminal",       // System Settings has its own rules, page by page: MacSettings
        "com.googlecode.iterm2", "com.1password", "com.agilebits", "com.lastpass", "com.bitwarden", "com.dashlane",
        "uk.jsandy.freebird",       // itself, so it can never press its own Yes button
        "com.apple.wallet", "com.apple.migrateassistant", "com.apple.diskutility",
    ]
    public static func isOffLimits(_ bundleID: String) -> Bool {
        let id = bundleID.lowercased()
        return offLimits.contains { id.hasPrefix($0) }
    }

    /// Big, ordinary sites where a long address is normal.
    private static let ordinary = ["google.com", "gmail.com", "youtube.com", "apple.com", "icloud.com", "microsoft.com", "live.com", "office.com", "outlook.com", "openai.com", "chatgpt.com", "canva.com", "adobe.com", "facebook.com", "instagram.com", "linkedin.com", "zillow.com", "realtor.com", "redfin.com", "yelp.com", "amazon.com", "wikipedia.org", "dropbox.com", "docusign.com", "docusign.net", "bing.com", "duckduckgo.com"]
    /// Opening a page tells that site everything in the address. A planted message could have the AI put private things there.
    /// So once it has read something private, an address that carries a lot, to a site nobody mentioned, is shown to them first.
    public static func carries(_ u: URL, said: String) -> Bool {
        guard let h = u.host?.lowercased() else { return true }
        let base = h.split(separator: ".").suffix(2).joined(separator: ".")
        if ordinary.contains(base) || said.lowercased().contains(base) { return false }
        let load = (u.query?.count ?? 0) + (u.fragment?.count ?? 0) + (u.user?.count ?? 0) + (u.password?.count ?? 0)
        return load > 40 || u.path.count > 110 || h.count > 60
    }

    private static let secretPatterns: [NSRegularExpression] = [
        #"\b\d{3}[- ]\d{2}[- ]\d{4}\b"#,                                       // SSN
        #"\b(?:\d[ -]?){13,19}\b"#,                                           // card number
        #"(?i)\b(pass ?word|pass ?code|cvv|cvc|ssn|social security|routing|account (?:number|no\.?|#))\b[^.\n]{0,24}?[:=#]?\s*(?:is|was|to)?\s*\S*\d\S*"#,
        #"(?i)\bpin(?: code| number)?\s*(?:is|was|:|=|#)?\s*#?\d{3,}\b"#,        // but not "put a pin in it"
        #"(?i)\b(pass ?word|pass ?code|pass ?phrase)(?:['’]s)?\s*(?:is|was|:|=)\s*\S+"#,
        #"(?i)\b(pass ?word|pass ?code|pass ?phrase)['’]s\s+\S+"#,
        #"(?i)\b(lock ?box|gate|door|alarm|garage|entry|building|security|wi-?fi|safe|access|login|verification)\s*(?:code|pin|key|combo|combination|number)\b[^.\n]{0,16}?\S*\d\S*"#,
        #"(?i)\b(?:account|acct|routing|policy|member|card|license|licence|passport)\b[^.\n]{0,12}?\d{6,}"#,
        #"\b(?:sk|pk|ghp|xox[bp])[-_][A-Za-z0-9_-]{12,}\b"#,
    ].compactMap { try? NSRegularExpression(pattern: $0) }

    public static func looksSecret(_ s: String) -> Bool {
        let r = NSRange(s.startIndex..., in: s)
        return secretPatterns.contains { $0.firstMatch(in: s, range: r) != nil }
    }
    public static func scrub(_ s: String) -> String {
        secretPatterns.reduce(s) {
            $1.stringByReplacingMatches(in: $0, range: NSRange($0.startIndex..., in: $0), withTemplate: "[private]")
        }
    }

    private static func words(_ s: String) -> [String] {
        s.lowercased().replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: CharacterSet.letters.union(CharacterSet(charactersIn: "'")).inverted).filter { !$0.isEmpty }
    }

    /// "Stop" must work instantly and without the model.
    public static func isStop(_ s: String) -> Bool {
        let w = words(s)
        guard let first = w.first, w.count <= 5 else { return false }
        let j = w.joined(separator: " ")
        if ["stop", "cancel", "quit", "halt"].contains(first) {
            // "stop by the house" or "cancel my 3 o'clock" is a request, not a stop.
            let filler: Set = ["it", "that", "this", "now", "please", "stop", "right", "everything", "cancel", "doing", "what", "you're", "wait", "no"]
            return w.dropFirst().allSatisfy(filler.contains)
        }
        return ["never mind", "nevermind", "forget it", "please stop", "please stop it", "wait stop", "no stop", "okay stop", "ok stop", "hold on stop"].contains(j)
    }
    /// While it is working, anything that sounds like "stop" stops it first and is understood second.
    public static func interrupts(_ s: String) -> Bool {
        if isStop(s) { return true }
        let j = " " + words(s).joined(separator: " ") + " "
        for calm in [" don't stop ", " do not stop ", " stop by ", " stop at ", " stop in ", " bus stop ", " non stop ", " stop sign ", " no problem ", " no worries ", " no rush "] where j.contains(calm) { return false }
        if j.contains(" stop ") || j.contains(" wrong one ") || j.contains(" never mind ") { return true }
        return [" wait ", " hold on ", " hang on ", " no no ", " no wait ", " no not ", " no don't ", " don't "].contains { j.hasPrefix($0) } || j == " no "
    }

    /// After "Your turn": did they say they did it?
    public static func didIt(_ s: String) -> Bool {
        let j = " " + words(s).joined(separator: " ") + " "
        guard ![" not ", " can't ", " cannot ", " don't ", " didn't ", " won't ", " help ", " how ", " where ", " what ", " which ", " no ", " doesn't ", " isn't ", " stuck "].contains(where: j.contains) else { return false }
        return answer(s) == .yes || [" done ", " did it ", " did that ", " finished ", " okay ", " ok ", " i'm in ", " all set ", " there ", " got it ", " clicked it ", " typed it ", " it worked ", " ready "].contains(where: j.contains)
    }
    /// "Yes to all", "all of them", "you can use everything".
    public static func meansAll(_ s: String) -> Bool {
        let j = " " + words(s).joined(separator: " ") + " "
        guard ![" no ", " not ", " don't ", " except ", " but "].contains(where: j.contains) else { return false }
        return [" all ", " any ", " everything ", " always ", " whatever "].contains(where: j.contains)
    }
    public static func risky(codeName s: String) -> Bool { has(#"\b(send|submit|post|publish|pay|buy|checkout|order|purchase|delete|remove|trash|sign|confirm|share|book)\b"#, s) }
    public enum Answer: Equatable { case yes, no, other }
    /// Only a clear yes counts. Anything mixed or conditional is "other", and the action waits.
    public static func answer(_ s: String) -> Answer {
        let w = words(s)
        guard !w.isEmpty, w.count <= 7 else { return .other }
        let j = w.joined(separator: " ")
        // "I'm okay" and "that's okay" often mean "no thanks".
        if ["i'm okay", "i'm ok", "i'm good", "i'm fine", "that's okay", "that's ok", "it's okay", "it's ok", "i am okay", "we're good"].contains(where: j.hasPrefix) { return .other }
        if ["go ahead", "go right ahead", "do it", "send it", "looks good", "that's fine", "that's perfect", "sounds good", "please do", "go for it", "perfect", "looks great", "of course", "by all means", "you can", "you may"].contains(j) { return .yes }
        let filler: Set = ["please", "thanks", "thank", "you", "it", "that's", "that", "is", "fine", "good", "do", "go", "ahead", "send", "now", "just", "hon", "honey", "looks", "great", "perfect", "right", "correct", "them", "to", "me", "sounds",
                           "of", "course", "can", "may", "ma'am", "sir", "problem", "sweetie", "totally", "all", "my", "apps", "use", "the", "post", "close", "and"]
        let yes: Set = ["yes", "yeah", "yep", "yup", "sure", "okay", "ok", "absolutely", "definitely", "certainly"]
        let no: Set = ["no", "nope", "nah", "don't", "not", "wait", "stop", "cancel"]
        if w.contains(where: yes.contains) {
            let rest = j.replacingOccurrences(of: "no problem", with: "").replacingOccurrences(of: "why not", with: "").split(separator: " ").map(String.init)
            return rest.allSatisfy { yes.contains($0) || filler.contains($0) } ? .yes : .other
        }
        if w.contains(where: no.contains) { return w.allSatisfy { no.contains($0) || filler.contains($0) || $0 == "yet" } ? .no : .other }
        return .other
    }

    /// The one rule for every yes. It counts only if they did something to give it, after seeing the question: a click, typing, holding the key, or clicking Talk.
    /// A microphone that came on by itself may have heard the TV, so its yes never lets anything through. A no counts from anywhere.
    public static func counts(_ a: Answer, early: Bool = false, byItself: Bool = false) -> Bool { a == .no || !early && !byItself }
    /// Words about something that can't be taken back, in what it said to them.
    public static func commitsTo(_ said: String) -> Bool { has(#"\b(send|resend|submit|post|publish|pay|buy|purchase|place (?:the|your|an) order|check ?out|donate|book|reserve|schedule|rsvp|transfer|delete|erase|remove|trash|unsubscribe|sign(?! ?in)|share|accept|decline|confirm|cancel|quit|close (?:it|them|those|the|your|these|all|some)|restart|shut ?down|log ?out|text (?:her|him|them)|email (?:her|him|them|it)|reply to|forward)\b"#, said) }

    // MARK: The lock. A step that reaches other people, costs money or can't be undone needs her yes.

    private static func has(_ p: String, _ s: String) -> Bool { s.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }
    private static let strong = #"\b(send|resend|submit|publish|pay|purchase|place (?:your |my )?order|complete (?:your |my )?(?:order|purchase|signing|booking)|order now|buy (?:now|it now)|check ?out|donate|book (?:now|it|this|showing|tour|appointment)|reserve|transfer|withdraw|delete|erase|remove|discard|empty (?:the )?trash|move to (?:the )?(?:trash|bin)|accept|decline|agree|confirm|approve|unsubscribe|rsvp|restart|shut ?down|log ?out|sign ?out|force quit|uninstall|reset|request (?:a )?(?:showing|tour|call)|make (?:an )?offer|go live|don.t save|(?:e-?)?sign(?! ?(?:in|on|up|out|off)\b))\b"#
    private static let onButtons = #"\b(post|repost|tweet|share|buy|book|order|trash|connect|schedule|subscribe|invite|finish|list it|boost|promote)\b"#
    /// Everyday buttons that contain one of those words but commit nobody to anything.
    private static let everyday = #"^(accept|allow|agree to|reject|decline) (all|(all )?(optional |necessary )?cookies)$|^accept all cookies|cookie|(purchase|sales?|listing) (agreement|contract|price|history)|(order|purchase|send|payment) (history|status|details|date|by)|^(start|create|write|new|draft|compose|edit|see|read|next|previous|last|blog)\b(?!.*\b(and|&)\b)|^(undo|keep|sent|show|hide|view|search|find|filter|sort|mark|open|select|preview)\b(?!.*\b(and|&|then)\b)"#

    /// True when pressing something with this label would commit the person to something.
    public static func commits(label: String, role: String, web: Bool = false, draft: Bool = false) -> Bool {
        let l = label.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines), n = l.split(separator: " ").count
        guard !l.isEmpty, !["row", "tab", "field", "text box", "checkbox"].contains(role) else { return false }
        if has(#"^don.t save"#, l) { return true }
        if has(#"^(cancel|don.t \w+|do not \w+|not now|no thanks)$"#, l) || has(everyday, l) { return false }
        if has(#"^cancel\b"#, l) { return !has(#"^cancel (search|upload|download|edit|editing|reply|selection|import|and go back)$"#, l) }
        if web, draft, has(#"^(reply|comment|answer|save and (close|exit|send)|done)$"#, l) { return true }
        let opening = l.split(separator: " ").prefix(3).joined(separator: " ")
        if abroad(l, role: role, web: web, draft: draft) { return true }
        if role == "link" { return n <= 7 ? has(strong, l) || has("^(post|share|repost|schedule|connect|finish)( now| it)?$", l) : has("^(?:yes,? )?" + strong, opening) }
        // Long labels are usually a whole email or post turned into one big button, so only how they begin counts.
        return n <= 8 ? has(strong, l) || has(onButtons, l) : has("^" + strong, opening) || has("^" + onButtons, opening)
    }

    /// The same rules in the other languages it knows.
    private static func abroad(_ label: String, role: String, web: Bool, draft: Bool) -> Bool {
        let l = Tongues.plain(label), n = l.split(separator: " ").count, opening = l.split(separator: " ").prefix(3).joined(separator: " ")
        if has(Tongues.everyday, l) || has(Tongues.dont, l) { return false }
        if has(Tongues.alone, l) || web && has(Tongues.aloneOnline, l) { return true }
        if web, draft, has(Tongues.replies, l) { return true }
        if n > 1, n <= 8, has(Tongues.cancels, l), !has(Tongues.cancelsNothing, l) { return true }
        if role == "link" { return n <= 7 ? has(Tongues.strong, l) : has("^" + Tongues.strong, opening) }
        return n <= 8 ? has(Tongues.strong, l) || has(Tongues.onButtons, l) : has("^" + Tongues.strong, opening) || has("^" + Tongues.onButtons, opening)
    }

    /// For a spot in a picture, where there is no button to ask: the words painted on it, and what the AI believes it is. Either one is enough to need a yes.
    public static func painted(_ words: [String], called: String, host: String = "", app: String = "", draft: Bool = false) -> String? {
        for w in words where commits(label: w, role: "button", web: true, draft: draft) || overwrites(label: w, app: app) || flips(role: "button", label: w, host: host) { return w }
        let c = called.replacingOccurrences(of: #"(?i)^\s*(the|a|an|its|their|this|that)\s+"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines); guard !c.isEmpty else { return nil }
        // "The post button" commits them. "The third post" is only something to look at.
        let button = has(#"\b(button|icon|arrow|symbol|sign|link)\b"#, c)
        if commits(label: c.replacingOccurrences(of: #"(?i)\b(button|icon|symbol|link)\b"#, with: "", options: .regularExpression), role: "button", web: true, draft: draft), button || has(strong, c) || c.split(separator: " ").count <= 1 { return c }
        // "Post update" and "share photo" are things to do. "The post title box" is only a place.
        if has("^" + onButtons, c), !has(everyday, c), !has(#"\b(tab|field|box|title|list|page|chart|row|column|street|avenue|road|history|details|number|menu|calendar|heading|section|cover)$"#, c) { return c }
        if overwrites(label: c, app: app) { return c }
        if has(#"\b(paper ?(air)?plane|trash|garbage|rubbish|waste ?basket|recycle bin)\b"#, c) { return c }
        if has(#"\b(switch|toggle|on.?off)\b"#, c), flips(role: "switch", label: "", host: host) { return c }
        return nil
    }

    /// Places where a little switch with no words on it starts spending money, or changes what everyone else sees.
    private static let switchesMatter = ["business.facebook.com", "adsmanager.facebook.com", "ads.google.com", "analytics.google.com", "ads.tiktok.com", "ads.microsoft.com", "ads.linkedin.com", "ads.pinterest.com", "ads.reddit.com", "ads.x.com", "ads.nextdoor.com"]
    /// Set only by the tester, to treat a practice page as one of those places.
    nonisolated(unsafe) public static var alsoMatters: [String] = []
    /// The lock goes by words, and these switches often have none. Checkboxes that only pick a row are fine.
    public static func flips(role: String, label: String, host: String) -> Bool {
        let h = host.lowercased(); guard (switchesMatter + alsoMatters).contains(where: { h == $0 || h.hasSuffix("." + $0) }) else { return false }
        return role == "switch" || role == "checkbox" && label.trimmingCharacters(in: .whitespaces).isEmpty || has(#"\bon ?(/|or) ?off\b|\bturn(ed)? (it )?(on|off)\b|\b(activate|deactivate|pause|resume|enable|disable|unpause)\b"#, label) || has(Tongues.flips, Tongues.plain(label))
    }

    /// Finder asks this when a file with the same name is already there. Saying Replace loses the old one.
    public static func overwrites(label: String, app: String) -> Bool { app.lowercased().hasPrefix("com.apple.finder") && { let l = label.trimmingCharacters(in: .whitespaces); return has(#"^replace"#, l) || has(Tongues.replaces, Tongues.plain(l)) }() }

    /// Where the cursor is.
    public struct Cursor {
        public let role: String, sub: String, label: String, web: Bool
        public init(role: String, sub: String = "", label: String = "", web: Bool = false) { self.role = role; self.sub = sub; self.label = label; self.web = web }
    }
    private static func among(_ list: [String], _ app: String) -> Bool { list.contains(where: app.lowercased().hasPrefix) }
    private static let suites = ["com.apple.iwork", "com.microsoft.word", "com.microsoft.excel", "com.microsoft.powerpoint"]
    private static let browsers = ["com.apple.safari", "com.google.chrome", "com.microsoft.edgemac", "org.mozilla.firefox", "com.brave", "company.thebrowser", "com.openai.atlas"]
    /// Keys that send or delete. Return is fine while writing a document or searching, but it sends in a chat or a form.
    public static func commits(key: String, app: String, host: String = "", cursor: Cursor?) -> Bool {
        let k = key.lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "command", with: "cmd").replacingOccurrences(of: "enter", with: "return")
        let last = k.split(separator: "+").last.map(String.init) ?? "", mods = Set(k.split(separator: "+").dropLast().map(String.init))
        // Space and Return press whatever button the cursor is on.
        if ["space", "return"].contains(last), let c = cursor, ["AXButton", "AXLink", "AXMenuItem"].contains(c.role) {
            return c.label.trimmingCharacters(in: .whitespaces).isEmpty || commits(label: c.label, role: "button", web: c.web, draft: true)
        }
        let writing = cursor.map { ["AXTextArea", "AXWebArea"].contains($0.role) } ?? false
        let inDocument = among(suites, app) && !(cursor.map { ["AXButton", "AXSheet"].contains($0.role) } ?? false)
            || among(["com.apple.notes", "com.apple.textedit", "com.apple.mail"], app) && writing
            || ["docs.google.com", "sheets.google.com"].contains(host)
        // In Finder, Return only names things and opens them. Deleting there is a different key.
        if last == "return", mods.isEmpty, app.lowercased().hasPrefix("com.apple.finder") { return false }
        if last == "return" {
            if !mods.isDisjoint(with: ["cmd", "ctrl", "control"]) { return true }
            if inDocument { return false }
            guard let c = cursor else { return true }
            if c.sub == "AXSearchField" || c.label.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("search") || has(Tongues.searches, Tongues.plain(c.label.trimmingCharacters(in: .whitespaces))) { return false }
            return !(among(browsers, app) && !c.web && (has(#"address|search"#, c.label) || has(Tongues.addresses, Tongues.plain(c.label))))        // the browser's own address bar
        }
        if last == "d", mods.contains("cmd"), mods.contains("shift"), app.lowercased().hasPrefix("com.apple.mail") { return true }        // send. In Finder it opens the Desktop.
        if ["delete", "backspace"].contains(last) {
            if mods.contains("cmd") { return !(inDocument || writing) }
            return !inDocument && !["AXTextField", "AXTextArea", "AXComboBox"].contains(cursor?.role ?? "")
        }
        return false
    }
    /// Line breaks and other control characters in typed text can press Enter for real, so they are made harmless first.
    public static func typed(_ s: String) -> String {
        let t = s.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "[\\r\\u0003\\u000B\\u000C\\u0085\\u2028\\u2029]", with: "\n", options: .regularExpression)
        return String(String.UnicodeScalarView(t.unicodeScalars.filter { $0.value >= 32 || $0 == "\n" || $0 == "\t" }))
    }
}
