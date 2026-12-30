import AppKit

/// Finds files by name, kind and age through Spotlight, so nobody has to dig through folders. It only looks.
public enum Files {
    public struct Hit { public let url: URL, date: Date? }
    private static let kinds: [String: String] = [
        "screenshot": "kMDItemIsScreenCapture == 1", "picture": "kMDItemContentTypeTree == 'public.image'", "pdf": "kMDItemContentType == 'com.adobe.pdf'",
        "video": "kMDItemContentTypeTree == 'public.movie'", "folder": "kMDItemContentType == 'public.folder'",
        "document": "(kMDItemContentTypeTree == 'public.composite-content' || kMDItemContentTypeTree == 'public.text' || kMDItemContentTypeTree == 'public.spreadsheet' || kMDItemContentTypeTree == 'public.presentation')",
    ]
    private static let places: [String: String] = ["desktop": "Desktop", "downloads": "Downloads", "documents": "Documents", "pictures": "Pictures"]

    public static func find(name: String, kind: String, place: String, limit: Int = 12) -> [Hit] {
        var q = [kinds[kind] ?? ""].filter { !$0.isEmpty }
        for w in name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).prefix(6) { q.append("kMDItemDisplayName == '*\(w)*'cdw") }
        guard !q.isEmpty || places[place] != nil else { return [] }
        if q.isEmpty { q = ["kMDItemDisplayName == '*'"] }
        let home = NSHomeDirectory(), base = places[place].map { home + "/" + $0 } ?? home
        let p = Process(), o = Pipe(); p.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind"); p.arguments = ["-onlyin", base, q.joined(separator: " && ")]; p.standardOutput = o; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [] }
        let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        return String(decoding: d, as: UTF8.self).split(separator: "\n").prefix(800).map(String.init)
            .filter { let r = $0.dropFirst(home.count); return !r.hasPrefix("/Library/") && !r.contains("/.") && !r.contains("/node_modules/") && !r.contains(".app/") }
            .map { let u = URL(fileURLWithPath: $0); return Hit(url: u, date: try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }.prefix(limit).map { $0 }
    }
    static func say(_ h: [Hit]) -> String {
        let f = DateFormatter(); f.dateFormat = "MMM d, yyyy h:mm a"; let home = NSHomeDirectory()
        return h.enumerated().map { i, x in "\(i + 1). \(x.url.lastPathComponent), in \(x.url.deletingLastPathComponent().path.replacingOccurrences(of: home, with: "Home")), changed \(x.date.map(f.string) ?? "?")" }.joined(separator: "\n")
    }
}
