import Foundation

/// A small log of what the app did (never what was said), and a report someone can choose to share with whoever helps them.
public enum Report {
    private static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Freebird")
    private static var file: URL { folder.appending(path: "log.txt") }
    private static let line = DispatchQueue(label: "freebird.log")
    public static func note(_ s: String) {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "MMM d HH:mm:ss"; let l = f.string(from: Date()) + "  " + Safety.scrub(String(s.prefix(340))).replacingOccurrences(of: "\n", with: " ") + "\n"
        line.async {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var d = (try? Data(contentsOf: file)) ?? Data(); if d.count > 300_000 { d = d.suffix(150_000) }
            d.append(Data(l.utf8)); try? d.write(to: file, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        }
    }
    /// The name they gave their Mac, and which one it is. Enough to know who to call back.
    static var mac: String {
        var n = 0; sysctlbyname("hw.model", nil, &n, nil, 0); var b = [CChar](repeating: 0, count: max(1, n)); sysctlbyname("hw.model", &b, &n, nil, 0)
        return "\(Host.current().localizedName ?? "a Mac") (\(String(decoding: b.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)))"
    }
    /// Everything in a report, exactly as it is sent: their own words, then what was asked and answered lately, then what the app did.
    public static func text(_ m: Memory, version: String, words: String = "", history: Bool = true) -> String {
        line.sync {}
        let w = words.trimmingCharacters(in: .whitespacesAndNewlines)
        var s = "From: \(mac)\nWhen: \(Date().formatted(date: .abbreviated, time: .shortened)) \(TimeZone.current.abbreviation() ?? "")\nFreebird \(version), macOS \(ProcessInfo.processInfo.operatingSystemVersionString.replacingOccurrences(of: "Version ", with: "")), \(Int((Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824).rounded())) GB\n\n"
        if !w.isEmpty { s += "---- In their own words ----\n" + Safety.scrub(String(w.prefix(8000))) + "\n\n" }
        guard history else { return s }
        s += "---- What was said ----\n"
        let days = ((try? FileManager.default.contentsOfDirectory(atPath: m.folder.appending(path: "journal").path)) ?? []).filter { $0.hasSuffix(".md") }.sorted().suffix(3)
        for d in days { s += ((try? String(contentsOf: m.folder.appending(path: "journal/" + d), encoding: .utf8)) ?? "") + "\n" }
        return s + "\n---- What the app did ----\n" + ((try? String(contentsOf: file, encoding: .utf8)) ?? "").suffix(160_000)
    }
    /// For sharing it some other way.
    public static func save(_ m: Memory, version: String, words: String = "", history: Bool = true) throws -> URL {
        let out = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0].appending(path: "Freebird report.txt")
        try text(m, version: version, words: words, history: history).write(to: out, atomically: true, encoding: .utf8); return out
    }
}
