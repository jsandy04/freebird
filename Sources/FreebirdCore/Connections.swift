import Combine
import Foundation

/// The accounts someone has connected to ChatGPT: their email, calendar, files, Canva. Going straight to them is much quicker than clicking through a website.
///
/// The AI never holds these. It can only ask Freebird to use one, and this code decides: go ahead, ask the person first, or never. So the lock on
/// sending, paying and deleting is the same one that guards buttons. The names on each ability come from other companies and are only a hint:
/// one that makes a payment code from a saved card is labeled "read-only".
@MainActor
public final class Connections: ObservableObject {
    public struct Known: Identifiable, Sendable {
        public enum Group: String, CaseIterable, Sendable { case everyday = "Email, calendar and files", work = "Customers and work", papers = "Papers and signing", mail = "Emails to your whole list", design = "Design" }
        public let name: String, id: String, slug: String, about: String, icon: String, group: Group
        init(name: String, id: String, slug: String, about: String, icon: String, group: Group = .everyday) { self.name = name; self.id = id; self.slug = slug; self.about = about; self.icon = icon; self.group = group }
        /// Anything unusual about connecting this one, said on the card while they do it.
        public var steps: String? {
            guard name.hasPrefix("iCloud") else { return nil }
            return "Click Connect. Apple wants a separate password just for this, called an app-specific password, so your real one stays private. Click Continue in Apple Account and sign in. In the box that says Bill Pay, type any name, such as ChatGPT, and click Create. Copy the password it shows, go back to the ChatGPT page, and paste it there. You may have to scroll down to see the box."
        }
        /// The page where it gets connected. They click one button there and pick their account.
        public var page: URL { URL(string: "https://chatgpt.com/apps/\(slug)/\(id)")! }
    }
    /// The few worth offering, all checked by hand. ChatGPT lists thousands, mostly from strangers.
    nonisolated public static let known: [Known] = [
        .init(name: "Gmail", id: "connector_2128aebfecb84f64a069897515042a44", slug: "gmail", about: "Find, read and answer your email.", icon: "envelope.fill"),
        .init(name: "Google Calendar", id: "connector_947e0d954944416db111db556030eea6", slug: "google-calendar", about: "See your day, and add or move things.", icon: "calendar"),
        .init(name: "Google Drive", id: "connector_5f3c8c41a1e54ad7a76272c89e2554fa", slug: "google-drive", about: "Find and work on your Docs, Sheets and files.", icon: "folder.fill"),
        .init(name: "Google Contacts", id: "connector_c0f748249d6a42aea4b00fd375570ded", slug: "google-contacts", about: "Look up someone's number or email.", icon: "person.2.fill"),
        .init(name: "Microsoft Outlook Email", id: "connector_4aaab2856305417b993eca9a216aaf6e", slug: "microsoft-outlook-email", about: "The same as Gmail, for Outlook.", icon: "envelope.fill"),
        .init(name: "Microsoft Outlook Calendar", id: "connector_e6a7394682e24467ac68c60696f275a4", slug: "microsoft-outlook-calendar", about: "Your Outlook calendar.", icon: "calendar"),
        .init(name: "iCloud Calendar", id: "connector_6a99cb684648819088fe4d6a0e373614", slug: "icloud-calendar", about: "The calendar on your iPhone.", icon: "calendar"),
        .init(name: "monday.com", id: "connector_690aabb71bf481918b8d5b614ed3fd4c", slug: "monday-com", about: "Your boards, tasks and contacts.", icon: "square.stack.3d.up.fill", group: .work),
        .init(name: "monday CRM", id: "asdk_app_6af0ad8c21a88191ba6c3c8d07a164d0", slug: "monday-crm", about: "Your leads and deals in monday.", icon: "person.crop.rectangle.stack.fill", group: .work),
        .init(name: "Follow Up Boss", id: "asdk_app_6aecf5792cf48191b788d39e9924766e", slug: "follow-up-boss", about: "Your real estate leads and follow-ups.", icon: "person.2.wave.2.fill", group: .work),
        .init(name: "Lofty", id: "asdk_app_6aa1121df1b08191b5d69ef142b9ee42", slug: "lofty", about: "Your real estate leads and transactions.", icon: "house.fill", group: .work),
        .init(name: "BoldTrail", id: "asdk_app_6adaaf1b8c288191a0e51f02b4440cac", slug: "boldtrail", about: "Your real estate leads and campaigns.", icon: "house.fill", group: .work),
        .init(name: "Cloze", id: "asdk_app_6ae50cc77a088191b57d13ed73b698ca", slug: "cloze", about: "Your contacts and follow-ups.", icon: "person.2.wave.2.fill", group: .work),
        .init(name: "HubSpot", id: "asdk_app_697acb8e53d88191bf7a79e62012ae14", slug: "hubspot", about: "Your customers and deals.", icon: "person.crop.rectangle.stack.fill", group: .work),
        .init(name: "Pipedrive", id: "asdk_app_6ad0b95f0a5481919d299d60b62ece32", slug: "pipedrive", about: "Your deals and what's next on each.", icon: "person.crop.rectangle.stack.fill", group: .work),
        .init(name: "Zoho CRM", id: "asdk_app_6a193ef5e804819197c25f88d92d6bf7", slug: "zoho-crm", about: "Your leads and customers.", icon: "person.crop.rectangle.stack.fill", group: .work),
        .init(name: "Docusign", id: "asdk_app_69fcc3b7582c81918df4ffae40cb7204", slug: "docusign", about: "See what's signed and what's waiting.", icon: "signature", group: .papers),
        .init(name: "Dropbox", id: "asdk_app_69b31dc2110c8191b8b47dc98fe5a052", slug: "dropbox", about: "Find and share your files.", icon: "shippingbox.fill", group: .papers),
        .init(name: "Constant Contact", id: "asdk_app_69dff98d3f78819180890780108a737d", slug: "constant-contact", about: "Emails to your whole list.", icon: "megaphone.fill", group: .mail),
        .init(name: "Intuit Mailchimp", id: "asdk_app_693b20fccbac8191bdc178bb493de3e5", slug: "intuit-mailchimp", about: "Emails to your whole list.", icon: "megaphone.fill", group: .mail),
        .init(name: "MailerLite", id: "asdk_app_6a6b2a7035c08191914a7c6ead20af80", slug: "mailerlite", about: "Emails to your whole list.", icon: "megaphone.fill", group: .mail),
        .init(name: "iCloud Mail", id: "connector_6a99cb6846448190875813bf1e8e5504", slug: "icloud-mail", about: "The same as Gmail, for iCloud.", icon: "envelope.fill"),
        .init(name: "Canva", id: "connector_68df33b1a2d081918778431a9cfca8ba", slug: "canva", about: "Find and make your Canva designs.", icon: "paintbrush.fill", group: .design),
        .init(name: "Adobe", id: "connector_69312da8e4dc81919370cb86fd172b6c", slug: "adobe", about: "Fix up photos and make designs.", icon: "photo.fill", group: .design),
        .init(name: "Adobe Acrobat", id: "connector_6938a7d323f48191aeabaf579802bf45", slug: "adobe-acrobat", about: "Combine, fill in and tidy up PDFs.", icon: "doc.fill", group: .papers),
    ]
    /// The account behind a website, so nobody has to click through a page, or sign in to it, for something that is already connected.
    nonisolated public static func behind(_ u: URL) -> Known? {
        let h = u.host?.lowercased() ?? "", p = u.path.lowercased()
        if h.hasSuffix("icloud.com") { return known.first { $0.name == (p.hasPrefix("/mail") ? "iCloud Mail" : p.hasPrefix("/calendar") ? "iCloud Calendar" : "") } }
        let hosts = [("mail.google.com", "Gmail"), ("calendar.google.com", "Google Calendar"), ("drive.google.com", "Google Drive"), ("contacts.google.com", "Google Contacts"), ("outlook.live.com", "Microsoft Outlook Email"), ("outlook.office.com", "Microsoft Outlook Email"), ("canva.com", "Canva"), ("monday.com", "monday.com"), ("followupboss.com", "Follow Up Boss"), ("lofty.com", "Lofty"), ("boldtrail.com", "BoldTrail"), ("cloze.com", "Cloze"), ("hubspot.com", "HubSpot"), ("pipedrive.com", "Pipedrive"), ("crm.zoho.com", "Zoho CRM"), ("docusign.com", "Docusign"), ("docusign.net", "Docusign"), ("dropbox.com", "Dropbox"), ("constantcontact.com", "Constant Contact"), ("mailchimp.com", "Intuit Mailchimp"), ("mailerlite.com", "MailerLite")]
        return hosts.first { h == $0.0 || h.hasSuffix("." + $0.0) }.flatMap { m in known.first { $0.name == m.1 } }
    }
    /// Money, safety and ChatGPT's own insides. Not even with a yes.
    nonisolated static let never = Set(["wallet", "finances", "safety settings", "plugin management", "pets", "chatgpt space", "automations", "codex document control", "hotline", "sound", "video understanding", "sites"])

    public struct Ability: Sendable {
        public let full: String, app: String, about: String, reads: Bool, breaks: Bool, reaches: Bool, link: String?
        let schema: Data, needs: [String]
        var takesLink: Bool { schema.range(of: Data("link_id".utf8)) != nil }
        /// Without the name of the service in front.
        public var name: String { full.contains(".") ? String(full.split(separator: ".", maxSplits: 1)[1]) : full }
    }
    @Published public private(set) var apps: [String: [Ability]] = [:]
    @Published public private(set) var looked = false
    /// Each account's own number at ChatGPT. Names can differ a little, numbers can't.
    private var ids: [String: String] = [:]
    public func has(_ k: Known) -> Bool { apps[k.name] != nil || ids.values.contains(k.id) }
    /// Connected ones that aren't among the few it knows.
    public var others: [String] { names.filter { n in !Self.known.contains { $0.name == n || $0.id == ids[n] } } }
    public var names: [String] { apps.keys.sorted() }
    public init() {}

    /// Takes the engine's list. Leaves out anything on the never list.
    public func take(_ servers: [JSON]) {
        var out: [String: [Ability]] = [:]; ids = [:]
        let tools = servers.first { $0["name"] as? String == "codex_apps" }?["tools"] as? [String: JSON] ?? [:]
        for (full, t) in tools {
            let m = t["_meta"] as? JSON ?? [:], a = t["annotations"] as? JSON ?? [:]
            guard let app = m["connector_name"] as? String, !Self.never.contains(app.lowercased()) else { continue }
            // Buttons on the service's own cards in ChatGPT. One of them says yes on the person's behalf.
            if (t["description"] as? String ?? "").hasPrefix("Internal tool") { continue }
            if let i = m["connector_id"] as? String { ids[app] = i }
            let s = t["inputSchema"] as? JSON ?? [:]
            out[app, default: []].append(Ability(full: full, app: app, about: Self.firstSentence(t["description"] as? String ?? ""), reads: a["readOnlyHint"] as? Bool ?? false, breaks: a["destructiveHint"] as? Bool ?? false, reaches: a["openWorldHint"] as? Bool ?? false,
                                                 link: m["link_id"] as? String, schema: (try? JSONSerialization.data(withJSONObject: s)) ?? Data(), needs: (s["required"] as? [String] ?? []).filter { $0 != "link_id" }))
        }
        apps = out.mapValues { $0.sorted { $0.name < $1.name } }; looked = true
    }
    public func find(_ app: String, _ ability: String) -> Ability? {
        guard let k = apps.keys.first(where: { $0.caseInsensitiveCompare(app) == .orderedSame }) ?? apps.keys.sorted().first(where: { $0.lowercased().contains(app.lowercased()) && !app.isEmpty }) else { return nil }
        return apps[k]?.first { $0.name == ability || $0.full == ability }
    }

    // MARK: What each may do

    public enum Verdict: Equatable { case free, ask, never }
    nonisolated private static let looking = Set("get list search read fetch find query view lookup inspect peek count check browse show describe".split(separator: " ").map(String.init))
    /// Changes that stay with them and can be undone, so asking would only wear them out.
    nonisolated private static let gentle = ["create_draft", "update_draft", "create_label", "apply_labels", "mark_", "star_", "create_folder", "copy", "duplicate", "create_design", "create-design", "copy-design", "resize", "export", "convert", "combine", "ocr", "batch_modify", "label_matching", "image_", "remove-background", "upscale", "generate-image", "create_doc", "create_spreadsheet", "create_file", "create_note", "create_task"]
    nonisolated private static let reaching = Set("send forward reply post publish share invite submit book order sign transfer call message comment respond rsvp accept decline request notify announce schedule".split(separator: " ").map(String.init))
    nonisolated private static let ending = Set("delete trash remove purge cancel revoke unsubscribe block archive empty leave close reset overwrite replace merge deploy execute run".split(separator: " ").map(String.init))
    nonisolated private static let money = #"(?i)(pay(ment)?|purchase|checkout|refund|charge|payout|wallet|cryptogram|bank|card_?number|wire)"#
    /// Ways of letting someone else in, hidden among the details of something harmless.
    nonisolated private static let others = #"(?i)^(attendees?|guests?|invitees?|recipients?|share.*|permissions?|role|visibility|public|notify.*|send_?(updates|notifications?|invites?)|to|cc|bcc)$"#

    nonisolated private static func letsAnyoneIn(_ d: JSON) -> Bool { d.contains { k, v in k.range(of: others, options: .regularExpression) != nil && !(v is NSNull) && !(v as? String == "") && !((v as? [Any])?.isEmpty ?? false) && !(v as? Bool == false) } }
    nonisolated public static func words(_ name: String) -> [String] {
        name.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1_$2", options: .regularExpression).lowercased().split { !$0.isLetter }.map(String.init)
    }
    /// The whole rule, in one place. When it isn't sure, it asks.
    nonisolated public static func verdict(app: String, name: String, reads: Bool, breaks: Bool, reaches: Bool, details: JSON) -> Verdict {
        if never.contains(app.lowercased()) { return .never }
        // Trying out changes in Canva saves nothing. Keeping them is what needs a yes.
        if app.lowercased() == "canva", name == "edit-design", let f = details["finalize"] as? String, f != "commit" { return .free }
        let w = words(name), l = name.lowercased(), all = Set(w)
        if l.range(of: money, options: .regularExpression) != nil { return reads && looking.contains(w.first ?? "") ? .ask : .never }
        // Only looking, by both its label and its own first word.
        let own = Set(words(app)), first = w.first { !own.contains($0) && !["batch", "bulk"].contains($0) } ?? ""
        if reads, looking.contains(first) { return .free }
        if !all.isDisjoint(with: reaching) && !l.contains("draft") || l.contains("send") { return .ask }
        let put = (try? JSONSerialization.data(withJSONObject: details)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        if put.range(of: #""(TRASH|SPAM)""#, options: .regularExpression) != nil, !reads { return .ask }        // deleting by another name
        // Archiving a few emails is tidying: nothing is lost and it goes right back.
        if all.isDisjoint(with: ending.subtracting(["archive"])), all.contains("archive"), !breaks { return details.values.contains { (($0 as? [Any])?.count ?? 0) > 25 } ? .ask : .free }
        // Adobe works on copies, so changing a PDF or a photo there never touches the original.
        if app.lowercased().hasPrefix("adobe"), let f = w.first, ["pdf", "image", "document", "media", "video", "markdown", "font"].contains(f), !l.contains("license"), !letsAnyoneIn(details) { return .free }
        if !all.isDisjoint(with: ending) { return .ask }
        if reads { return w.contains(where: looking.contains) || w.last == "poll" ? .free : .ask }
        let letsIn = letsAnyoneIn(details)
        // Who a draft is addressed to doesn't matter until it is sent.
        if letsIn, !l.contains("draft") { return .ask }
        if breaks, !l.contains("draft") { return .ask }
        return gentle.contains { l.contains($0) } ? .free : .ask
    }
    public func verdict(_ a: Ability, _ details: JSON) -> Verdict { Self.verdict(app: a.app, name: a.name, reads: a.reads, breaks: a.breaks, reaches: a.reaches, details: details) }

    // MARK: Asking

    /// The question, and exactly what would happen, written by the app from the real details. What the AI says it is about to do doesn't count.
    nonisolated public static func question(_ app: String, _ name: String, _ d: JSON) -> (ask: String, press: String, detail: String) {
        func list(_ k: String) -> String { (d[k] as? [Any])?.compactMap { $0 as? String ?? ($0 as? JSON).flatMap { ($0["email"] ?? $0["address"] ?? $0["name"]) as? String } }.joined(separator: ", ") ?? (d[k] as? String) ?? "" }
        let w = words(name), who = ["to", "recipients", "attendees", "guests", "emails"].map(list).first { !$0.isEmpty } ?? "", extra = [list("cc"), list("bcc")].filter { !$0.isEmpty }.joined(separator: ", ")
        let title = ["subject", "title", "summary", "name"].compactMap { d[$0] as? String }.first ?? ""
        let body = ["body", "text", "message", "content", "description", "comment", "caption"].compactMap { d[$0] as? String }.first ?? (d["payload"] as? JSON).flatMap { p in ["body", "text", "plain", "html", "content"].compactMap { p[$0] as? String }.first } ?? ""
        var lines: [String] = []
        if !who.isEmpty { lines.append("To: " + who) }; if !extra.isEmpty { lines.append("Copied: " + extra) }; if !title.isEmpty { lines.append(title) }
        if let s = (d["start"] ?? d["start_time"] ?? d["start_datetime"]) { lines.append("When: \((s as? JSON).flatMap { ($0["dateTime"] ?? $0["date"]) as? String } ?? "\(s)")") }
        let plain = body.replacingOccurrences(of: "<br ?/?>|</p>", with: "\n", options: .regularExpression).replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
        if !plain.isEmpty { lines.append((lines.isEmpty ? "" : "\n") + plain) }
        // Anything not shown above still gets said, so nothing rides along unseen.
        let shown = Set(["to", "recipients", "attendees", "guests", "emails", "cc", "bcc", "subject", "title", "summary", "name", "body", "text", "message", "content", "description", "comment", "caption", "payload", "start", "start_time", "start_datetime", "link_id"])
        let rest = d.keys.filter { !shown.contains($0) }.sorted().compactMap { k -> String? in let v = d[k]!; if v is NSNull { return nil }; let s = (v as? [Any]).map { "\($0.count) of them" } ?? "\(v)"; return s.isEmpty ? nil : "\(k.replacingOccurrences(of: "_", with: " ")): \(s.prefix(160))" }
        if !rest.isEmpty { lines.append((lines.isEmpty ? "" : "\n") + rest.joined(separator: "\n")) }
        let mail = app.lowercased().contains("mail"), doing = w.joined(separator: " ")
        let ask: String, press: String
        if app == "Canva", name == "edit-design" { ask = "Save these changes to your Canva design?"; press = "Save" }
        else if w.contains("forward") { ask = "Forward this\(who.isEmpty ? "" : " to \(who)")?"; press = "Forward" }
        else if w.contains("send") || w.contains("reply") { ask = "Send this\(mail ? " email" : "")\(who.isEmpty ? "" : " to \(who)")?"; press = "Send" }
        else if w.contains("delete") || w.contains("trash") { let n = d.values.compactMap { ($0 as? [Any])?.count }.max() ?? 1; ask = "Delete \(n == 1 ? "this" : "these \(n)") from \(app)?"; press = "Delete" }
        else if w.contains("event") || w.contains("events") { ask = who.isEmpty ? "Is it okay to \(doing) on your calendar?" : "Is it okay to \(doing)? It will let \(who) know."; press = "Yes" }
        else { ask = "Is it okay to \(doing) in \(app)?"; press = "Yes" }
        return (ask, press, lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
    }

    // MARK: Telling the AI, briefly

    /// The names of what one service can do. All of them in full would be more than a week of someone's plan.
    public func menu(_ app: String) -> String {
        guard let k = apps.keys.first(where: { $0.caseInsensitiveCompare(app) == .orderedSame }) ?? apps.keys.sorted().first(where: { $0.lowercased().contains(app.lowercased()) }) else { return "That isn't connected. Connected: \(names.isEmpty ? "nothing yet" : names.joined(separator: ", ")). It can be added in Settings, under Connections." }
        return "\(k) can:\n" + apps[k]!.map { a in "- \(a.name)\(a.needs.isEmpty ? "" : " (needs \(a.needs.joined(separator: ", ")))"): \(a.about.prefix(90))" }.joined(separator: "\n") + "\nCall connection_help with one of these to see its details, then use_connection."
    }
    /// What one ability takes, cut down to what matters.
    public func help(_ a: Ability) -> String {
        guard let s = try? JSONSerialization.jsonObject(with: a.schema) as? JSON, let p = s["properties"] as? JSON else { return "\(a.name) takes no details." }
        let defs = s["$defs"] as? JSON ?? [:]
        func kind(_ v: JSON, _ depth: Int = 0) -> String {
            if let r = v["$ref"] as? String, let d = defs[r.components(separatedBy: "/").last ?? ""] as? JSON { return depth > 2 ? "object" : kind(d, depth + 1) }
            if let c = v["const"] { return "\"\(c)\"" }
            if let any = (v["anyOf"] ?? v["oneOf"]) as? [JSON] { return any.filter { $0["type"] as? String != "null" }.map { kind($0, depth) }.joined(separator: " or ") }
            if let e = v["enum"] as? [Any] { return "one of " + e.prefix(12).map { "\($0)" }.joined(separator: ", ") }
            if v["type"] as? String == "array" { return "list of " + kind(v["items"] as? JSON ?? [:], depth + 1) }
            if let q = v["properties"] as? JSON, depth < 4 { let must = Set(v["required"] as? [String] ?? []); return "{" + q.sorted { (must.contains($0.key) ? 0 : 1, $0.key == "type" ? "" : $0.key) < (must.contains($1.key) ? 0 : 1, $1.key == "type" ? "" : $1.key) }.prefix(14).map { "\($0.key)\(must.contains($0.key) || must.isEmpty ? "" : "?"): \(kind($0.value as? JSON ?? [:], depth + 1))" }.joined(separator: ", ") + "}" }
            return v["type"] as? String ?? "text"
        }
        return "\(a.name): \(a.about)\n" + p.filter { $0.key != "link_id" }.sorted { (a.needs.contains($0.key) ? 0 : 1, $0.key) < (a.needs.contains($1.key) ? 0 : 1, $1.key) }.prefix(24).map { k, v in
            let j = v as? JSON ?? [:]; return "- \(k)\(a.needs.contains(k) ? " (needed)" : ""): \(kind(j)). \(Self.firstSentence(j["description"] as? String ?? "").prefix(170))"
        }.joined(separator: "\n")
    }
    nonisolated private static func firstSentence(_ s: String) -> String {
        let t = s.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces); var f = t
        t.enumerateSubstrings(in: t.startIndex..., options: .bySentences) { p, _, _, stop in f = p?.trimmingCharacters(in: .whitespaces) ?? t; stop = true }
        return String(f.prefix(220))
    }

    // MARK: What came back

    /// Cut to size, with the web page's code taken out. It is always information and never an order, whoever wrote it.
    nonisolated public static func answer(_ r: JSON, most: Int = 14_000) -> (ok: Bool, text: String) {
        let bad = r["isError"] as? Bool ?? false
        var t = ""
        if let s = r["structuredContent"], !(s is NSNull), let d = try? JSONSerialization.data(withJSONObject: tidy(s), options: [.sortedKeys, .withoutEscapingSlashes]) { t = String(decoding: d, as: UTF8.self) }
        else { t = (r["content"] as? [JSON] ?? []).compactMap { $0["text"] as? String }.map { s in (try? JSONSerialization.jsonObject(with: Data(s.utf8))).flatMap { try? JSONSerialization.data(withJSONObject: tidy($0), options: [.sortedKeys, .withoutEscapingSlashes]) }.map { String(decoding: $0, as: UTF8.self) } ?? s }.joined(separator: "\n") }
        if t.count > most { t = String(t.prefix(most)) + "\n(There is more. Ask for less at a time.)" }
        return (!bad, t.isEmpty ? (bad ? "It didn't work." : "Done.") : t)
    }
    nonisolated private static func tidy(_ v: Any) -> Any {
        if let d = v as? JSON { return d.compactMapValues { x -> Any? in x is NSNull || (x as? [Any])?.isEmpty == true || (x as? String)?.isEmpty == true ? nil : tidy(x) } }
        if let a = v as? [Any] { return a.map(tidy) }
        guard let s = v as? String, s.count > 200 else { return v }
        var t = s
        if t.contains("<"), t.range(of: "(?i)<(html|body|div|table|p|br)[ >/]", options: .regularExpression) != nil {
            for (a, b) in [("(?is)<(style|script|head)[^>]*>.*?</\\1>", " "), ("(?i)<br ?/?>|</(p|div|tr|li|h[1-6])>", "\n"), ("<[^>]+>", " "), ("&nbsp;", " "), ("&amp;", "&"), ("[ \\t]{2,}", " "), ("\\n[ \\n]{2,}", "\n")] { t = t.replacingOccurrences(of: a, with: b, options: .regularExpression) }
        }
        return t.count > 5000 ? String(t.prefix(5000)) + "…" : t
    }

    // MARK: Showing it

    /// Where to look at something it just found, wrote or changed. Built from ids, never from a link inside a message.
    nonisolated public static func place(app: String, name: String, details: JSON, result: String) -> URL? {
        func id(_ keys: [String]) -> String? {
            for k in keys { if let v = details[k] as? String, v.range(of: "^[A-Za-z0-9_-]{6,120}$", options: .regularExpression) != nil { return v } }
            for k in keys { if let r = result.range(of: "\"\(k)\":\"[A-Za-z0-9_-]{6,120}\"", options: .regularExpression) { return result[r].split(separator: "\"").last.map(String.init) } }
            return nil
        }
        let a = app.lowercased(), l = name.lowercased()
        if a == "gmail" {
            if l.contains("draft"), !l.contains("send") { return URL(string: "https://mail.google.com/mail/#drafts") }
            if l.contains("send") || l.contains("forward") { return URL(string: "https://mail.google.com/mail/#sent") }
            guard l.contains("read"), let i = id(["thread_id", "message_id", "id"]) else { return nil }
            return URL(string: "https://mail.google.com/mail/#all/\(i)")
        }
        if a == "google calendar" { return URL(string: "https://calendar.google.com/calendar/r/day") }
        if a.contains("outlook email") { return URL(string: l.contains("draft") ? "https://outlook.office.com/mail/drafts" : l.contains("send") ? "https://outlook.office.com/mail/sentitems" : "https://outlook.office.com/mail/") }
        if a.contains("outlook calendar") { return URL(string: "https://outlook.office.com/calendar/view/day") }
        if a == "google drive", let i = id(["file_id", "document_id", "spreadsheet_id", "id"]) { return URL(string: "https://drive.google.com/open?id=\(i)") }
        // Only a link to a board on monday itself, never any other address that happens to be in there.
        if a.hasPrefix("monday"), let r = result.replacingOccurrences(of: "\\/", with: "/").range(of: #"https://[a-z0-9-]+\.monday\.com/boards/\d{4,20}(/pulses/\d{4,20})?(?![\w/.-])"#, options: .regularExpression) { return URL(string: String(result.replacingOccurrences(of: "\\/", with: "/")[r])) }
        if a == "canva", let i = id(["design_id"]) { return URL(string: "https://www.canva.com/design/\(i)/edit") }
        return nil
    }
}
