import Foundation

/// Sorts files in one go instead of dragging them around one by one. It can only move, rename and make folders:
/// there is no way to delete or replace anything here, and every batch can be put back.
public enum Tidy {
    public struct Move: Codable, Equatable { public var from: String, to: String; public init(from: String, to: String) { self.from = from; self.to = to } }
    struct Batch: Codable { var moves: [Move], folders: [String] }
    private static let fm = FileManager.default
    /// Changed only by the tester.
    nonisolated(unsafe) public static var home = NSHomeDirectory()
    nonisolated(unsafe) public static var record = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Freebird/moves.json")

    /// Their own files only: inside the home folder, nothing hidden, nothing inside Library or an app.
    static func full(_ p: String) -> String? {
        var s = p.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("~/") { s = String(s.dropFirst(2)) } else if s == "~" || s == "Home" { s = "" } else if s.hasPrefix("Home/") { s = String(s.dropFirst(5)) } else if s.hasPrefix(home + "/") { s = String(s.dropFirst(home.count + 1)) } else if s.hasPrefix("/") { return nil }
        for n in ["iCloud Drive/", "iCloud/"] where s.hasPrefix(n) || s + "/" == n { s = "Library/Mobile Documents/com~apple~CloudDocs/" + s.dropFirst(n.count) }
        let u = URL(fileURLWithPath: home).appending(path: s).standardizedFileURL
        // Follow links, so a link inside home can't lead somewhere else.
        var there = u; var tail: [String] = []
        while !fm.fileExists(atPath: there.path), there.path.count > 1 { tail.insert(there.lastPathComponent, at: 0); there.deleteLastPathComponent() }
        let real = tail.reduce(there.resolvingSymlinksInPath()) { $0.appending(path: $1) }.path, base = URL(fileURLWithPath: home).resolvingSymlinksInPath().path
        guard real == base || real.hasPrefix(base + "/") else { return nil }
        let parts = real.dropFirst(base.count).split(separator: "/").map(String.init)
        let cloud = parts.starts(with: ["Library", "Mobile Documents", "com~apple~CloudDocs"])
        guard !parts.contains(where: { $0.hasPrefix(".") }), cloud || parts.first != "Library", !parts.dropLast().contains(where: { ["app", "photoslibrary", "musiclibrary", "bundle"].contains(($0 as NSString).pathExtension.lowercased()) }) else { return nil }
        return u.path
    }
    static func short(_ p: String) -> String {
        let r = p.hasPrefix(home + "/") ? String(p.dropFirst(home.count + 1)) : p == home ? "" : p, c = "Library/Mobile Documents/com~apple~CloudDocs"
        return r == c ? "iCloud Drive" : r.hasPrefix(c + "/") ? "iCloud Drive" + r.dropFirst(c.count) : r
    }

    public static func list(_ folder: String, limit: Int = 400) -> String {
        guard let p = full(folder) else { return "That folder is off limits." }
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .contentModificationDateKey, .fileSizeKey]
        guard let all = try? fm.contentsOfDirectory(at: URL(fileURLWithPath: p), includingPropertiesForKeys: keys, options: .skipsHiddenFiles) else {
            return fm.fileExists(atPath: p) ? "This Mac hasn't allowed Freebird into that folder yet. A box may have come up asking. Tell them it's fine to click Allow." : "There is no folder called \(folder)."
        }
        let f = DateFormatter(); f.dateFormat = "MMM d, yyyy"
        let rows = all.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }.prefix(limit).map { u -> String in
            let v = try? u.resourceValues(forKeys: Set(keys)), dir = v?.isDirectory == true && v?.isPackage != true
            let inside = dir ? ((try? fm.contentsOfDirectory(atPath: u.path).filter { !$0.hasPrefix(".") }.count) ?? 0) : 0
            return "\(u.lastPathComponent)\(dir ? "/  (folder, \(inside) inside)" : "")  \(v?.contentModificationDate.map(f.string) ?? "")" + (dir ? "" : "  \(ByteCountFormatter.string(fromByteCount: Int64(v?.fileSize ?? 0), countStyle: .file))")
        }
        return "\(short(p).isEmpty ? "Home" : short(p)): \(all.count) things" + (all.count > limit ? " (first \(limit) shown)" : "") + "\n" + rows.joined(separator: "\n")
    }

    /// Moves what it safely can, and says plainly what it left alone.
    public static func move(_ want: [Move]) -> (report: String, places: [(folder: String, count: Int)], moved: Int, into: [String: Int]) {
        var batch = Batch(moves: [], folders: []), left: [String] = [], places: [(String, Int)] = [], into: [String: Int] = [:]
        for m in want.prefix(1000) {
            let name = (m.from as NSString).lastPathComponent
            guard let a = full(m.from), var b = full(m.to), !short(a).isEmpty, !["Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music", "Library", "Applications", "Public"].contains(short(a)) else { left.append("\(name) (off limits)"); continue }
            guard fm.fileExists(atPath: a) else { left.append("\(name) (not found)"); continue }
            // "Put it in this folder" and "call it this" both work.
            var dir: ObjCBool = false
            if m.to.hasSuffix("/") || (fm.fileExists(atPath: b, isDirectory: &dir) && dir.boolValue && a != b) { b = (b as NSString).appendingPathComponent(name) }
            if a == b { continue }
            guard !(b + "/").hasPrefix(a + "/") else { left.append("\(name) (can't go inside itself)"); continue }
            // A changed ending can stop a file from opening, so keep the original one.
            let was = (a as NSString).pathExtension; if !was.isEmpty, (b as NSString).pathExtension.lowercased() != was.lowercased() { b += "." + was }
            let parent = (b as NSString).deletingLastPathComponent
            var missing: [String] = [], up = parent; while !fm.fileExists(atPath: up) { missing.insert(up, at: 0); up = (up as NSString).deletingLastPathComponent }
            do {
                if !missing.isEmpty { try fm.createDirectory(atPath: parent, withIntermediateDirectories: true); batch.folders += missing }
                if a.lowercased() != b.lowercased() {       // never replace: "Flyer.pdf" becomes "Flyer 2.pdf"
                    let ext = (b as NSString).pathExtension, stem = ext.isEmpty ? b : String(b.dropLast(ext.count + 1)); var n = 2
                    while fm.fileExists(atPath: b) { b = "\(stem) \(n)" + (ext.isEmpty ? "" : "." + ext); n += 1 }
                }
                try fm.moveItem(atPath: a, toPath: b); batch.moves.append(.init(from: a, to: b))
                let f = (parent as NSString).lastPathComponent; into[parent, default: 0] += 1
                if let i = places.firstIndex(where: { $0.0 == f }) { places[i].1 += 1 } else { places.append((f, 1)) }
            } catch { left.append("\(name) (\(error.localizedDescription))") }
        }
        if !batch.moves.isEmpty || !batch.folders.isEmpty { save(load() + [batch]) }
        let r = "Moved \(batch.moves.count)." + (batch.folders.isEmpty ? "" : " Made \(batch.folders.count) folders.") + (left.isEmpty ? " Nothing was left out." : " Left alone: " + left.prefix(40).joined(separator: "; ") + ".") + " They can say undo to put it all back."
        return (r, places, batch.moves.count, into)
    }
    private static func load() -> [Batch] { (try? Data(contentsOf: record)).flatMap { try? JSONDecoder().decode([Batch].self, from: $0) } ?? [] }
    private static func save(_ b: [Batch]) {
        try? fm.createDirectory(at: record.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(Array(b.suffix(20))).write(to: record, options: .atomic); try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: record.path)
    }
    public static var canUndo: Bool { !load().isEmpty }
    /// Puts the latest batches back exactly, newest first, and clears away the folders it made if they are empty.
    public static func undo(batches: Int = 1) -> String {
        var all = load(); guard !all.isEmpty else { return "There is nothing to put back." }
        var back = 0, stuck: [String] = []
        for _ in 0..<max(1, batches) {
            guard let b = all.popLast() else { break }
            for m in b.moves.reversed() {
                if fm.fileExists(atPath: m.to), !fm.fileExists(atPath: m.from) || m.from.lowercased() == m.to.lowercased() {
                    try? fm.createDirectory(atPath: (m.from as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
                    do { try fm.moveItem(atPath: m.to, toPath: m.from); back += 1 } catch { stuck.append((m.to as NSString).lastPathComponent) }
                } else { stuck.append((m.to as NSString).lastPathComponent) }
            }
            for f in b.folders.reversed() {     // only if nothing is left in it
                let inside = ((try? fm.contentsOfDirectory(atPath: f)) ?? ["?"]).filter { $0 != ".DS_Store" }
                if inside.isEmpty { try? fm.removeItem(atPath: f) }
            }
        }
        save(all)
        return "Put back \(back)." + (stuck.isEmpty ? " Everything is where it was." : " These had been moved or changed since, so I left them: " + stuck.prefix(20).joined(separator: ", ") + ".")
    }
}
