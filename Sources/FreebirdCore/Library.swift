import AppKit
import CryptoKit
import PDFKit
import Vision

/// For big, old, messy folders: sees the whole thing at once, finds copies, and reads inside files without opening any app.
/// All of it happens on this Mac. It only looks.
public enum Library {
    private static let fm = FileManager.default
    static let editable: Set = ["pages", "docx", "doc", "key", "pptx", "ppt", "numbers", "xlsx", "xls", "psd", "ai", "indd", "pub", "rtf", "txt", "sketch", "afdesign", "svg"]
    public struct Item { public let path: String, size: Int, date: Date, away: Bool; public var name: String { (path as NSString).lastPathComponent }; public var ext: String { (path as NSString).pathExtension.lowercased() } }

    /// Every file under a folder. Files kept only in iCloud are listed but never downloaded.
    static func walk(_ folder: String, most: Int = 60_000) -> [Item]? {
        guard let root = Tidy.full(folder), fm.fileExists(atPath: root) else { return nil }
        let keys: [URLResourceKey] = [.isRegularFileKey, .isPackageKey, .fileSizeKey, .totalFileSizeKey, .contentModificationDateKey]
        guard let e = fm.enumerator(at: URL(fileURLWithPath: root), includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return nil }
        // The system may answer with the folder's real address (/private/var for /var), so work from both.
        let real = realpath(root, nil).map { p in defer { free(p) }; return String(cString: p) } ?? root
        func ours(_ p: String) -> String { for r in [root, real] where p.hasPrefix(r + "/") { return root + p.dropFirst(r.count) }; return p }
        var out: [Item] = []
        for case let u as URL in e {
            guard out.count < most, let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true || v.isPackage == true else { continue }
            var s = stat(); let away = lstat(u.path, &s) == 0 && s.st_flags & UInt32(SF_DATALESS) != 0
            out.append(Item(path: Tidy.short(ours(u.path)), size: v.fileSize ?? v.totalFileSize ?? 0, date: v.contentModificationDate ?? .distantPast, away: away))
        }
        return out
    }
    /// One page that describes thousands of files: what is in each folder, how much, what kind, and from when.
    public static func survey(_ folder: String) -> String {
        guard let all = walk(folder), let root = Tidy.full(folder).map(Tidy.short) else { return "I can't look in there." }
        let y = DateFormatter(); y.dateFormat = "yyyy"
        func about(_ i: [Item]) -> String {
            let k = Dictionary(grouping: i, by: \.ext).mapValues(\.count).sorted { $0.value > $1.value }.prefix(4).map { "\($0.value) \($0.key.isEmpty ? "other" : $0.key)" }.joined(separator: ", ")
            let d = i.map(\.date).filter { $0 > .distantPast }; return "\(i.count) files (\(k))" + (d.isEmpty ? "" : ", \(y.string(from: d.min()!))-\(y.string(from: d.max()!))")
        }
        var groups: [String: [Item]] = [:], loose: [Item] = []
        for i in all { let r = i.path.dropFirst(root.isEmpty ? 0 : root.count + 1), p = r.split(separator: "/"); if p.count > 1 { groups[String(p[0]), default: []].append(i) } else { loose.append(i) } }
        let folders = ((try? fm.contentsOfDirectory(atPath: Tidy.full(folder)!)) ?? []).filter { n in var d: ObjCBool = false; return !n.hasPrefix(".") && fm.fileExists(atPath: Tidy.full(folder)! + "/" + n, isDirectory: &d) && d.boolValue && !(NSWorkspace.shared.isFilePackage(atPath: Tidy.full(folder)! + "/" + n)) }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        var out = "\(root.isEmpty ? "Home" : root): \(all.count) files in \(folders.count) folders, \(loose.count) loose. \(all.filter(\.away).count) are only in iCloud (they can be moved and renamed, but not read).\n"
        for f in folders.prefix(400) { out += "\(f)/  \(groups[f].map(about) ?? "empty")\n" }
        if !loose.isEmpty { out += "Loose: " + loose.prefix(60).map(\.name).joined(separator: "; ") + (loose.count > 60 ? "; and \(loose.count - 60) more" : "") }
        return String(out.prefix(24_000))
    }

    static func plainName(_ n: String) -> String {
        var s = (n as NSString).deletingPathExtension.lowercased()
        // Not a plain number at the end: "Deal 1" and "Deal 2" are two different deals.
        for p in [#"\s*\(\d+\)$"#, #"\s+copy(\s*\d+)?$"#, #"[\s_-]+(final|v\d+|rev\d*|edited|new|old)+$"#] { s = s.replacingOccurrences(of: p, with: "", options: .regularExpression) }
        return s.replacingOccurrences(of: #"[^a-z0-9]+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    private static func print(_ path: String) -> String? {      // the file's fingerprint
        guard let h = try? FileHandle(forReadingFrom: URL(fileURLWithPath: path)) else { return nil }; defer { try? h.close() }
        var s = SHA256(); while let d = try? h.read(upToCount: 1 << 20), !d.isEmpty { s.update(data: d) }
        return s.finalize().map { String(format: "%02x", $0) }.joined()
    }
    /// Which one to keep: the editable one, then one that isn't named like a copy or filed away as old, then the newest.
    public static func best(_ g: [Item]) -> Item { g.min { a, b in
        let x = editable.contains(a.ext), y = editable.contains(b.ext); if x != y { return x }
        func spare(_ i: Item) -> Int {
            let n = (i.name as NSString).deletingPathExtension
            return (n.range(of: #"(\(\d+\)|\bcopy(\s*\d+)?|\bagain)$"#, options: [.regularExpression, .caseInsensitive]) != nil ? 2 : 0) + ((i.path as NSString).deletingLastPathComponent.range(of: #"(^|/)[^/]*\b(old|archive|backup|duplicates?|trash)\b"#, options: [.regularExpression, .caseInsensitive]) != nil ? 1 : 0)
        }
        if spare(a) != spare(b) { return spare(a) < spare(b) }
        if abs(a.date.timeIntervalSince(b.date)) > 86400 { return a.date > b.date }
        return a.name.count < b.name.count }! }
    public static func copies(_ folder: String) -> (same: [[Item]], alike: [[Item]])? {
        guard let all = walk(folder) else { return nil }
        var same: [[Item]] = [], taken = Set<String>()
        for (size, g) in Dictionary(grouping: all, by: \.size) where g.count > 1 && size > 0 {
            var prints: [String: [Item]] = [:]
            for i in g { if !i.away, size < 400_000_000, let p = print((Tidy.full(i.path) ?? "")) { prints[p, default: []].append(i) } }
            for s in prints.values where s.count > 1 { same.append(s); s.forEach { taken.insert($0.path) } }
        }
        // Not identical, but the same thing by name: other formats, "copy", "final", "(1)". For a person to decide.
        let alike = Dictionary(grouping: all.filter { !taken.contains($0.path) && plainName($0.name).count > 3 }) { (($0.path as NSString).deletingLastPathComponent) + "|" + plainName($0.name) }.values.filter { $0.count > 1 }
        return (same.sorted { $0[0].path < $1[0].path }, alike.sorted { $0[0].path < $1[0].path })
    }
    public static func duplicates(_ folder: String) -> String {
        guard let c = copies(folder) else { return "I can't look in there." }
        func line(_ g: [Item]) -> String { let k = best(g); return "keep \(k.path) | copies: " + g.filter { $0.path != k.path }.map(\.path).joined(separator: " ; ") }
        var out = "Exactly the same inside: \(c.same.count) groups, \(c.same.reduce(0) { $0 + $1.count - 1 }) extra copies.\n" + c.same.prefix(120).map(line).joined(separator: "\n")
        out += "\n\nAlike by name but not the same inside (\(c.alike.count) groups; look before deciding):\n" + c.alike.prefix(80).map(line).joined(separator: "\n")
        return String(out.prefix(26_000)) + "\nTo clear extras, use move_files to put them in one folder called \"Duplicates to check\" beside the rest. Never the one to keep."
    }

    /// The words inside a file, without opening its app. Reads pictures and scans too.
    static func words(_ path: String, most: Int = 6000) -> String? {
        let u = URL(fileURLWithPath: path); var s = stat(); guard lstat(path, &s) == 0, s.st_flags & UInt32(SF_DATALESS) == 0 else { return nil }
        func see(_ i: CGImage) -> String {
            let r = VNRecognizeTextRequest(); r.recognitionLevel = .accurate; r.usesLanguageCorrection = true; try? VNImageRequestHandler(cgImage: i).perform([r])
            return (r.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }
        func picture(_ d: CGImageSource?) -> String { d.flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2200, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) }.map(see) ?? "" }
        switch u.pathExtension.lowercased() {
        case "pdf":
            guard let d = PDFDocument(url: u) else { return nil }; var t = ""
            for p in 0..<min(d.pageCount, 12) where t.count < most { t += (d.page(at: p)?.string ?? "") + "\n" }
            // Logos and scans aren't text, so look at the first page as a picture as well.
            if let p = d.page(at: 0), let i = p.thumbnail(of: .init(width: 1700, height: 2200), for: .mediaBox).cgImage(forProposedRect: nil, context: nil, hints: nil) { t += see(i) }
            return String(t.prefix(most))
        case "png", "jpg", "jpeg", "heic", "tif", "tiff", "gif", "webp": return String(picture(CGImageSourceCreateWithURL(u as CFURL, nil)).prefix(most))
        case "txt", "md", "csv", "rtf", "rtfd", "doc", "docx", "html", "htm", "odt": return (try? NSAttributedString(url: u, options: [:], documentAttributes: nil)).map { String($0.string.prefix(most)) } ?? (try? String(contentsOf: u, encoding: .utf8)).map { String($0.prefix(most)) }
        case "pages", "key", "numbers":     // Apple keeps a picture of the first page inside
            for n in ["preview.jpg", "QuickLook/Thumbnail.jpg", "QuickLook/Preview.pdf"] {
                let inside = u.appending(path: n); if fm.fileExists(atPath: inside.path) { return words(inside.path, most: most) }
                let p = Process(), o = Pipe(); p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip"); p.arguments = ["-p", path, n]; p.standardOutput = o; p.standardError = FileHandle.nullDevice
                guard (try? p.run()) != nil else { continue }; let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
                if d.count > 500, n.hasSuffix("jpg") { return String(picture(CGImageSourceCreateWithData(d as CFData, nil)).prefix(most)) }
            }
            return nil
        default: return nil
        }
    }
    public static func read(_ paths: [String]) -> String {
        paths.prefix(12).map { p in
            guard let f = Tidy.full(p), fm.fileExists(atPath: f) else { return "## \(p)\nNot found." }
            return "## \(p)\n" + (words(f, most: max(700, 9000 / max(1, paths.count))).map { $0.isEmpty ? "(no words in it)" : Safety.scrub($0) } ?? "(kept only in iCloud, or not a kind that can be read)")
        }.joined(separator: "\n\n")
    }
    /// Files that mention something, in the name or inside, such as an old company name on a flyer.
    public static func mentions(_ folder: String, _ want: [String], seconds: Double = 75) -> String {
        guard let all = walk(folder) else { return "I can't look in there." }
        func plain(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
        let w = want.map(plain).filter { $0.count > 2 }, end = Date().addingTimeInterval(seconds); guard !w.isEmpty else { return "Say which words to look for." }
        var hits: [String] = [], looked = 0, skipped = 0
        for i in all {
            if w.contains(where: plain(i.name).contains) { hits.append(i.path + "  (in the name)"); continue }
            if i.away || Date() > end { skipped += 1; continue }
            autoreleasepool { if let t = words((Tidy.full(i.path) ?? ""), most: 40_000) { looked += 1; let q = plain(t); if let m = w.first(where: q.contains) { hits.append(i.path + "  (says \(want[w.firstIndex(of: m)!]) inside\(editable.contains(i.ext) ? ", editable" : ""))") } } }
        }
        return "Found \(hits.count). Read inside \(looked) files" + (skipped > 0 ? "; \(skipped) not read yet (only in iCloud, or out of time). Do one smaller folder at a time to get them all" : "") + ".\n" + hits.prefix(300).joined(separator: "\n")
    }
}
