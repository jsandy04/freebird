import Foundation

/// Things the app can answer or do by itself: at once, without the AI, and without using any of the plan.
public enum Quick {
    private static func plain(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "’", with: "'").components(separatedBy: CharacterSet.letters.union(.init(charactersIn: "'")).inverted).filter { !$0.isEmpty && !["um", "uh", "hey", "okay", "ok", "so", "please", "freebird", "just"].contains($0) }.joined(separator: " ")
    }
    /// "What version are you?", "are there any updates?", "update yourself". Not "any updates from Maria?" or "update the spreadsheet".
    public static func asksVersion(_ s: String) -> Bool {
        let t = s.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: #"[^a-z' ]"#, with: " ", options: .regularExpression).replacingOccurrences(of: #"\b(hey|hi|okay|ok|so|um|uh|please|can you|could you|just|freebird|now|today|right)\b"#, with: " ", options: .regularExpression).split(separator: " ").joined(separator: " ")
        return t.range(of: #"^((what|which) version (are you|is this|do (you|i) have|am i on|are (you|we) on|of you.*)|(are|is|do you have|have you got) ?(there )?(any |an |a )?(new |newer )?(updates?|version)( for you| of you| available| ready)*|any (new )?updates( for you| available)?|(are|is) (you|this) (up to date|updated|the (newest|latest)( version)?)|(check for|look for|get|install|do) (any |an |a |the )?(new |newer |latest )?(updates?|version)( for you| of you)?|update (yourself|you)|do you need (an update|to update|updating))$"#, options: .regularExpression) != nil
    }
    /// Whether an answer is waiting for something from them. "Tell me her address" is a question too, even without the question mark.
    /// "Let me know if you need anything else" isn't one.
    public static func asks(_ s: String) -> Bool {
        let t = s.replacingOccurrences(of: "\u{2019}", with: "'").trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasSuffix("?") { return true }
        var last = ""; t.enumerateSubstrings(in: t.startIndex..., options: .bySentences) { p, _, _, _ in if let p, !p.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { last = p.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) } }
        if last.range(of: #"anything else|if you (need|want|have|change|run)|whenever|any time|anytime|next time|if (something|anything)"#, options: .regularExpression) != nil { return false }
        // "Go on, I'm ready." The turn is theirs, so the card and the microphone have to agree with it.
        if last.range(of: #"^(okay,? |sure,? |go on\b|go ahead\b|keep going\b|[ ,.])*i'm (ready|listening)( when you are)?\W*$"#, options: .regularExpression) != nil { return true }
        return last.range(of: #"^(so |then |and |now |okay,? |first,? )*(please |just |go ahead and )*(tell|give|show|send|read|remind) me\b|\b(please|just) (tell|give|show|send|type|say|pick|choose|sign|enter|click|turn|open|check|share|plug|connect|let)\b|\blet me know (which|what|when|who|where|how|whether|if)\b|\bi (still )?need (you to|your|to know|the|her|his|their|a|an)\b"#, options: .regularExpression) != nil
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
