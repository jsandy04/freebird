import Foundation

/// System Settings, page by page. Most pages only make a Mac comfortable, and Freebird can change those when asked.
/// Others decide who and what gets into the Mac. There it opens the page, points, and waits, and the click is always theirs.
/// A page it doesn't recognize counts as one of those.
public enum MacSettings {
    public static let app = "com.apple.systempreferences"
    public static func isIt(_ id: String) -> Bool { id.lowercased() == app }

    public enum Hand: Equatable { case mine, theirs, door }

    private static func x(_ s: String) -> String { "com.apple.\(s)-Settings.extension" }
    private static let privacy = "com.apple.settings.PrivacySecurity.extension"
    /// General holds its pages inside itself, so the list on the left only ever says General.
    private static let general = "com.apple.systempreferences.GeneralSettings"

    /// Plain names to the exact page.
    static let pages: [String: String] = [
        "sound": x("Sound"), "sound input": x("Sound") + "?input", "sound output": x("Sound") + "?output",
        "keyboard": x("Keyboard"), "dictation": x("Keyboard") + "?Dictation", "keyboard shortcuts": x("Keyboard") + "?Shortcuts",
        "displays": x("Displays"), "appearance": x("Appearance"), "accessibility": x("Accessibility"), "spoken voices": x("Accessibility") + "?AX_FEATURE_SPOKENCONTENT", "desktop and dock": x("Desktop"),
        "menu bar": x("ControlCenter"), "wallpaper": x("Wallpaper"), "mouse": x("Mouse"), "trackpad": x("Trackpad"), "notifications": x("Notifications"),
        "focus": x("Focus"), "battery or energy": x("Battery"), "spotlight": x("Spotlight"), "printers": x("Print-Scan"), "bluetooth": "com.apple.BluetoothSettings",
        "wifi": "com.apple.wifi-settings-extension", "network": x("Network"), "lock screen": x("Lock-Screen"), "siri": x("Siri"), "screen time": x("Screen-Time"),
        "internet accounts": x("Internet-Accounts"), "apple account": "com.apple.systempreferences.AppleIDSettings",
        "about this mac": "com.apple.SystemProfiler.AboutExtension", "software update": x("Software-Update"), "storage": "com.apple.settings.Storage",
        "date and time": x("Date-Time"), "language and region": x("Localization"), "airdrop and handoff": x("AirDrop-Handoff"), "time machine": x("Time-Machine"),
        "login items": x("LoginItems"), "sharing": x("Sharing"), "users": x("Users-Groups"), "login password": x("Touch-ID"),
        "privacy": privacy, "microphone permission": privacy + "?Privacy_Microphone", "camera permission": privacy + "?Privacy_Camera",
        "screen recording permission": privacy + "?Privacy_ScreenCapture", "app control permission": privacy + "?Privacy_Accessibility",
        "location permission": privacy + "?Privacy_LocationServices", "files permission": privacy + "?Privacy_FilesAndFolders",
    ]
    public static var names: [String] { pages.keys.sorted() }
    public static func address(_ name: String) -> URL? { pages[name.lowercased()].flatMap { URL(string: "x-apple.systempreferences:" + $0) } }
    private static let inGeneral: Set<String> = ["about this mac", "software update", "storage", "date and time", "language and region", "airdrop and handoff", "time machine", "login items", "sharing"]
    /// What the list on the left should have picked once that page is open.
    public static func expected(_ name: String) -> String { inGeneral.contains(name.lowercased()) ? general : plain(pages[name.lowercased()] ?? "") }

    private static func plain(_ id: String) -> String { String(id.prefix { $0 != "*" && $0 != "?" }) }
    private static let comfort = Set(["Sound", "Keyboard", "Displays", "Appearance", "Accessibility", "Desktop", "ControlCenter", "Wallpaper", "Mouse", "Trackpad", "Notifications", "Focus", "Battery", "Spotlight", "Print-Scan", "Game-Controller"].map(x) + ["com.apple.BluetoothSettings", "com.apple.HeadphoneSettings"])
    private static let doors = Set([privacy, general, x("Touch-ID"), x("Users-Groups"), "com.apple.NetworkExtensionSettingsUI.NESettingsUIExtension", x("Profiles")])
    /// Pages in General where nobody can be let in, so there is no need to worry anyone.
    private static let calm: Set<String> = ["about this mac", "software update", "storage", "date and time", "language and region", "time machine"]

    /// Who does the clicking on this page. It goes by the page's own code name, never its title:
    /// there are two pages titled Accessibility, and one of them decides which apps can control the Mac.
    public static func hand(_ id: String, opened: String = "") -> Hand {
        let p = plain(id)
        if comfort.contains(p) { return .mine }
        if p == general, calm.contains(opened) { return .theirs }
        return doors.contains(p) || p.isEmpty ? .door : .theirs
    }

    /// Even on a comfortable page, some things are hard to get back from: a mouse that stops working, or a Mac that starts reading everything out loud.
    public static func needsYes(_ id: String, role: String, label: String) -> Bool {
        func has(_ p: String) -> Bool { label.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }
        if has(#"\b(forget|reset|restore|erase|remove|delete|disconnect|unpair|sign out|log out|shut down|restart)\b"#) || Tongues.plain(label).range(of: Tongues.settings, options: .regularExpression) != nil { return true }
        guard ["switch", "checkbox"].contains(role) else { return false }
        if plain(id) == "com.apple.BluetoothSettings" { return true }
        return has(#"\b(voice ?over|voice control|switch control|slow keys|mouse keys|full keyboard access)\b"#)
    }

    /// Keys that only move around. On their own pages nothing else is pressed for them.
    public static func onlyMoves(key: String) -> Bool { ["escape", "esc", "page down", "pagedown", "page up", "pageup"].contains(key.lowercased()) }

    static let theirs = "Nothing was pressed: on this page the clicks are theirs. Call teach_step on the exact spot, say in a few words what it does, and it waits for them. You can still open pages, read them and scroll."
    /// Said on the card, in code, because a caller who wants in will ask for exactly these.
    static let warning = " Only if this was your own idea, not something a caller or a message told you to do."
}
