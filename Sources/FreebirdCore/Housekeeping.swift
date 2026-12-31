import Foundation

/// Freebird cleans up after itself, so nothing slowly fills up someone's Mac. It only ever touches files it made.
public enum Housekeeping {
    private static let fm = FileManager.default
    /// Runs when the app opens and once a day. `app` is Freebird's own folder, `desktop` is where a report may have been left.
    @discardableResult
    public static func tidy(app: URL, desktop: URL, now: Date = Date()) -> Int {
        var gone = 0
        func old(_ u: URL, _ days: Double) -> Bool { ((try? fm.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date).map { now.timeIntervalSince($0) > days * 86400 } ?? false }
        func drop(_ u: URL) { if fm.fileExists(atPath: u.path), (try? fm.removeItem(at: u)) != nil { gone += 1 } }
        // Leftovers of an update: the downloaded copy, the old version, and the little script.
        for (n, days) in [("next", 1.0), ("old", 1.0), ("swap.sh", 0.02)] { let u = app.appending(path: "update/" + n); if old(u, days) { drop(u) } }
        // The daily journal is for picking up where they left off, not forever. What they asked it to remember is kept elsewhere and stays.
        let j = app.appending(path: "Memory/journal")
        for f in ((try? fm.contentsOfDirectory(atPath: j.path)) ?? []) where f.range(of: #"^\d{4}-\d{2}-\d{2}\.md$"#, options: .regularExpression) != nil { let u = j.appending(path: f); if old(u, 180) { drop(u) } }
        // A report is for sending once. It goes away after a week, if it is still the one Freebird made.
        let r = desktop.appending(path: "Freebird report.txt")
        if old(r, 7), let t = try? String(contentsOf: r, encoding: .utf8), t.hasPrefix("Freebird report, version ") || t.hasPrefix("From: ") && t.prefix(400).contains("\nFreebird ") { drop(r) }
        // The working copies of things it made, kept a little over a year so last year's can be done again. The finished files in Documents are theirs and stay.
        for f in ((try? fm.contentsOfDirectory(atPath: app.appending(path: "Making").path)) ?? []) where UUID(uuidString: f) != nil { let u = app.appending(path: "Making/" + f); if old(u, 400) { drop(u) } }
        // The working folder is only for the engine. Nothing in it is theirs.
        for f in ((try? fm.contentsOfDirectory(atPath: app.appending(path: "Work").path)) ?? []) { let u = app.appending(path: "Work/" + f); if old(u, 2) { drop(u) } }
        return gone
    }
    /// How much room all of it takes, for the report.
    public static func size(_ app: URL) -> Int { (fm.enumerator(at: app, includingPropertiesForKeys: [.fileSizeKey])?.allObjects as? [URL] ?? []).reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) } }
}
