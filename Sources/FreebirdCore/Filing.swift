import AppKit
import ApplicationServices

/// Remembers where everything went: what it made, saved or put away. So nobody has to go looking, and it can always say where something is.
@MainActor
public final class Filing: ObservableObject {
    public enum Kind: String, Codable { case made, saved, moved }
    public struct Item: Codable, Identifiable, Equatable {
        public let id: UUID, kind: Kind, what: String, count: Int, when: Date
        /// Where it was put, and a way to find it even after they rename it or move it.
        let path: String, mark: Data?
    }
    @Published public private(set) var all: [Item] = []
    /// The last thing filed in the job on the card.
    @Published public internal(set) var latest: Item?
    private let file: URL
    init(_ folder: URL) { file = folder.appending(path: "filed.json"); all = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Item].self, from: $0) } ?? [] }

    public func add(_ kind: Kind, _ what: String, at u: URL, count: Int = 1) {
        let i = Item(id: UUID(), kind: kind, what: Safety.scrub(String(what.prefix(120))), count: count, when: Date(), path: u.standardizedFileURL.path, mark: try? u.bookmarkData(options: .minimalBookmark))
        all = Array(([i] + all.filter { $0.path != i.path }).prefix(150)); latest = i; save()
    }
    public func forget(_ i: Item) { all.removeAll { $0.id == i.id }; if latest?.id == i.id { latest = nil }; save() }
    private func save() { if let d = try? JSONEncoder().encode(all) { try? d.write(to: file, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) } }

    /// Where it is now. Nothing if they threw it away.
    public func place(_ i: Item) -> URL? {
        if posed || FileManager.default.fileExists(atPath: i.path) { return URL(fileURLWithPath: i.path) }
        var stale = false
        guard let m = i.mark, let u = try? URL(resolvingBookmarkData: m, options: [.withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &stale), FileManager.default.fileExists(atPath: u.path), !u.path.contains("/.Trash/") else { return nil }
        return u
    }
    /// "Documents › Made by Freebird › Saguaro Lane", the folders to click through, for the card.
    nonisolated public static func trail(_ u: URL) -> String { folders(u).joined(separator: " › ") }
    /// The same, to be said out loud.
    nonisolated public static func say(_ u: URL) -> String {
        let f = folders(u); guard let first = f.first else { return "in your home folder" }
        let top = first == "Desktop" ? "on your Desktop" : first == "iCloud Drive" ? "in iCloud Drive" : "in your \(first) folder"
        return top + f.dropFirst().map { ", inside \($0)" }.joined()
    }
    nonisolated private static func folders(_ u: URL) -> [String] {
        var dir: ObjCBool = false; let isFolder = FileManager.default.fileExists(atPath: u.path, isDirectory: &dir) && dir.boolValue && !NSWorkspace.shared.isFilePackage(atPath: u.path)
        let p = Tidy.short(isFolder ? u.path : u.deletingLastPathComponent().path); return p.split(separator: "/").map(String.init)
    }
    /// Opens the folder with it picked out.
    public static func reveal(_ u: URL) { NSWorkspace.shared.activateFileViewerSelecting([u]) }

    /// The file open in someone's front window, as the Mac itself reports it.
    public static func open(in a: NSRunningApplication) -> URL? {
        var w: CFTypeRef?, d: CFTypeRef?
        let e = AXUIElementCreateApplication(a.processIdentifier); AXUIElementSetMessagingTimeout(e, 0.7)
        guard AXUIElementCopyAttributeValue(e, kAXFocusedWindowAttribute as CFString, &w) == .success, let w, AXUIElementCopyAttributeValue(w as! AXUIElement, kAXDocumentAttribute as CFString, &d) == .success, let s = d as? String else { return nil }
        let u = s.hasPrefix("file:") ? URL(string: s) : s.hasPrefix("/") ? URL(fileURLWithPath: s) : nil
        return u.flatMap { $0.isFileURL && FileManager.default.fileExists(atPath: $0.path) ? $0.standardizedFileURL : nil }
    }

    /// For pictures of the app only.
    public func pose() {
        let b = Tidy.home + "/Documents/"; func i(_ k: Kind, _ w: String, _ p: String, _ ago: Double, _ n: Int = 1) -> Item { Item(id: UUID(), kind: k, what: w, count: n, when: Date().addingTimeInterval(-ago * 3600), path: b + p, mark: nil) }
        posed = true; all = [i(.made, "Saturday open house flyer", "Made by Freebird/Saguaro Lane/Flyer.pdf", 1), i(.saved, "Pictures from saguarotitle.example", "Made by Freebird/Saguaro Lane/Pictures/x.jpg", 2, 14), i(.moved, "29 files", "Real Estate/Brokerage/Logos/x", 26, 29)]
    }
    private var posed = false
    // MARK: One folder for each project

    nonisolated static func clean(_ s: String) -> String { String(s.replacingOccurrences(of: #"[/:\\]+"#, with: "-", options: .regularExpression).trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.init(charactersIn: "."))).prefix(60)) }
    /// The folder for a project, using the one that's already there even if it was spelled a little differently.
    nonisolated public static func folder(_ project: String, in base: URL) -> URL {
        let name = clean(project); guard !name.isEmpty else { return base }
        func key(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
        let there = ((try? FileManager.default.contentsOfDirectory(atPath: base.path)) ?? []).first { key($0) == key(name) && !key(name).isEmpty }
        return base.appending(path: there ?? name)
    }
}
