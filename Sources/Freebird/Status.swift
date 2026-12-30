import Foundation
import FreebirdCore

/// What is ready and what isn't, written by the running app so whoever is helping (a friend, or their own ChatGPT) can check.
enum Status {
    static let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "Freebird/status.json")

    @MainActor static func save(_ b: Brain, speech: Bool) {
        let s: [String: Bool] = ["chatgpt_app": CodexClient.locate() != nil, "signed_in": b.signedIn, "can_use_apps": Hands.allowed,
                                 "microphone_found": Listener.hasMicrophone, "microphone_allowed": Listener.microphoneAllowed, "speech_ready": speech]
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONSerialization.data(withJSONObject: s, options: [.prettyPrinted, .sortedKeys]).write(to: file, options: .atomic)
    }
    static func report() -> Int32 {
        guard let d = try? Data(contentsOf: file), let s = try? JSONSerialization.jsonObject(with: d) as? [String: Bool] else {
            print("Freebird hasn't run yet. Open it, then check again."); return 2
        }
        let rows = [("chatgpt_app", "ChatGPT app installed", true), ("signed_in", "Signed in to ChatGPT", true), ("can_use_apps", "Allowed to use apps (Accessibility)", true),
                    ("microphone_found", "Microphone found", false), ("microphone_allowed", "Microphone allowed", false), ("speech_ready", "Speech download finished", false)]
        for (k, name, _) in rows { print(s[k] == true ? "ok      " : "NOT YET ", name) }
        let must = rows.filter(\.2).allSatisfy { s[$0.0] == true }
        print(must ? "Ready to use." : "Not ready yet."); return must ? 0 : 1
    }
}
