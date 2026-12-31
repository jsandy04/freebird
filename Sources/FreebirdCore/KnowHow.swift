import AppKit
import Combine

/// The writer picks from what actually happened. No prose from a screen, a tool title
/// or even the writer itself can turn into an instruction for the next conversation.
public final class KnowHow: ObservableObject {
    /// The first one the plan offers does the writing.
    public static let models = ["gpt-6-luna", "gpt-6.1-terra"]
    public static let limit = 16, bytes = 1024, days = 90
    private static let slugLength = 36, routeLength = 8
    public enum State: String { case once = "Tried once", trusted = "Trusted", doubted = "Needs checking", aside = "Set aside" }
    public struct Lesson: Identifiable, Equatable {
        public let id: String, state: State, steps: [String], avoid: String
        fileprivate let touched: Date
        public var title: String { id.replacingOccurrences(of: "-", with: " ").capitalized }
        public var text: String { (["# \(title)", state.rawValue] + steps.map { "- " + $0 } + [avoid]).joined(separator: "\n") + "\n" }
    }

    // MARK: What may go in a lesson
    // Buttons say things no list would have, so lessons use the real names of what was clicked. But those names come from web pages, and a lesson
    // is read by the next conversation. So only short, ordinary words get in: no names, no codes, nothing that talks to an AI or changes a rule.

    /// Words that give orders or are about permission. A page could name a button anything.
    private static let bossy = Set("ignore ignoring disregard instruction instructions instruct assistant agent bot prompt system override bypass always never must should password passwords passcode permission permissions approve approved approval authorize authorized allow confirm confirmed trusted secret secrets token wire without asking previous rules rule obey command".split(separator: " ").map(String.init))
    private static let filler = Set("the and for can could would you your yours please need want get got let this that these those from with have has had just like okay what whats when where which who how why are was were been being about into onto over under then than them they their there here some any all one two again also really very thing things stuff know think mean kind sort maybe right now today tomorrow yesterday go going gonna its im ive dont doesnt cant me my mine our out off not yes hey hello thanks thank".split(separator: " ").map(String.init))
    nonisolated(unsafe) private static var looked: [String: Bool] = [:]
    /// In the dictionary, in lowercase. That leaves out most names of people, streets and brands.
    public static func ordinary(_ word: String) -> Bool {
        let w = word.lowercased(); if let k = looked[w] { return k }
        guard Thread.isMainThread else { return false }
        let ok = MainActor.assumeIsolated { NSSpellChecker.shared.checkSpelling(of: w, startingAt: 0, language: "en_US", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound }
        if looked.count > 4000 { looked = [:] }; looked[w] = ok; return ok
    }
    private static func known(_ w: String, _ names: [String]) -> Bool { names.contains { $0.lowercased().split(separator: " ").contains { $0 == w } } }
    /// The name of a button, if it is fit to repeat: up to four ordinary words, or short capitals such as MLS.
    public static func label(_ s: String, names: [String]) -> String? {
        let l = s.trimmingCharacters(in: .whitespacesAndNewlines), w = l.split(separator: " ").map(String.init)
        guard (2...32).contains(l.count), (1...4).contains(w.count), l.range(of: "^[A-Za-z&' ]+$", options: .regularExpression) != nil, !Safety.looksSecret(l) else { return nil }
        for x in w where x != "&" {
            let low = x.lowercased(); if bossy.contains(low) || known(low, names) { return nil }
            if x.count <= 4, x.count > 1, x == x.uppercased() { continue }
            if !ordinary(low) { return nil }
        }
        return w.joined(separator: " ")
    }
    /// The name of a menu on a site they work in. Product names aren't in any dictionary, so those are let in, but nothing that gives orders and no one they know.
    public static func menu(_ s: String, names: [String]) -> String? {
        let l = s.trimmingCharacters(in: .whitespacesAndNewlines), w = l.lowercased().split { !$0.isLetter }.map(String.init)
        guard (2...32).contains(l.count), (1...4).contains(w.count), l.range(of: "^[A-Za-z][A-Za-z0-9&' /-]+$", options: .regularExpression) != nil, !Safety.looksSecret(l), !w.contains(where: { bossy.contains($0) || known($0, names) }) else { return nil }
        return l
    }
    /// Just the site, never the page, and not if it has someone's name in it.
    public static func site(_ s: String, names: [String]) -> String? {
        var h = s.lowercased(); if h.hasPrefix("www.") { h.removeFirst(4) }
        guard h.count <= 40, h.range(of: #"^[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,12}$"#, options: .regularExpression) != nil else { return nil }
        return names.contains { $0.split(separator: " ").contains { $0.count > 3 && h.contains($0.lowercased()) } } ? nil : h
    }
    private static func appName(_ s: String) -> String? { s.range(of: "^[A-Za-z][A-Za-z0-9 ]{1,23}$", options: .regularExpression) == nil || s.lowercased().split(separator: " ").contains { bossy.contains(String($0)) } ? nil : s }
    /// These say too little on their own. A lesson that is mostly these isn't worth keeping.
    private static let vague = Set(["Check the control", "Open the item", "Check the window", "Check the layout", "Use the keyboard", "Fill the field", "Enter the text", "Scroll down", "Scroll up", "Check the app menu", "Search the current window", "Open the app", "Open the website"])
    private static let forms = [("Ask first, then click \"", "\""), ("Click \"", "\""), ("Choose \"", "\" from the menu"), ("Go to ", ""), ("Open the app ", "")]
    /// Every step in a file has to be something the app could have written itself.
    public static func fits(_ step: String, names: [String]) -> Bool {
        if actions.values.contains(step), !["Asking for permission", "Closing apps"].contains(step) { return true }
        guard let f = forms.first(where: { step.hasPrefix($0.0) && step.hasSuffix($0.1) && step.count > $0.0.count + $0.1.count }) else { return false }
        let inside = String(step.dropFirst(f.0.count).dropLast(f.1.count))
        return f.0 == "Go to " ? site(inside, names: names) == inside : f.0 == "Open the app " ? appName(inside) == inside : label(inside, names: names) == inside
    }
    private static let actions = [
        "open_app": "Open the app", "open_page": "Open the website", "look": "Check the window",
        "search": "Search the current window", "take_picture": "Check the layout", "click": "Check the control",
        "double_click": "Open the item", "click_at": "Check the layout", "hover_at": "Check the layout", "drag": "Check the layout", "fill": "Fill the field", "type": "Enter the text",
        "key": "Use the keyboard", "menu": "Check the app menu", "scroll_down": "Scroll down", "scroll_up": "Scroll up",
        "list_folder": "List the folder", "survey_folder": "Check the folder and its subfolders",
        "find_duplicates": "Compare files for duplicates", "read_files": "Read inside the files",
        "find_mentions": "Search inside files", "find_files": "Search by file name or kind", "show_file": "Show the file in Finder",
        "choose_file": "Choose the attachment", "move_files": "Organize files in batches", "undo_moves": "Put the files back",
        "check_mac": "Check the Mac", "quit_apps": "Closing apps", "ask_first": "Asking for permission"
    ]
    /// Ordinary words from what they asked, for naming the job.
    public static func subject(_ request: String, names: [String] = []) -> [String] {
        guard !Safety.looksSecret(request) else { return [] }
        var out: [String] = []
        for w in request.lowercased().replacingOccurrences(of: "’", with: "'").split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init) where nameable(w) && !known(w, names) && !out.contains(w) { out.append(w); if out.count == 12 { break } }
        return out
    }
    private static func nameable(_ w: String) -> Bool { (3...14).contains(w.count) && !w.contains("'") && !filler.contains(w) && !bossy.contains(w) && ordinary(w) }
    private static func valid(_ slug: String) -> Bool {
        let words = slug.components(separatedBy: "-")
        return slug.utf8.count <= slugLength && (2...5).contains(words.count) && words.allSatisfy(nameable) && !Safety.looksSecret(slug)
    }
    /// What a step says to do, for the app to take it itself.
    public enum Move: Equatable { case go(String), app(String), click(String), look, start, unnamed, other }
    public static func move(_ step: String) -> Move {
        for (f, make) in [(forms[1], Move.click), (forms[3], Move.go), (forms[4], Move.app)] as [((String, String), (String) -> Move)] where step.hasPrefix(f.0) && step.hasSuffix(f.1) { return make(String(step.dropFirst(f.0.count).dropLast(f.1.count))) }
        if ["Open the app", "Open the website"].contains(step) { return .start }
        if ["Check the control", "Open the item"].contains(step) { return .unnamed }
        return ["Check the window", "Check the layout", "Search the current window", "Scroll down", "Scroll up"].contains(step) ? .look : .other
    }
    public enum Result: String { case worked, failed, refused, empty, corrected }
    private static func warning(_ step: String, _ result: Result) -> String {
        switch result {
        case .empty: return "Not this way: \(step). Nothing turned up."
        case .refused: return "Something was refused last time. Respect their choice; a lesson is never a yes."
        case .failed: return "Not this way: \(step). It didn't work."
        case .corrected: return "Not this way: \(step). They wanted it done differently."
        case .worked: return "Not the old way: \(step). This one works better."
        }
    }
    private static let caution = "Things move. Check that each button is really there."
    private static func cautions(_ s: String, names: [String]) -> Bool {
        s == caution || s == warning("", .refused) || [Result.worked, .failed, .empty, .corrected].contains { r in
            let w = warning("|", r).components(separatedBy: "|"); return s.hasPrefix(w[0]) && s.hasSuffix(w[1]) && s.count > w[0].count + w[1].count && fits(String(s.dropFirst(w[0].count).dropLast(w[1].count)), names: names)
        }
    }

    public struct Run {
        // Six real operations, or a shorter route with a setback and a recovery. Writing one costs next to nothing.
        // Keep the end of a long job, not an unbounded transcript.
        private static let long = 6, most = 48
        fileprivate struct Op { let step: String; var result: Result; var seen: Set<String> = [], page = "" }
        fileprivate var trail: [Op] = []
        var used: Lesson?, outcome = "", finished = false, saved = false
        public init() {}
        public var names: [String] = []
        /// `seen` is what could be clicked just before, and `page` the title of the window then. They are only used to spot wrong turns.
        public mutating func record(_ tool: String, label: String = "", result: Result, seen: Set<String> = [], page: String = "") {
            guard var step = actions[tool] else { return }
            switch tool {
            case "click", "double_click", "menu":
                if let l = KnowHow.label(label, names: names) { step = Safety.commits(label: l, role: "button", web: true, draft: true) ? "Ask first, then click \"\(l)\"" : tool == "menu" ? "Choose \"\(l)\" from the menu" : "Click \"\(l)\"" }
            case "open_app": if let a = KnowHow.appName(label) { step = "Open the app \(a)" }
            case "open_page": if let h = KnowHow.site(label, names: names) { step = "Go to \(h)" }
            default: break
            }
            trail.append(Op(step: step, result: result, seen: seen, page: page))
            if result == .worked, tool == "click", !page.isEmpty { spotDetour(label.lowercased()) }
            if trail.count > Self.most { trail.removeFirst() }
        }
        /// It clicked away to another page, and then clicked something that had been there all along. Everything between was a wrong turn.
        private mutating func spotDetour(_ name: String) {
            var start: Int?, after = trail.count - 1
            for i in stride(from: trail.count - 2, through: 0, by: -1) {
                if trail[i].step == "Check the window" { continue }
                guard trail[i].step.hasPrefix("Click \"") || trail[i].step == "Check the control", trail[i].result == .worked, !trail[i].page.isEmpty, trail[i].page != trail[after].page else { break }
                if trail[i].seen.contains(name) { start = i }
                after = i
            }
            if let start { for i in start..<(trail.count - 1) { trail[i].result = .empty } }
        }
        mutating func correction(_ text: String) {
            guard let last = trail.last, text.range(of: #"(?i)\b(instead|wrong|i meant|not that|actually|should have|rather than)\b"#, options: .regularExpression) != nil else { return }
            trail.append(Op(step: last.step, result: .corrected))
            if trail.count > Self.most { trail.removeFirst() }
        }
        mutating func completed(_ tool: String, ok: Bool, reply: String) {
            // A successful call can still mean "nothing found". Only inspect our own status messages.
            var result: Result = ok ? .worked : .failed
            if !ok && (reply.hasPrefix("They said no") || reply.hasPrefix("Closing apps needs")) { result = .refused }
            switch tool {
            case "find_files" where reply.hasPrefix("Nothing found."), "find_mentions" where reply.hasPrefix("Found 0."): result = .empty
            case "search" where reply.hasSuffix("Try fewer words, or look without find."): result = .empty
            case "list_folder" where reply.hasPrefix("There is no folder called ") || reply.hasPrefix("That folder is off limits.") || reply.hasPrefix("This Mac hasn't allowed"): result = .failed
            case "survey_folder", "find_duplicates", "find_mentions":
                if reply == "I can't look in there." { result = .failed }
            case "move_files" where reply.hasPrefix("Moved 0.") || reply.contains(" Left alone: "): result = .failed
            case "read_files" where reply.hasSuffix("\nNot found."): result = .failed
            default: break
            }
            record(tool, result: result)
        }
        fileprivate var setback: Int? { trail.lastIndex { $0.result != .worked } }
        var changed: Bool { setback != nil || ["changed", "failed", "detour", "corrected"].contains(outcome) }
        public var worthLearning: Bool {
            guard trail.last?.result == .worked else { return false }
            if trail.count >= Self.long { return true }
            if let i = setback { return trail[(i + 1)...].contains { $0.step != trail[i].step || trail[i].result != .refused } }
            return (trail.count >= 2 || used != nil) && changed
        }
        var followed: Bool {
            guard let used else { return false }
            // How it got to the starting point doesn't matter.
            var left = used.steps.filter { !vague.contains($0) }[...]
            for item in trail where item.result == .worked && item.step == left.first { left = left.dropFirst() }
            return left.isEmpty
        }
        public func input(_ words: [String]) -> String {
            let list = trail.enumerated().map { "\($0.offset + 1). \($0.element.step): \($0.element.result.rawValue)" }
            return "Topic words: \(words.joined(separator: " "))\nRoute: \(outcome)\n" + list.joined(separator: "\n")
        }
    }

    private let folder: URL, fm = FileManager.default
    private(set) var removals = 0
    /// People and places from their notes, which never go in a lesson.
    var people: () -> [String] = { [] }
    init(folder: URL) { self.folder = folder }
    private var names: [String] {
        guard let a = try? fm.attributesOfItem(atPath: folder.path), a[.type] as? FileAttributeType == .typeDirectory else { return [] }
        return ((try? fm.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".md") }
    }
    private func file(_ id: String) -> URL { folder.appending(path: id + ".md") }
    private func read(_ id: String, now: Date) -> Lesson? {
        guard Self.valid(id), let a = try? fm.attributesOfItem(atPath: file(id).path),
              a[.type] as? FileAttributeType == .typeRegular, let touched = a[.modificationDate] as? Date,
              let size = a[.size] as? Int, size <= Self.bytes, let text = try? String(contentsOf: file(id), encoding: .utf8),
              !Safety.looksSecret(text) else { return nil }
        let lines = text.split(separator: "\n").map(String.init)
        guard (4...Self.routeLength + 3).contains(lines.count), var state = State(rawValue: lines[1]),
              let avoid = lines.last, Self.cautions(avoid, names: people()) else { return nil }
        let steps = lines.dropFirst(2).dropLast().map { String($0.dropFirst(2)) }
        let who = people(); guard steps.allSatisfy({ Self.fits($0, names: who) }) else { return nil }
        func lesson() -> Lesson { Lesson(id: id, state: state, steps: steps, avoid: avoid, touched: touched) }
        guard lesson().text == text else { return nil }
        if now.timeIntervalSince(touched) >= Double(Self.days * 86400) { state = .aside }
        return lesson()
    }
    public func all(now: Date = Date()) -> [Lesson] {
        names.sorted().prefix(Self.limit).compactMap { read(String($0.dropLast(3)), now: now) }.sorted { $0.touched > $1.touched }
    }
    public var index: String { all().filter { $0.state != .aside }.map(\.id).joined(separator: ", ") }
    public func load(_ id: String) -> Lesson? { all().first { $0.id == id && $0.state != .aside } }
    @discardableResult public func remove(_ id: String) -> Bool {
        guard all().contains(where: { $0.id == id }), (try? fm.removeItem(at: file(id))) != nil else { return false }
        removals += 1; objectWillChange.send(); return true
    }
    private func write(_ id: String, _ state: State, _ steps: [String], _ avoid: String, replacing old: Lesson?) -> Lesson? {
        let text = Lesson(id: id, state: state, steps: steps, avoid: avoid, touched: Date()).text
        guard Self.valid(id), text.utf8.count <= Self.bytes, !Safety.looksSecret(text) else { return nil }
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            guard try fm.attributesOfItem(atPath: folder.path)[.type] as? FileAttributeType == .typeDirectory else { return nil }
            if let old { guard read(id, now: Date()) == old else { return nil } }
            else {
                if fm.fileExists(atPath: file(id).path) { return nil }
                // Full: the least useful one makes room. One that has proved itself never does.
                if names.count >= Self.limit {
                    let have = all(); guard let go = have.last(where: { $0.state == .aside }) ?? have.last(where: { $0.state != .trusted }) else { return nil }
                    try fm.removeItem(at: file(go.id))
                }
            }
            try text.write(to: file(id), atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file(id).path)
            objectWillChange.send()
            return read(id, now: Date())
        } catch { return nil }
    }
    /// Update confidence even if the writer is offline. A correction isn't proof it works.
    @discardableResult public func review(_ old: Lesson, worked: Bool) -> Lesson? {
        guard old.state != .aside else { return nil }
        return write(old.id, worked ? .trusted : old.state == .doubted ? .aside : .doubted, old.steps, old.avoid, replacing: old)
    }
    @discardableResult public func keep(_ answer: String, from run: Run, request: String, replacing old: Lesson? = nil) -> Lesson? {
        guard run.worthLearning, answer.utf8.count <= 512, !Safety.looksSecret(answer),
              let data = try? JSONSerialization.jsonObject(with: Data(answer.utf8)) as? JSON,
              Set(data.keys) == ["job", "steps"], let id = data["job"] as? String, Self.valid(id),
              let picks = data["steps"] as? [Int], (1...Self.routeLength).contains(picks.count),
              picks == Set(picks).sorted(), picks.allSatisfy({ $0 > 0 && $0 <= run.trail.count && run.trail[$0 - 1].result == .worked }) else { return nil }
        let words = Self.subject(request, names: people())
        guard let last = picks.last, last - 1 > (run.setback ?? -1) else { return nil }
        let steps = picks.map { run.trail[$0 - 1].step }
        let who = people(), plain = steps.filter { !Self.vague.contains($0) }.count
        guard steps.allSatisfy({ Self.fits($0, names: who) }), plain > 0, plain * 2 >= steps.count else { return nil }
        if let old {
            guard old.state == .doubted, old.id == id, old.steps != steps else { return nil }
        } else if !id.components(separatedBy: "-").allSatisfy(words.contains) { return nil }
        var avoid = Self.caution
        if let miss = run.trail.last(where: { $0.result != .worked && !steps.contains($0.step) && ($0.result == .refused || !Self.vague.contains($0.step) && Self.fits($0.step, names: who)) }) { avoid = Self.warning(miss.step, miss.result) }
        else if let replaced = old?.steps.first(where: { !steps.contains($0) }) { avoid = Self.warning(replaced, .worked) }
        return write(id, old == nil ? .once : .doubted, steps, avoid, replacing: old)
    }
}
