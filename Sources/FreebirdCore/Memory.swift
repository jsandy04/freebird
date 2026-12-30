import Foundation

/// Her memory, in plain text files anyone can open and read.
///   about.md, preferences.md, people.md, howto.md   lasting notes, one per line
///   left-off.md                                     where the last piece of work stopped
///   journal/2026-12-30.md                           what was asked and what happened, by day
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
    private let fm = FileManager.default

    public init(folder: URL? = nil) {
        self.folder = folder ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Freebird/Memory")
        try? fm.createDirectory(at: self.folder.appending(path: "journal"), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    private func read(_ name: String) -> String { (try? String(contentsOf: folder.appending(path: name), encoding: .utf8)) ?? "" }
    private func write(_ name: String, _ s: String) {
        let u = folder.appending(path: name)
        try? s.write(to: u, atomically: true, encoding: .utf8)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: u.path)
    }

    public func notes(_ k: Kind) -> [String] {
        read(k.rawValue + ".md").split(separator: "\n").filter { $0.hasPrefix("- ") }.map { String($0.dropFirst(2)) }
    }
    private func save(_ k: Kind, _ n: [String]) {
        write(k.rawValue + ".md", "# \(k.title)\n\n" + n.map { "- \($0)\n" }.joined())
    }

    @discardableResult
    public func remember(_ fact: String, as k: Kind, replacing old: String? = nil) -> String {
        let f = fact.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        guard !f.isEmpty else { return "Nothing to save." }
        guard !Safety.looksSecret(f) else { return "Not saved: that looks like a password or an account number. Never store those." }
        var n = notes(k)
        if let old, !old.trimmingCharacters(in: .whitespaces).isEmpty {
            let hits = n.filter { $0.localizedCaseInsensitiveContains(old) }
            // Several notes can mention the same person, so never wipe more than the one being corrected.
            if hits.count > 1 { return "Not saved: \(hits.count) notes match \"\(old)\". Use more of the exact words of the one to replace: " + hits.map { "\"\($0)\"" }.joined(separator: "; ") }
            n.removeAll { hits.contains($0) }
        }
        if n.contains(where: { $0.caseInsensitiveCompare(f) == .orderedSame }) { return "Already saved." }
        n.append(f); save(k, n)
        return "Saved."
    }
    @discardableResult
    public func forget(_ text: String) -> Int {
        guard text.trimmingCharacters(in: .whitespaces).count > 2 else { return 0 }
        var gone = 0
        for k in Kind.allCases {
            let n = notes(k), kept = n.filter { !$0.localizedCaseInsensitiveContains(text) }
            if kept.count != n.count { gone += n.count - kept.count; save(k, kept) }
        }
        return gone
    }

    public var leftOff: String { read("left-off.md").trimmingCharacters(in: .whitespacesAndNewlines) }
    public func setLeftOff(_ s: String) { write("left-off.md", Safety.scrub(s) + "\n") }
    public var leftOffDate: Date? {
        (try? fm.attributesOfItem(atPath: folder.appending(path: "left-off.md").path))?[.modificationDate] as? Date
    }

    private static func stamp(_ f: String, _ d: Date) -> String {
        let x = DateFormatter(); x.locale = Locale(identifier: "en_US_POSIX"); x.dateFormat = f; return x.string(from: d)
    }
    public func log(asked: String, result: String, at d: Date = Date()) {
        let name = "journal/\(Self.stamp("yyyy-MM-dd", d)).md"
        var s = read(name)
        if s.isEmpty { s = "# \(Self.stamp("EEEE, MMMM d, yyyy", d))\n" }
        func line(_ t: String) -> String { Safety.scrub(t.replacingOccurrences(of: "\n", with: " ")) }
        s += "\n**\(Self.stamp("h:mm a", d))** \(line(asked))\n→ \(line(result))\n"
        write(name, s)
    }

    /// Finds notes and past work by word. Newest days first.
    public func search(_ q: String, limit: Int = 12) -> [String] {
        let want = q.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 }
        guard !want.isEmpty else { return [] }
        var hits: [(Int, String)] = []
        func score(_ t: String) -> Int { let l = t.lowercased(); return want.filter(l.contains).count }
        for k in Kind.allCases { for n in notes(k) { let s = score(n); if s > 0 { hits.append((s * 10, n)) } } }
        let days = ((try? fm.contentsOfDirectory(atPath: folder.appending(path: "journal").path)) ?? []).filter { $0.hasSuffix(".md") }.sorted(by: >)
        for (i, day) in days.prefix(180).enumerated() {
            for b in read("journal/" + day).components(separatedBy: "\n\n").dropFirst() {
                let s = score(b); if s > 0 { hits.append((s * 10 - min(i, 9), "\(day.dropLast(3)): \(b.replacingOccurrences(of: "\n", with: " "))")) }
            }
        }
        return hits.sorted { $0.0 > $1.0 }.prefix(limit).map(\.1)
    }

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
            let n = notes(k).suffix(maxPerKind)
            if !n.isEmpty { s += "\n\(k.title):\n" + n.map { "- \($0)" }.joined(separator: "\n") + "\n" }
        }
        if !leftOff.isEmpty, let d = leftOffDate { s += "\nWhere you two left off (\(Self.stamp("EEEE, MMM d, h:mm a", d))): \(leftOff)\n" }
        return s.isEmpty ? "\nNothing yet. You are just getting to know each other.\n" : s
    }
    public var isNew: Bool { Kind.allCases.allSatisfy { notes($0).isEmpty } }
}
