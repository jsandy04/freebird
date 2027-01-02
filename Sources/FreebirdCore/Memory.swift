import Foundation

/// Her memory, in plain text files anyone can open and read.
///   about.md, preferences.md, people.md, howto.md   lasting notes, one per line
///   left-off.md                                     where the last piece of work stopped
///   journal/2026-12-30.md                           what was asked and what happened, by day
///   knowhow/                                       short routes through jobs that took some doing
public final class Memory {
    public enum Kind: String, CaseIterable {
        case about, preferences, people, howto
        public var title: String {
            switch self {
            case .about: return "About you"
            case .preferences: return "How you like things"
            case .people: return "People and places"
            case .howto: return "How to do things"
            }
        }
    }
    public let folder: URL
    public let knowHow: KnowHow
    private let fm = FileManager.default

    public init(folder: URL? = nil) {
        self.folder = folder ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Freebird/Memory")
        knowHow = KnowHow(folder: self.folder.appending(path: "knowhow"))
        knowHow.people = { [weak self] in self?.vocabulary ?? [] }
        try? fm.createDirectory(at: self.folder.appending(path: "journal"), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    private func read(_ name: String) -> String { (try? String(contentsOf: folder.appending(path: name), encoding: .utf8)) ?? "" }
    private func write(_ name: String, _ s: String) {
        let u = folder.appending(path: name)
        try? s.write(to: u, atomically: true, encoding: .utf8)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: u.path)
    }

    /// One fact, and the day it was saved. Something true in December may not be in March, and the day is the only way to tell.
    struct Note { var text: String, day: String }
    func dated(_ k: Kind) -> [Note] {
        read(k.rawValue + ".md").split(separator: "\n").filter { $0.hasPrefix("- ") }.map { l in
            let t = String(l.dropFirst(2)); guard let r = t.range(of: #" \[\d{4}-\d{2}-\d{2}\]$"#, options: .regularExpression) else { return Note(text: t, day: "") }
            return Note(text: String(t[..<r.lowerBound]), day: String(t[r].dropFirst(2).dropLast()))
        }
    }
    public func notes(_ k: Kind) -> [String] { dated(k).map(\.text) }
    private func save(_ k: Kind, _ n: [Note]) {
        write(k.rawValue + ".md", "# \(k.title)\n\n" + n.map { "- \($0.text)\($0.day.isEmpty ? "" : " [\($0.day)]")\n" }.joined())
    }

    @discardableResult
    public func remember(_ fact: String, as k: Kind, replacing old: String? = nil, at d: Date = Date()) -> String {
        let f = fact.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        guard !f.isEmpty else { return "Nothing to save." }
        guard !Safety.looksSecret(f) else { return "Not saved: that looks like a password or an account number. Never store those." }
        var n = dated(k)
        if let old, !old.trimmingCharacters(in: .whitespaces).isEmpty {
            let hits = n.filter { $0.text.localizedCaseInsensitiveContains(old) }.map(\.text)
            // Several notes can mention the same person, so never wipe more than the one being corrected.
            if hits.count > 1 { return "Not saved: \(hits.count) notes match \"\(old)\". Use more of the exact words of the one to replace: " + hits.map { "\"\($0)\"" }.joined(separator: "; ") }
            n.removeAll { hits.contains($0.text) }
        }
        if n.contains(where: { $0.text.caseInsensitiveCompare(f) == .orderedSame }) { return "Already saved." }
        n.append(Note(text: f, day: Self.stamp("yyyy-MM-dd", d))); save(k, n)
        return "Saved."
    }
    @discardableResult
    public func forget(_ text: String) -> Int {
        guard text.trimmingCharacters(in: .whitespaces).count > 2 else { return 0 }
        var gone = 0
        for k in Kind.allCases {
            let n = dated(k), kept = n.filter { !$0.text.localizedCaseInsensitiveContains(text) }
            if kept.count != n.count { gone += n.count - kept.count; save(k, kept) }
        }
        return gone
    }

    public var leftOff: String { read("left-off.md").trimmingCharacters(in: .whitespacesAndNewlines) }
    public func setLeftOff(_ s: String) { write("left-off.md", Safety.scrub(s) + "\n") }
    public var leftOffDate: Date? {
        (try? fm.attributesOfItem(atPath: folder.appending(path: "left-off.md").path))?[.modificationDate] as? Date
    }

    // MARK: Jobs. Like a handoff note for each thing they have going, so starting something new never loses the last one.

    public struct Job: Codable, Equatable { public var name: String, state: String, next: String, open: Bool, touched: Date }
    public var jobs: [Job] { (try? Data(contentsOf: folder.appending(path: "jobs.json"))).flatMap { try? JSONDecoder().decode([Job].self, from: $0) } ?? [] }
    public func setJob(_ name: String, state: String, next: String, open: Bool, at d: Date = Date()) {
        let n = Safety.scrub(name.trimmingCharacters(in: .whitespacesAndNewlines)); guard !n.isEmpty else { return }
        func key(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
        var all = jobs.filter { key($0.name) != key(n) && ($0.open || d.timeIntervalSince($0.touched) < 90 * 86400) }
        all.append(Job(name: n, state: Safety.scrub(state), next: Safety.scrub(next), open: open, touched: d))
        all = Array(all.sorted { $0.touched > $1.touched }.prefix(40))
        if let o = try? JSONEncoder().encode(all) { let u = folder.appending(path: "jobs.json"); try? o.write(to: u, options: .atomic); try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: u.path) }
    }
    /// Everything from one day, or the days they were last here if nothing happened then.
    public func day(_ iso: String) -> String {
        let t = read("journal/\(iso).md"); if !t.isEmpty { return String(t.suffix(9000)) }
        let days = ((try? fm.contentsOfDirectory(atPath: folder.appending(path: "journal").path)) ?? []).filter { $0.hasSuffix(".md") }.map { String($0.dropLast(3)) }.sorted(by: >)
        return "Nothing from that day." + (days.isEmpty ? "" : " They used you on: " + days.prefix(12).joined(separator: ", ") + ".")
    }
    public struct Line: Identifiable, Equatable {
        public let id = UUID(), day: String, time: String, asked: String, said: String
        public init(day: String, time: String, asked: String, said: String) { self.day = day; self.time = time; self.asked = asked; self.said = said }
    }
    /// What was said on the last few days they talked, oldest first, for reading back.
    public func talk(days: Int = 3) -> [Line] {
        let all = ((try? fm.contentsOfDirectory(atPath: folder.appending(path: "journal").path)) ?? []).filter { $0.hasSuffix(".md") }.sorted().suffix(days)
        return all.flatMap { f -> [Line] in
            var day = "", time = "", asked = "", out: [Line] = []
            for l in read("journal/" + f).components(separatedBy: "\n") {
                if l.hasPrefix("# ") { day = String(l.dropFirst(2)) }
                else if l.hasPrefix("**"), let e = l.range(of: "** ", range: l.index(l.startIndex, offsetBy: 2)..<l.endIndex) { time = String(l[l.index(l.startIndex, offsetBy: 2)..<e.lowerBound]); asked = String(l[e.upperBound...]) }
                else if l.hasPrefix("→ ") { out.append(.init(day: day, time: time, asked: asked, said: String(l.dropFirst(2)))) }
            }
            return out
        }
    }
    /// Someone asked to be waited for. That is a setting the app has now, and as a note it only makes the helper go silent.
    public func takeWaitRule() -> Bool {
        var found = false
        for k in Kind.allCases {
            let n = dated(k), keep = n.filter { $0.text.range(of: #"(?i)(\b(says?|saying|said|hear|word)\b[^.]{0,25}\bdone\b|\bdone\b[^.]{0,40}\b(before|respond|repl|answer|finish))"#, options: .regularExpression) == nil }
            if keep.count != n.count { found = true; save(k, keep) }
        }
        return found
    }

    /// Set by the app when it starts.
    public var version = ""
    private static func stamp(_ f: String, _ d: Date) -> String {
        let x = DateFormatter(); x.locale = Locale(identifier: "en_US_POSIX"); x.dateFormat = f; return x.string(from: d)
    }
    public func log(asked: String, result: String, did: [String] = [], at d: Date = Date()) {
        let name = "journal/\(Self.stamp("yyyy-MM-dd", d)).md"
        var s = read(name)
        if s.isEmpty { s = "# \(Self.stamp("EEEE, MMMM d, yyyy", d))\n" }
        // Which version said it, so a report never blames today's for something an older one did.
        let mark = "(Freebird \(version))"
        if !version.isEmpty, s.components(separatedBy: "\n").last(where: { $0.hasPrefix("(Freebird ") }) != mark { s += "\n\(mark)\n" }
        func line(_ t: String) -> String { Safety.scrub(t.replacingOccurrences(of: "\n", with: " ")) }
        s += "\n**\(Self.stamp("h:mm a", d))** \(line(asked))\n→ \(line(result))\n" + (did.isEmpty ? "" : "(did: \(line(did.prefix(8).joined(separator: "; "))))\n")
        write(name, s)
    }

    /// Finds notes and past work by word. Newest days first.
    public func search(_ q: String, limit: Int = 12) -> [String] {
        let want = q.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 }
        guard !want.isEmpty else { return [] }
        var hits: [(Int, String)] = []
        func score(_ t: String) -> Int { let l = t.lowercased(); return want.filter(l.contains).count }
        for k in Kind.allCases { for n in dated(k) { let s = score(n.text); if s > 0 { hits.append((s * 10, n.text + (n.day.isEmpty ? "" : " (saved \(n.day))"))) } } }
        let days = ((try? fm.contentsOfDirectory(atPath: folder.appending(path: "journal").path)) ?? []).filter { $0.hasSuffix(".md") }.sorted(by: >)
        for (i, day) in days.prefix(180).enumerated() {
            for b in read("journal/" + day).components(separatedBy: "\n\n").dropFirst() where !b.hasPrefix("(Freebird ") {
                let s = score(b); if s > 0 { hits.append((s * 10 - min(i, 9), "\(day.dropLast(3)): \(b.replacingOccurrences(of: "\n", with: " "))")) }
            }
        }
        return hits.sorted { $0.0 > $1.0 }.prefix(limit).map(\.1)
    }
    /// For when nothing matched: what they asked lately. Reading down a short list finds what a search for the wrong word can't.
    public func lately(_ most: Int = 15) -> String { talk(days: 14).suffix(most).reversed().map { "- \($0.day.components(separatedBy: ", ").dropFirst().joined(separator: ", ")): \($0.asked.prefix(140))" }.joined(separator: "\n") }

    /// Names and places she uses, given to speech recognition so it spells them right.
    public var vocabulary: [String] {
        var out: [String] = []
        for n in notes(.people) + notes(.about) {
            var run: [String] = []
            for w in n.split(separator: " ").map({ $0.trimmingCharacters(in: .punctuationCharacters) }) + [""] {
                if let c = w.first, c.isUppercase { run.append(w) }
                else { if !run.isEmpty { out.append(run.joined(separator: " ")) }; run = [] }
            }
        }
        return Array(Set(out)).sorted().prefix(100).map { $0 }
    }

    /// What the helper is told at the start of each conversation. Kept short because it is paid for on every step.
    public func briefing(maxPerKind: Int = 40) -> String {
        var s = ""
        for k in Kind.allCases {
            let n = dated(k).suffix(maxPerKind)
            if !n.isEmpty { s += "\n\(k.title):\n" + n.map { "- \($0.text)\($0.day.isEmpty ? "" : " [\($0.day)]")" }.joined(separator: "\n") + "\n" }
        }
        let open = jobs.filter(\.open).prefix(6), done = jobs.filter { !$0.open }.prefix(3)
        if !open.isEmpty { s += "\nJobs they have going, newest first:\n" + open.map { "- \($0.name) (\(Self.stamp("MMM d", $0.touched))): \($0.state)" + ($0.next.isEmpty ? "" : " Next: \($0.next)") }.joined(separator: "\n") + "\n" }
        if !done.isEmpty { s += "\nFinished lately: " + done.map { "\($0.name) (\(Self.stamp("MMM d", $0.touched)))" }.joined(separator: "; ") + "\n" }
        if !leftOff.isEmpty, let d = leftOffDate { s += "\nWhere you two left off (\(Self.stamp("EEEE, MMM d, h:mm a", d))): \(leftOff)\n" }
        return s.isEmpty ? "\nNothing yet. You are just getting to know each other.\n" : s
    }
    public var isNew: Bool { Kind.allCases.allSatisfy { notes($0).isEmpty } }
}
