import Foundation

/// How long to wait in silence before answering. People stop to think, so this leans hard toward waiting:
/// answering late is a small annoyance, but cutting someone off makes them feel they did it wrong.
public enum Patience {
    /// Words nobody ends a thought on.
    private static let hanging: Set = ["and", "but", "so", "because", "cause", "um", "uh", "er", "hmm", "the", "a", "an", "to", "like", "with", "for", "or", "if", "my", "i", "i'm", "is", "are", "of", "well", "that", "then", "in", "on", "at",
                                       "it's", "we", "they", "you", "know", "maybe", "just", "also", "when", "which", "who", "what", "was", "about", "from", "let", "me", "see", "think", "okay", "actually", "kind", "sort", "basically"]
    /// If they closed with "I'm done" or "that's all", what they said without it. That word is for the app, not for the helper.
    /// `untilDone` is for people who asked it to wait for the word: then a plain "done" at the end counts too.
    public static func finished(_ heard: String, untilDone: Bool) -> String? {
        let t = heard.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "’", with: "'")
        var ends = [#"(?:okay,? |ok,? |alright,? |and )?(?:i'm|i am) (?:all )?(?:done|finished)(?: talking| now)?"#, #"(?:okay|ok|alright),? done"#, #"(?:that's|that is) (?:it|all)(?: for now)?"#]
        if untilDone { ends.append(#"(?:okay,? |and )?done(?:,? done)*"#) }
        guard let r = t.range(of: #"(?i)(?:^|[\s,.;!?-]+)(?:"# + ends.joined(separator: "|") + #")[\s.!,]*$"#, options: .regularExpression) else {
            return t.range(of: #"(?i)^(?:done[\s.,!]*)+$"#, options: .regularExpression) != nil ? "" : nil
        }
        let before = String(t[..<r.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        // "Call me when I'm done" is part of the thought.
        if before.range(of: #"(?i)\b(when|once|after|until|till|if|before|say|says|said|saying|think|the|is|was|get|gets|getting|be)$"#, options: .regularExpression) != nil { return nil }
        return before
    }
    /// In a quiet room the recognizer sometimes hears a lone period. That isn't anyone talking.
    public static func real(_ heard: String) -> String { heard.contains { $0.isLetter || $0.isNumber } ? heard : "" }
    /// Time to read something in no hurry, about two words a second plus a moment to find it.
    public static func reading(_ s: String) -> Double { min(40, 4 + Double(s.split(whereSeparator: \.isWhitespace).count) / 2) }
    public static func seconds(heard: String, yesNo: Bool, gettingToKnow: Bool, untilDone: Bool = false) -> Double {
        let t = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty, finished(t, untilDone: untilDone) != nil { return 1.1 }
        if untilDone, !t.isEmpty, !(yesNo && Safety.answer(t) != .other), !Safety.isStop(t) { return 120 }
        if t.isEmpty { return gettingToKnow ? 60 : 25 }
        if yesNo, Safety.answer(t) != .other { return 1.4 }
        if Safety.isStop(t) { return 0.7 }
        let last = t.lowercased().components(separatedBy: CharacterSet.letters.union(.init(charactersIn: "'’")).inverted).last { !$0.isEmpty }?.replacingOccurrences(of: "’", with: "'") ?? ""
        let whole = last == "me" && t.range(of: #"(?i)\b(let|lemme|help|tell|show|give) me\W*$"#, options: .regularExpression) == nil       // "that works for me" is finished, "let me" isn't
        if hanging.contains(last) && !whole || t.hasSuffix(",") || t.hasSuffix("…") { return 10 }
        return gettingToKnow ? 6.5 : 4.5
    }
}
