import Combine
import Foundation

/// Things to do later or regularly: a timer, a reminder, a morning brief. Plain and predictable, because this is the part that acts when nobody is looking.
///
/// What was learned from others: people stop trusting a schedule that fails without a word, buzzes with nothing to say, or spends money they didn't know about.
/// So a reminder never uses the plan, a job may only look and never act, every one can be seen and stopped in Settings, and a missed one says so.
public struct Routine: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case remind, job }
    public enum Rule: Codable, Equatable, Sendable {
        case once(Date)
        /// Days are 1 for Sunday to 7 for Saturday, as the calendar has them. None means every day.
        case daily(hour: Int, minute: Int, days: [Int])
        case every(hours: Int)
    }
    public let id: String; public var title: String, what: String, kind: Kind, rule: Rule
    /// Only say something when there is something to say.
    public var onlyNews = false
    public var on = true, made = Date(), next: Date?, last: Date?, said = "", trouble = ""
}

@MainActor
public final class Routines: ObservableObject {
    public static let most = 12
    @Published public private(set) var all: [Routine] = []
    /// One switch for everything, so there is always a way to make it stop.
    @Published public var paused: Bool { didSet { UserDefaults.standard.set(paused, forKey: "routinesPaused") } }
    private let file: URL
    public init(folder: URL) {
        file = folder.appending(path: "routines.json"); paused = UserDefaults.standard.bool(forKey: "routinesPaused")
        all = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Routine].self, from: $0) } ?? []
    }
    private func save() { if let d = try? JSONEncoder().encode(all) { try? d.write(to: file, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) } }

    // MARK: When

    nonisolated public static func next(_ r: Routine.Rule, after d: Date, calendar c: Calendar = .current) -> Date? {
        switch r {
        case .once(let at): return at > d ? at : nil
        case .every(let h):
            // Only while people are up. Nobody needs their email checked at one in the morning, and it would use their plan.
            let t = d.addingTimeInterval(Double(max(1, h)) * 3600), hour = c.component(.hour, from: t)
            guard h < 24, hour >= 21 || hour < 7 else { return t }
            let day = hour >= 21 ? c.date(byAdding: .day, value: 1, to: t) ?? t : t; return c.date(bySettingHour: 7, minute: 0, second: 0, of: day)
        case .daily(let h, let m, let days):
            for i in 0...8 {
                guard let day = c.date(byAdding: .day, value: i, to: c.startOfDay(for: d)), let t = c.date(bySettingHour: h, minute: m, second: 0, of: day), t > d else { continue }
                if days.isEmpty || days.contains(c.component(.weekday, from: t)) { return t }
            }
            return nil
        }
    }
    public enum Due: Equatable { case wait, run, tooLate }
    /// The Mac may have been asleep. A reminder is still worth hearing late. A brief is worth it for the morning, not at dinner.
    nonisolated public static func due(_ r: Routine, now: Date) -> Due {
        guard r.on, let n = r.next, now >= n else { return .wait }
        let late = now.timeIntervalSince(n)
        switch (r.kind, r.rule) {
        case (.remind, .once): return late < 86400 ? .run : .tooLate
        case (.remind, _): return late < 3 * 3600 ? .run : .tooLate
        case (.job, .every(let h)): return late < min(2, Double(h) / 2) * 3600 ? .run : .tooLate
        case (.job, _): return late < 4 * 3600 ? .run : .tooLate
        }
    }
    /// Everything that should happen now. Each one is moved on to its next time first, so nothing can run twice.
    public func ready(now: Date = Date()) -> [Routine] {
        guard !paused else { return [] }
        var out: [Routine] = [], changed = false
        for i in all.indices {
            let d = Self.due(all[i], now: now); guard d != .wait else { continue }
            changed = true; let was = all[i]
            all[i].next = Self.next(all[i].rule, after: now); if case .once = all[i].rule { all[i].on = false; all[i].next = nil }
            if d == .run { all[i].last = now; all[i].trouble = ""; out.append(was) } else { all[i].trouble = "Missed \(Self.clock(was.next ?? now)). The Mac was asleep or Freebird was closed." }
        }
        if changed { save() }
        return out
    }
    public var soonest: Date? { paused ? nil : all.filter(\.on).compactMap(\.next).min() }
    /// The next one worth keeping the Mac on for. Something that repeats all day doesn't count, or the Mac would never rest. It catches up when they're back.
    public var awaited: Routine? { paused ? nil : all.filter { r in if case .every = r.rule { return false }; return r.on && r.next != nil }.min { $0.next! < $1.next! } }

    // MARK: Changing them

    /// Returns what to tell them, in plain words, worked out by the app and not by the AI.
    public func add(title: String, what: String, kind: Routine.Kind, rule: Routine.Rule, onlyNews: Bool = false, now: Date = Date()) -> (ok: Bool, text: String) {
        clean(now)
        guard all.filter(\.on).count < Self.most else { return (false, "They already have \(Self.most) of these, which is the most. Ask which one to stop.") }
        guard let n = Self.next(rule, after: now) else { return (false, "That time has already passed. Ask them what time they meant.") }
        let t = Safety.scrub(String(title.prefix(80))), w = Safety.scrub(String(what.prefix(1200)))
        guard !t.isEmpty, kind == .remind || !w.isEmpty else { return (false, "It needs a short title and what to do.") }
        let r = Routine(id: String(UUID().uuidString.prefix(6)).lowercased(), title: t, what: w, kind: kind, rule: rule, onlyNews: onlyNews, made: now, next: n)
        all.append(r); save(); return (true, "\(Self.say(rule, now: now)). First time: \(Self.moment(n, now: now)).")
    }
    public func set(_ id: String, on: Bool, now: Date = Date()) { guard let i = all.firstIndex(where: { $0.id == id }) else { return }; all[i].on = on; all[i].trouble = ""; all[i].next = on ? Self.next(all[i].rule, after: now) : nil; if all[i].next == nil { all[i].on = false }; save() }
    public func remove(_ id: String) { all.removeAll { $0.id == id }; save() }
    public func snooze(_ r: Routine, minutes: Int, now: Date = Date()) { all.append(Routine(id: String(UUID().uuidString.prefix(6)).lowercased(), title: r.title, what: r.what, kind: .remind, rule: .once(now.addingTimeInterval(Double(minutes) * 60)), made: now, next: now.addingTimeInterval(Double(minutes) * 60))); save() }
    public func finished(_ id: String, said: String, trouble: String = "") { guard let i = all.firstIndex(where: { $0.id == id }) else { return }; all[i].said = String(said.prefix(4000)); all[i].trouble = trouble; save() }
    /// One-time ones that are done don't pile up.
    private func clean(_ now: Date) { all.removeAll { if case .once(let at) = $0.rule { return !$0.on && now.timeIntervalSince(at) > 86400 }; return false } }
    public func find(_ s: String) -> Routine? { let k = s.lowercased(); return all.first { $0.id == k } ?? all.first { $0.title.lowercased() == k } ?? { let m = all.filter { $0.title.lowercased().contains(k) }; return m.count == 1 ? m[0] : nil }() }
    /// For the AI.
    public var list: String { all.isEmpty ? "Nothing is scheduled." : (paused ? "Everything is paused in Settings.\n" : "") + all.map { "- \($0.id): \($0.title) (\($0.kind == .remind ? "reminder" : "job")). \(Self.say($0.rule))." + ($0.on ? $0.next.map { " Next: \(Self.moment($0))." } ?? "" : " Off.") + ($0.trouble.isEmpty ? "" : " \($0.trouble)") }.joined(separator: "\n") }

    // MARK: In plain words

    nonisolated private static func style(_ f: String, _ d: Date) -> String { let x = DateFormatter(); x.locale = Locale(identifier: "en_US_POSIX"); x.dateFormat = f; return x.string(from: d) }
    nonisolated public static func clock(_ d: Date) -> String { style("h:mm a", d) }
    nonisolated public static func moment(_ d: Date, now: Date = Date(), calendar c: Calendar = .current) -> String {
        let days = c.dateComponents([.day], from: c.startOfDay(for: now), to: c.startOfDay(for: d)).day ?? 0
        return (days == 0 ? "today" : days == 1 ? "tomorrow" : days == -1 ? "yesterday" : abs(days) < 7 ? style("EEEE", d) : style("EEEE, MMMM d", d)) + " at " + clock(d)
    }
    nonisolated public static func say(_ r: Routine.Rule, now: Date = Date()) -> String {
        switch r {
        case .once(let d): return "Once, \(moment(d, now: now))"
        case .every(let h): return h == 1 ? "Every hour during the day" : h < 24 ? "Every \(h) hours during the day" : "Every \(h) hours"
        case .daily(let h, let m, let days):
            let t = clock(Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: now) ?? now), n = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"], s = Set(days)
            if s.isEmpty || s.count == 7 { return "Every day at \(t)" }
            if s == [2, 3, 4, 5, 6] { return "Every weekday at \(t)" }
            if s == [1, 7] { return "Every Saturday and Sunday at \(t)" }
            let w = s.sorted().map { n[$0 - 1] }; return "Every \(w.count == 1 ? w[0] : w.dropLast().joined(separator: ", ") + " and " + w.last!) at \(t)"
        }
    }

    // MARK: From the AI, and from simple words

    nonisolated public static func rule(at: String, time: String, days: [String], everyHours: Int, now: Date = Date()) -> Routine.Rule? {
        if everyHours > 0 { return .every(hours: min(everyHours, 168)) }
        if !at.isEmpty {
            for f in ["yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm"] { let x = DateFormatter(); x.locale = Locale(identifier: "en_US_POSIX"); x.dateFormat = f; if let d = x.date(from: at) { return .once(d) } }
            return nil
        }
        let p = time.split(separator: ":").compactMap { Int($0) }; guard p.count >= 2, (0..<24).contains(p[0]), (0..<60).contains(p[1]) else { return nil }
        let names = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"], d = days.compactMap { x in names.firstIndex(of: String(x.lowercased().prefix(3))).map { $0 + 1 } }
        return .daily(hour: p[0], minute: p[1], days: d.count == 7 ? [] : Array(Set(d)).sorted())
    }
    /// "Set a timer for ten minutes" shouldn't need an AI, a plan or the internet.
    nonisolated public static func timer(_ s: String) -> (seconds: Double, about: String)? {
        let t = s.lowercased().replacingOccurrences(of: #"[^a-z0-9' ]"#, with: " ", options: .regularExpression).split(separator: " ").joined(separator: " ")
        let n = "(a|an|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty|twenty five|thirty|forty|forty five|fifty|sixty|ninety|half an|[0-9]{1,3})"
        guard let m = t.range(of: "^(hey |okay |ok |um |uh |please |can you |could you |freebird )*(set|start|put on|give me|make)( me)? (a |an )?(new )?(\(n) (second|minute|hour)s? timer|timer (for|of) \(n) (second|minute|hour)s?( and a half)?)( please| now)?( for .{2,40})?$", options: .regularExpression), m == t.startIndex..<t.endIndex,
              let part = t.range(of: "\(n) (second|minute|hour)s?( and a half)?", options: .regularExpression) else { return nil }
        let w = t[part].replacingOccurrences(of: "half an", with: "half_an").replacingOccurrences(of: "twenty five", with: "25").replacingOccurrences(of: "forty five", with: "45").split(separator: " ").map(String.init)
        let num: [String: Double] = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "fifteen": 15, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "ninety": 90, "half_an": 0.5]
        guard w.count >= 2, var v = num[w[0]] ?? Double(w[0]), v > 0 else { return nil }
        if t[part].hasSuffix("and a half") { v += 0.5 }
        let unit = w[1].hasPrefix("hour") ? 3600.0 : w[1].hasPrefix("minute") ? 60 : 1, secs = v * unit; guard secs >= 5, secs <= 24 * 3600 else { return nil }
        let rest = t[part.upperBound...], about = rest.range(of: "^( timer)?( please| now)? for ", options: .regularExpression).map { String(rest[$0.upperBound...]) } ?? ""
        return (secs, about.replacingOccurrences(of: "^(the|my) ", with: "", options: .regularExpression))
    }
    nonisolated public static func length(_ s: Double) -> String { let n = s >= 3600 ? s / 3600 : s >= 60 ? s / 60 : s, u = s >= 3600 ? "hour" : s >= 60 ? "minute" : "second", x = n == n.rounded() ? "\(Int(n))" : "\(n)"; return "\(x) \(u)\(n == 1 ? "" : "s")" }
}
