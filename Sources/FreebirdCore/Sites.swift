import AppKit
import Combine

/// Websites someone works in that have no connection, such as an MLS or a contract system. The app looks around once, in front of them, and
/// remembers where things are, so later it goes straight there. The AI isn't involved in looking around, so nothing on a page can steer it.
@MainActor
public final class Sites: ObservableObject {
    public struct Page: Codable, Equatable {
        /// The words on the menu, the address if it is a plain one, and the names of what's on the page.
        public let menu: String, path: String?, buttons: [String], fields: [String]
    }
    public struct Site: Codable, Identifiable, Equatable { public var id: String { host }; public let host: String; public var name: String, learned: Date, pages: [Page] }
    @Published public private(set) var all: [Site] = []
    private let file: URL
    init(_ folder: URL) { file = folder.appending(path: "sites.json"); all = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Site].self, from: $0) } ?? [] }
    func keep(_ s: Site) { all = Array(([s] + all.filter { $0.host != s.host }).prefix(12)); save() }
    public func forget(_ s: Site) { all.removeAll { $0.host == s.host }; save() }
    private func save() { if let d = try? JSONEncoder().encode(all) { try? d.write(to: file, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) } }
    public func find(_ s: String) -> Site? {
        func key(_ t: String) -> String { t.lowercased().filter { $0.isLetter || $0.isNumber } }
        let k = key(s); guard k.count > 1 else { return nil }
        return all.first { key($0.name) == k || $0.host == s.lowercased() } ?? all.first { key($0.name).contains(k) || k.contains(key($0.name)) || key($0.host).contains(k) }
    }

    // MARK: Looking around without touching anything

    /// Anything that could start, send, change or end something. It is never pressed while looking around, whatever kind of thing it is.
    nonisolated private static let hands_off = #"(?i)\b(log ?(out|off)|sign ?(out|off)|exit|quit|end|close|cancel|delete|remove|archive|clear|reset|undo|void|terminate|withdraw|unsubscribe|deactivate|disable|new|create|add|start|begin|upload|import|invite|send|submit|share|post|publish|print|export|download|save|apply|approve|accept|decline|confirm|sign|pay|payment|buy|order|checkout|upgrade|subscribe|book|schedule a|request|call|chat|switch|impersonate|sync|run|launch|test)\b"#
    /// Whether a menu item is safe to follow, just to see where it goes.
    nonisolated public static func mayFollow(_ label: String) -> Bool { !label.isEmpty && label.count <= 32 && label.range(of: hands_off, options: .regularExpression) == nil }
    /// An address worth keeping: a plain place on the site, with nobody's record number in it.
    nonisolated public static func plain(_ u: URL, host: String) -> String? {
        guard u.scheme == "https" || u.scheme == "http", u.host?.lowercased() == host, u.query == nil || u.query?.isEmpty == true else { return nil }
        let p = u.path + (u.fragment.map { $0.hasPrefix("/") || $0.hasPrefix("!/") ? "#" + $0 : "" } ?? "")
        guard p.count > 1, p.count <= 80, p.range(of: #"\d{3,}|[0-9a-fA-F]{8,}|[^A-Za-z0-9/_.#!-]"#, options: .regularExpression) == nil else { return nil }
        return p
    }

    // MARK: Telling the AI

    /// What is known about some professional sites from their own public guides. Only a head start: the screen always wins.
    nonisolated private static let headStart: [(hosts: [String], text: String)] = [
        (["transactiondesk.com", "lwolf.com", "pre.transactiondesk.com"], "TransactionDesk holds a realtor's contracts. The usual way: Transactions, open or create one, apply a template if they have one, bring the property in from the MLS, then Forms, Add, to pick forms. Signing is done with Authentisign: details, the people signing, the documents, where each one signs, then the invitations. Sending the invitations reaches other people, so it needs their yes. Never change a price, date or contract term unless they said the exact words, and never sign or initial for anyone."),
        (["flexmls.com"], "Flexmls is an MLS: listings, saved searches, contacts, and reports. Search, then narrow by area, price and status. Changing a listing's price or status is public and has rules and fines behind it, so read the change back and ask first. Listing data can't be copied out to the public."),
        (["showingtime.com"], "ShowingTime is where showings are asked for and confirmed. Confirming, declining or moving one tells another person, so ask first."),
    ]
    nonisolated static func help(_ host: String) -> String? { headStart.first { h in h.hosts.contains { host == $0 || host.hasSuffix("." + $0) } }?.text }
    /// The map, for the AI. Everything in it is a name the app read and checked, never a sentence from a page.
    public func map(_ s: Site) -> String {
        "\(s.name) (\(s.host)), looked around on \(s.learned.formatted(date: .abbreviated, time: .omitted)):\n" + s.pages.map { p in
            "- \(p.menu)" + (p.path.map { ": https://\(s.host)\($0)" } ?? " (click it in the menu)") + (p.buttons.isEmpty ? "" : ". Buttons: \(p.buttons.joined(separator: ", "))") + (p.fields.isEmpty ? "" : ". Boxes: \(p.fields.joined(separator: ", "))")
        }.joined(separator: "\n") + (Self.help(s.host).map { "\n" + $0 } ?? "") + "\nOpen the page you need with open_page. If the site changed and this no longer fits, go by what you see."
    }
}
