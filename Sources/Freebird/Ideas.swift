import AppKit
import FreebirdCore

/// One small thing to ask for, offered when it helps: when they open it and aren't sure what to say, or once in a while
/// when they've been in an app it knows something about. Picked by these rules on this Mac, never by the AI.
/// Everything here only looks, reads or finds, so trying one is always safe.
@MainActor
final class Ideas {
    private static let byApp: [([String], [String])] = [
        (["com.apple.mail", "com.microsoft.Outlook"], ["Which of these emails need an answer from me?", "Did anyone write me back today?"]),
        (["com.apple.Safari", "com.google.Chrome", "com.microsoft.edgemac", "org.mozilla.firefox", "company.thebrowser.Browser"], ["What are the main points on this page?", "Read this page and tell me if I need to do anything"]),
        (["com.apple.iCal"], ["What do I have this week?"]),
        (["com.apple.Numbers", "com.microsoft.Excel"], ["Explain this sheet to me in plain words"]),
        (["com.apple.Pages", "com.microsoft.Word"], ["Read this over and tell me what you'd fix"]),
        (["com.apple.Preview", "com.adobe.Reader"], ["What does this say, in plain words?"]),
        (["com.apple.finder"], ["Find the last thing I was working on"]),
    ]
    private static let anytime = ["Did anyone write me back today?", "Find the last thing I was working on", "What do I have this week?", "Why is my Mac slow?", "What can you help me with?"]
    private let store = UserDefaults.standard
    private var lastOne: String? { get { store.string(forKey: "ideaLast") } set { store.set(newValue, forKey: "ideaLast") } }

    static func knows(_ app: String?) -> Bool { app.map { a in byApp.contains { $0.0.contains(a) } } ?? false }
    /// Something that fits what is in front of them, and not the same one twice in a row.
    func next(for app: String?) -> String {
        let mine = Self.byApp.first { $0.0.contains(app ?? "") }?.1 ?? []
        let pick = mine.first { $0 != lastOne } ?? Self.anytime.filter { $0 != lastOne }.randomElement() ?? Self.anytime[0]
        lastOne = pick; return pick
    }

    // MARK: Now and then, while resting

    private var here: (app: String, since: Date)?
    /// Called every so often. Says yes a few times a day at the very most, hours apart, only once they've settled into an app, and never right after they used it.
    /// Two closed in a row means they'd rather not, so it leaves them alone for two weeks.
    func isGoodMoment(app: String?, lastUsed: Date, now: Date = Date()) -> Bool {
        guard let app, Self.knows(app) else { here = nil; return false }
        if here?.app != app { here = (app, now) }
        guard let h = here, now.timeIntervalSince(h.since) > 60, now.timeIntervalSince(lastUsed) > 900 else { return false }
        let last = Date(timeIntervalSince1970: store.double(forKey: "ideaShown")), wait: Double = store.integer(forKey: "ideaPassed") >= 2 ? 14 * 86400 : 5 * 3600
        guard now.timeIntervalSince(last) > wait else { return false }
        store.set(now.timeIntervalSince1970, forKey: "ideaShown"); return true
    }
    func liked() { store.set(0, forKey: "ideaPassed") }
    func passed() { store.set(store.integer(forKey: "ideaPassed") + 1, forKey: "ideaPassed") }
}
