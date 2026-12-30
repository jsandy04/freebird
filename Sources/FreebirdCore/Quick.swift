import Foundation

/// Things the app can answer or do by itself: at once, without the AI, and without using any of the plan.
public enum Quick {
    private static func plain(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "’", with: "'").components(separatedBy: CharacterSet.letters.union(.init(charactersIn: "'")).inverted).filter { !$0.isEmpty && !["um", "uh", "hey", "okay", "ok", "so", "please", "freebird", "just"].contains($0) }.joined(separator: " ")
    }
    /// "Are you working on it?" must never stop the work.
    public static func asksIfWorking(_ s: String) -> Bool {
        let t = plain(s); guard t.split(separator: " ").count <= 12 else { return false }
        return t.range(of: #"^(hello|hi|you there|yo)( hello| are you there)?$|\b(are|is|r) (you|it|this|that) (still |even |actually |currently )?(working|doing (it|anything|something)|there|on it|going|busy|stuck|frozen|thinking|running|done|finished|almost done|ok|okay|alive|loading|listening)\b|\bwhat('s| is| are|'re) (it |you |happening|going on|taking)|\bhow (much longer|long)\b|\bdid (you|it) (finish|stop|freeze|do it|quit)\b|\bwhy (did you|did it|are you|is it) (stop|stopped|paus|stuck|taking|so slow|not)|\b(is|are) (it|you) working\b|\bwhere are you at\b"#, options: .regularExpression) != nil
    }
    /// "I'll organize that for you." and then nothing. Promising isn't doing.
    public static func onlyPromised(_ s: String) -> Bool {
        let t = s.replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !t.contains("?"), t.count < 260 else { return false }
        return t.range(of: #"^(sure[,.!]* |okay[,.!]* |ok[,.!]* |got it[,.!]* |of course[,.!]* |absolutely[,.!]* |yes[,.!]* )*(i'll|i will|let me|i'm going to|i am going to|i'm (now )?(working|starting|opening|checking|looking|organizing|sorting|moving|getting)|working on it|on it)\b"#, options: .regularExpression) != nil
            && t.range(of: #"\b(i'll (be here|wait|remember|keep that|let you know|stop|leave)|whenever you|when you're ready|if you (want|like|need)|next time|from now on)\b"#, options: .regularExpression) == nil
    }
    public static func wantsUndo(_ s: String) -> Bool {
        plain(s).range(of: #"^(no |wait |actually )*(undo( (it|that|this|all of it|everything))?|put (it|them|that|everything)( all)? back( (how|where|the way) (it|they) (was|were))?|change it back)$"#, options: .regularExpression) != nil
    }
    public enum Move: Equatable { case scrollDown, scrollUp, top, bottom, back, bigger, smaller }
    /// Only when that is all they said.
    public static func move(_ s: String) -> Move? {
        switch plain(s) {
        case "scroll down", "go down", "down", "keep scrolling", "scroll", "scroll down more", "a little more", "more down", "page down": return .scrollDown
        case "scroll up", "go up", "up", "scroll up more", "scroll back up", "page up": return .scrollUp
        case "go to the top", "scroll to the top", "back to the top", "top of the page": return .top
        case "go to the bottom", "scroll to the bottom", "bottom of the page": return .bottom
        case "go back", "back", "back a page", "go back a page", "previous page": return .back
        case "make it bigger", "bigger", "zoom in", "make the words bigger", "make the text bigger", "i can't read this", "i can't see this", "i can't read that", "too small", "it's too small": return .bigger
        case "make it smaller", "smaller", "zoom out", "too big", "it's too big": return .smaller
        default: return nil
        }
    }
}
