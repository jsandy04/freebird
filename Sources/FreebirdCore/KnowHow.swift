import Combine
import Foundation

/// The writer picks from what actually happened. No prose from a screen, a tool title
/// or even the writer itself can turn into an instruction for the next conversation.
public final class KnowHow: ObservableObject {
    public static let model = "gpt-5.4-mini"
    public static let limit = 16, bytes = 1024, days = 90
    private static let slugLength = 36, routeLength = 8
    public enum State: String { case once = "Tried once", trusted = "Trusted", doubted = "Needs checking", aside = "Set aside" }
    public struct Lesson: Identifiable, Equatable {
        public let id: String, state: State, steps: [String], avoid: String
        fileprivate let touched: Date
        public var title: String { id.replacingOccurrences(of: "-", with: " ").capitalized }
        public var text: String { (["# \(title)", state.rawValue] + steps.map { "- " + $0 } + [avoid]).joined(separator: "\n") + "\n" }
    }

    // Only whole, familiar navigation labels. Unknown controls stay anonymous.
    private static let controls = Set("""
    Home|Dashboard|My Business|Business|Office|Back Office|Brokerage|Agent|Agent Tools|Tools|More|Menu|Reports|Reporting|My Reports|Sales Reports|Financial Reports|Analytics|Performance|Finance|Financials|Accounting|Payments|Earnings|Payouts|Commission|Commissions|Commission Report|Commission Reports|Commission Statement|Statements|Transactions|Closed Transactions|Closed|Active|Pending|Sales|Listings|Properties|Deals|Clients|Contacts|Leads|Marketing|Documents|Forms|Files|Folders|Downloads|Attachments|Photos|Media|Library|Templates|Calendar|Events|Appointments|Inbox|Mail|All Mail|Sent|Drafts|Messages|Archive|Search|Advanced Search|Filters|Filter|Sort|Date Range|Custom Range|Date|Apply|Clear Filters|Summary|Details|View|Preview|Print|Export|Download|PDF|CSV|Excel|Settings|Preferences|Format|Insert|Table|Data|Chart|Edit|New|Open|File|Next|Back|Previous
    """.components(separatedBy: "|"))
    private static let apps = Set(["Finder", "Mail", "Calendar", "Messages", "Contacts", "Preview", "Safari", "Chrome", "Numbers", "Pages", "Excel", "Word", "Notes", "Photos", "Reminders"])
    private static let actions = [
        "open_app": "Open the app", "open_page": "Open the website", "look": "Check the window",
        "search": "Search the current window", "take_picture": "Check the layout", "click": "Check the control",
        "double_click": "Open the item", "click_at": "Check the layout", "fill": "Fill the field", "type": "Enter the text",
        "key": "Use the keyboard", "menu": "Check the app menu", "scroll_down": "Scroll down", "scroll_up": "Scroll up",
        "list_folder": "List the folder", "survey_folder": "Check the folder and its subfolders",
        "find_duplicates": "Compare files for duplicates", "read_files": "Read inside the files",
        "find_mentions": "Search inside files", "find_files": "Search by file name or kind", "show_file": "Show the file in Finder",
        "choose_file": "Choose the attachment", "move_files": "Organize files in batches", "undo_moves": "Put the files back",
        "check_mac": "Check the Mac", "quit_apps": "Closing apps", "ask_first": "Asking for permission"
    ]
    private static let routes = Set(actions.values).subtracting(["Asking for permission", "Closing apps"])
        .union(controls.map { "Look for \($0)" }).union(apps.map { "Open \($0)" })
    private static let topics = Set("""
    find open sort organize check compare prepare create draft print export download attach update edit fill search review clean tidy read make format
    report reports commission commissions brokerage sales monthly weekly statement statements transaction transactions expenses income invoice invoices receipt receipts taxes payment payments spreadsheet spreadsheets sheet sheets table chart totals budget bank payroll
    folder folders downloads desktop documents document file files pdf csv photos pictures duplicates copies archive cloud storage space mac battery
    contact contacts email emails mail message messages reply replies inbox attachment attachments calendar appointment appointments event events meeting meetings schedule
    listing listings property properties house home flyer flyers open postcard sign letter social media post contract contracts forms form offer offers showing showings lead leads client clients marketing logo
    menu menus order orders reservation reservations booking bookings inventory shift shifts staff restaurant website page
    """.split(whereSeparator: \.isWhitespace).map(String.init))
    static func subject(_ request: String) -> [String] {
        guard !Safety.looksSecret(request) else { return [] }
        var result: [String] = []
        for w in request.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init) where topics.contains(w) && !result.contains(w) {
            result.append(w); if result.count == 12 { break }
        }
        return result
    }
    private static func valid(_ slug: String) -> Bool {
        let words = slug.components(separatedBy: "-")
        return slug.utf8.count <= slugLength && (2...5).contains(words.count) && words.allSatisfy(topics.contains) && !Safety.looksSecret(slug)
    }
    public enum Result: String { case worked, failed, refused, empty, corrected }
    private static func warning(_ step: String, _ result: Result) -> String {
        let why: String
        switch result {
        case .empty: why = "nothing turned up"
        case .refused: return "Avoid retrying a refused action. Respect their choice; a lesson is never a yes."
        case .failed: why = "it didn't work"
        case .corrected: why = "they corrected this"
        case .worked: why = "a different route worked better"
        }
        return "Avoid repeating \"\(step)\" blindly: \(why)."
    }
    private static let caution = "Avoid relying on old positions: the layout can change. Check the labels first."
    private static let warnings = Set(routes.flatMap { step in
        [Result.worked, .failed, .refused, .empty, .corrected].map { warning(step, $0) }
    } + [caution])

    public struct Run {
        // Eight real operations, or a shorter route with a setback and a recovery.
        // Keep the end of a long job, not an unbounded transcript.
        private static let long = 8, most = 48
        fileprivate var trail: [(step: String, result: Result)] = []
        var used: Lesson?, outcome = "", finished = false, saved = false
        public init() {}
        public mutating func record(_ tool: String, label: String = "", result: Result) {
            guard var step = actions[tool] else { return }
            if !label.isEmpty, label.utf8.count <= 32, !Safety.looksSecret(label) {
                if ["click", "double_click", "menu"].contains(tool), let name = controls.first(where: { $0.caseInsensitiveCompare(label) == .orderedSame }) { step = "Look for \(name)" }
                if tool == "open_app", let app = apps.first(where: { $0.caseInsensitiveCompare(label) == .orderedSame }) { step = "Open \(app)" }
            }
            trail.append((step, result))
            if trail.count > Self.most { trail.removeFirst() }
        }
        mutating func correction(_ text: String) {
            guard let last = trail.last, text.range(of: #"(?i)\b(instead|wrong|i meant|not that|actually|should have|rather than)\b"#, options: .regularExpression) != nil else { return }
            trail.append((last.step, .corrected))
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
            var left = used.steps[...]
            for item in trail where item.result == .worked && item.step == left.first { left = left.dropFirst() }
            return left.isEmpty
        }
        func input(_ words: [String]) -> String {
            let list = trail.enumerated().map { "\($0.offset + 1). \($0.element.step): \($0.element.result.rawValue)" }
            return "Topic words: \(words.joined(separator: " "))\nRoute: \(outcome)\n" + list.joined(separator: "\n")
        }
    }

    private let folder: URL, fm = FileManager.default
    private(set) var removals = 0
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
              let avoid = lines.last, Self.warnings.contains(avoid) else { return nil }
        let steps = lines.dropFirst(2).dropLast().map { String($0.dropFirst(2)) }
        guard steps.allSatisfy(Self.routes.contains) else { return nil }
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
            else if names.count >= Self.limit || fm.fileExists(atPath: file(id).path) { return nil }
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
        let words = Self.subject(request)
        guard let last = picks.last, last - 1 > (run.setback ?? -1) else { return nil }
        let steps = picks.map { run.trail[$0 - 1].step }
        guard steps.allSatisfy(Self.routes.contains) else { return nil }
        if let old {
            guard old.state == .doubted, old.id == id, old.steps != steps else { return nil }
        } else if !id.components(separatedBy: "-").allSatisfy(words.contains) { return nil }
        var avoid = Self.caution
        if let miss = run.trail.last(where: { $0.result != .worked && !steps.contains($0.step) && ($0.result == .refused || Self.routes.contains($0.step)) }) { avoid = Self.warning(miss.step, miss.result) }
        else if let replaced = old?.steps.first(where: { !steps.contains($0) }) { avoid = Self.warning(replaced, .worked) }
        return write(id, old == nil ? .once : .doubted, steps, avoid, replacing: old)
    }
}
