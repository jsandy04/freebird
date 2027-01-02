import AppKit
import FreebirdCore

/// Looks for a newer version now and then, gets it ready quietly, and switches over when nobody is in the middle of anything.
@MainActor
final class Keeper {
    private let desk: Desk, busy: () -> Bool
    private var ready: (app: URL, version: String)? { didSet { desk.update = ready?.version } }
    private var checked: Date?, failed = false, loop: Task<Void, Never>?, asked = false
    private let store = UserDefaults.standard
    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    private static let work = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Freebird/update")
    private static let alive = work.appending(path: "alive")
    var on: Bool { get { store.object(forKey: "updatesItself") as? Bool ?? true } set { store.set(newValue, forKey: "updatesItself") } }

    init(desk: Desk, busy: @escaping () -> Bool) { self.desk = desk; self.busy = busy }

    /// For the menu, so anyone can read out what they have.
    var line: String {
        guard !Self.version.isEmpty else { return "Freebird, not a released version" }
        if let r = ready { return "Freebird \(Self.version). \(r.version) is ready" }
        guard let c = checked else { return failed ? "Freebird \(Self.version). Couldn't check for a newer one" : "Freebird \(Self.version)" }
        let f = DateFormatter(); f.doesRelativeDateFormatting = true; f.dateStyle = .short; f.timeStyle = .short
        return "Freebird \(Self.version). " + (failed ? "Last checked " : "The newest, checked ") + f.string(from: c).replacingOccurrences(of: "Today", with: "today").replacingOccurrences(of: "Yesterday", with: "yesterday")
    }
    /// The button on the card and in the menu.
    func updateNow() { guard ready != nil else { now(); return }; if !desk.draftWaiting { desk.typing = false }; desk.note = "I'll be right back, a little better."; desk.shown = true; Task { try? await Task.sleep(for: .seconds(1.2)); if !busy() { switchOver() } else { desk.note = "I'll do it as soon as we finish this."; asked = true } } }

    /// Answers out loud, and goes ahead if there is one, since they asked.
    private func answer(_ asking: String) {
        desk.shown = true; desk.note = "Let me check."
        Task {
            if ready == nil { await look() }
            desk.note = nil
            guard let r = ready else { desk.brain.announce(Self.version.isEmpty ? "This is a test copy of me, so it doesn't update." : failed ? "I'm version \(Self.version). I couldn't check for a newer one just now." : "I'm version \(Self.version), and that's the newest.", about: asking); return }
            desk.brain.announce("There's a newer version of me, \(r.version). I'll switch now and be right back.", about: asking)
            try? await Task.sleep(for: .seconds(1)); let end = Date().addingTimeInterval(12)
            while desk.speaker.isSpeaking, Date() < end { try? await Task.sleep(for: .milliseconds(200)) }
            if !busy() { switchOver() } else { asked = true }
        }
    }

    func start() {
        desk.brain.onVersion = { [weak self] in self?.answer($0) }
        desk.updateNow = { [weak self] in self?.updateNow() }
        Task.detached(priority: .background) {
            let fm = FileManager.default, app = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Freebird"), desk = fm.urls(for: .desktopDirectory, in: .userDomainMask)[0]
            try? await Task.sleep(for: .seconds(60))
            while true { let n = Housekeeping.tidy(app: app, desktop: desk) + Handed.sweep(); if n > 0 { Report.note("cleaned up \(n) old files") }; try? await Task.sleep(for: .seconds(86400)) }
        }
        guard Bundle.main.bundleIdentifier == "uk.jsandy.freebird", !Self.version.isEmpty else { return }       // not while developing
        let args = CommandLine.arguments
        if args.contains("--hidden") { desk.shown = false }
        if args.contains("--updated"), let n = store.string(forKey: "news") { store.removeObject(forKey: "news"); desk.news = n }
        loop = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            // Tells the switch-over that this version starts properly, so it doesn't put the old one back.
            try? FileManager.default.createDirectory(at: Self.work, withIntermediateDirectories: true); try? Self.version.write(to: Self.alive, atomically: true, encoding: .utf8)
            try? await Task.sleep(for: .seconds(25))
            var next = Date.distantPast
            while !Task.isCancelled {
                guard let self else { return }
                if self.on, self.ready == nil, Date() >= next { next = Date().addingTimeInterval(900); await self.look() }
                if self.on, self.ready != nil, self.quiet { self.switchOver() }
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }
    /// Nothing going on, and nothing has been for a few minutes.
    private var quiet: Bool { !busy() && Date().timeIntervalSince(desk.lastUsed) > (asked ? 2 : 120) }

    private func look() async {
        do {
            let found = try await Updater.check(current: Self.version); checked = Date(); failed = false
            guard let r = found else { if asked { asked = false; desk.note = "You have the newest version, \(Self.version)." }; return }
            if (try? String(contentsOf: Self.work.appending(path: "bad"), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) == r.version { asked = false; return }      // it didn't start on this Mac before
            guard FileManager.default.isWritableFile(atPath: Bundle.main.bundleURL.deletingLastPathComponent().path) else {
                desk.note = "There's a newer version of me, but this Mac won't let me put it in myself. Ask whoever set me up."; asked = false; return
            }
            let app = try await Updater.fetch(r, into: Self.work.appending(path: "next"))
            store.set(r.news, forKey: "news"); ready = (app, r.version); Report.note("update \(r.version) is ready")
        } catch { failed = true; Report.note("update: \(error.localizedDescription)"); if asked { asked = false; desk.note = "I couldn't check just now. I'll try again later." } }
    }
    private func switchOver() {
        guard let r = ready else { return }
        do {
            try Updater.install(r.app, over: Bundle.main.bundleURL, version: r.version, work: Self.work, alive: Self.alive, hidden: !desk.shown)
            Report.note("switching to \(r.version)"); NSApp.terminate(nil)
        } catch { ready = nil; Report.note("update: \(error.localizedDescription)") }
    }
    /// From the menu.
    func now() { asked = true; if !desk.draftWaiting { desk.typing = false }; desk.note = Self.looking; desk.shown = true; Task {
        if ready == nil { await look() }
        if ready != nil { desk.note = "Found one! I'll be right back."; try? await Task.sleep(for: .seconds(2)); if !busy() { switchOver() } else { desk.note = "Found one! I'll switch as soon as we finish this." } }
        else if desk.note == Self.looking { desk.note = "You have the newest version that works on this Mac, \(Self.version)." }        // notes stay up now, so this one can't be left hanging
    } }
    private static let looking = "Let me look for a newer version."
}
