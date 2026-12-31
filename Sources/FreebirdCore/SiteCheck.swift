import Foundation

/// Goes through a public website the way a careful visitor would, and lists what's broken or out of date. It only asks for pages. It never signs in or fills anything in.
public enum SiteCheck {
    public struct Link: Hashable { public let to: URL, words: String }
    struct Seen { var pages: [URL: String] = [:], from: [URL: (page: URL, words: String)] = [:], status: [URL: Int] = [:] }
    private static let agent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"

    static func matches(_ p: String, _ s: String) -> [[String]] {
        guard let r = try? NSRegularExpression(pattern: p, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return [] }
        return r.matches(in: s, range: NSRange(s.startIndex..., in: s)).map { m in (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" } }
    }
    static func words(_ html: String) -> String {
        html.replacingOccurrences(of: "(?is)<(script|style|noscript|svg)[^>]*>.*?</\\1>", with: " ", options: .regularExpression).replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ").replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&copy;", with: "©").replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    public static func links(_ html: String, on page: URL) -> [Link] {
        var had = Set<URL>()
        return matches("<a\\b[^>]*?href\\s*=\\s*[\"']([^\"'#][^\"']*)[\"'][^>]*>(.*?)</a>", html).compactMap { g in
            let h = g[1].replacingOccurrences(of: "&amp;", with: "&").trimmingCharacters(in: .whitespaces)
            guard !h.lowercased().hasPrefix("mailto:"), !h.lowercased().hasPrefix("tel:"), !h.lowercased().hasPrefix("javascript:"), !h.lowercased().hasPrefix("sms:"), let u = URL(string: h, relativeTo: page)?.absoluteURL, var c = URLComponents(url: u, resolvingAgainstBaseURL: false) else { return nil }
            // "/", "" and the same page with a slash on the end are one page.
            c.fragment = nil; if c.path == "" { c.path = "/" } else if c.path.count > 1, c.path.hasSuffix("/"), c.query == nil, c.host?.lowercased() == page.host?.lowercased() { c.path.removeLast() }; guard let v = c.url, ["http", "https"].contains(v.scheme ?? ""), had.insert(v).inserted else { return nil }
            return Link(to: v, words: String(words(g[2]).prefix(60)))
        }
    }
    /// Plain facts about one page, worth a person's eye.
    public static func notes(_ html: String, year: Int) -> [String] {
        var out: [String] = []; let t = words(html)
        if matches("<title[^>]*>\\s*[^<\\s]", html).isEmpty { out.append("has no title") }
        let old = matches("(?:©|\\(c\\)|copyright)\\s*(?:\\d{4}\\s*[-–]\\s*)?(20\\d{2})", t).compactMap { Int($0[1]) }.filter { $0 < year }; if let y = old.max() { out.append("says copyright \(y)") }
        if t.range(of: "(?i)lorem ipsum|coming soon|under construction|your text here|\\[insert", options: .regularExpression) != nil { out.append("has unfinished text on it") }
        let gone = matches("\\b(january|february|march|april|may|june|july|august|september|october|november|december)\\s+\\d{1,2},?\\s+(20\\d{2})", t).compactMap { Int($0[2]) }.filter { $0 < year - 1 }; if !gone.isEmpty { out.append("mentions \(gone.count) date\(gone.count == 1 ? "" : "s") from \(gone.min()!) to \(gone.max()!)") }
        let blank = matches("<img\\b(?![^>]*\\balt\\b)[^>]*>", html).count; if blank > 0 { out.append("\(blank) picture\(blank == 1 ? "" : "s") with no description for people who can't see") }
        return out
    }
    private final class Guard: NSObject, URLSessionTaskDelegate {
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest n: URLRequest) async -> URLRequest? { n.url.map(WebPictures.isOutside) == true ? n : nil }
    }
    private static func get(_ u: URL, _ s: URLSession) async -> (Int, String) {
        guard WebPictures.isOutside(u) else { return (-1, "") }
        var r = URLRequest(url: u, timeoutInterval: 10); r.setValue(agent, forHTTPHeaderField: "User-Agent")
        do { let (d, a) = try await s.data(for: r); let h = a as? HTTPURLResponse; return (h?.statusCode ?? 0, d.count < 6_000_000 && (h?.mimeType ?? "").contains("html") ? String(decoding: d, as: UTF8.self) : "") }
        catch let e as URLError { return ([.cannotFindHost, .dnsLookupFailed, .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate].contains(e.code) ? -2 : 0, "") } catch { return (0, "") }
    }
    /// The whole check: up to 80 pages of the site, and up to 220 links, a few at a time so it's never a burden on anyone.
    public static func run(_ start: URL, look: @escaping (URL) async -> (Int, String)) async -> (ok: Bool, text: String) {
        guard WebPictures.isOutside(start), let host = start.host else { return (false, "That has to be a public https web address.") }
        func bare(_ h: String?) -> String { (h ?? "").lowercased().replacingOccurrences(of: "www.", with: "") }
        var home = URLComponents(url: start, resolvingAgainstBaseURL: false); if home?.path == "" { home?.path = "/" }
        var seen = Seen(), queue = [home?.url ?? start], notes: [(URL, [String])] = [], outside: [Link: URL] = [:], all = ""
        let year = Calendar.current.component(.year, from: Date())
        while !queue.isEmpty, seen.pages.count < 80 {
            let batch = Array(queue.prefix(5)); queue.removeFirst(batch.count)
            let got = await withTaskGroup(of: (URL, Int, String).self) { g in for u in batch { g.addTask { let r = await look(u); return (u, r.0, r.1) } }; var o: [(URL, Int, String)] = []; for await x in g { o.append(x) }; return o.sorted { $0.0.absoluteString < $1.0.absoluteString } }
            for (u, code, html) in got {
                seen.status[u] = code; guard code == 200, !html.isEmpty else { continue }
                seen.pages[u] = html; all += " " + words(html); let n = Self.notes(html, year: year); if !n.isEmpty { notes.append((u, n)) }
                for l in links(html, on: u) {
                    if seen.from[l.to] == nil { seen.from[l.to] = (u, l.words) }
                    if bare(l.to.host) == bare(host) { if seen.status[l.to] == nil, !queue.contains(l.to), !batch.contains(l.to), l.to.path.range(of: "(?i)\\.(pdf|jpe?g|png|zip|docx?|webp|ics)$|logout|signout|/cart|/checkout", options: .regularExpression) == nil { queue.append(l.to) } } else { outside[l] = u }
                }
            }
        }
        guard !seen.pages.isEmpty else { return (false, "That site didn't open (\(seen.status[start].map(String.init) ?? "no answer")). Open it in their browser and look yourself.") }
        var rest = Array(Set(outside.keys.map(\.to))).filter { WebPictures.isOutside($0) }.sorted { $0.absoluteString < $1.absoluteString }; let more = max(0, rest.count - 180); rest = Array(rest.prefix(180))
        while !rest.isEmpty {
            let batch = Array(rest.prefix(6)); rest.removeFirst(batch.count)
            for (u, c) in await withTaskGroup(of: (URL, Int).self, body: { g in for u in batch { g.addTask { (u, await look(u).0) } }; var o: [(URL, Int)] = []; for await x in g { o.append(x) }; return o }) { seen.status[u] = c }
        }
        // Some sites turn away anything that isn't a person. That isn't a broken link, so it is said separately.
        let broken = seen.status.filter { [404, 410, -2].contains($0.value) || (500..<600).contains($0.value) }.sorted { $0.key.absoluteString < $1.key.absoluteString }, unsure = seen.status.filter { ![404, 410, -2].contains($0.value) && !(500..<600).contains($0.value) && !(200..<400).contains($0.value) }.keys.sorted { $0.absoluteString < $1.absoluteString }, plain = seen.from.keys.filter { $0.scheme == "http" }.count
        func at(_ u: URL) -> String { u.path.isEmpty || u.path == "/" ? "the home page" : u.path }
        var t = "Checked \(seen.pages.count) pages and \(seen.status.count) links on \(host).\(queue.isEmpty ? "" : " There are more pages than that, so this isn't all of them.")\(more > 0 ? " \(more) outside links weren't checked." : "")\n"
        t += broken.isEmpty ? "Every link that could be checked works.\n" : "\(broken.count) broken:\n" + broken.prefix(40).map { u, c in "- \"\(seen.from[u]?.words ?? "")\" on \(seen.from[u].map { at($0.page) } ?? "the start") goes to \(u.absoluteString.prefix(140)), which \(c == -2 ? "doesn't exist" : c >= 500 ? "has an error of its own" : "isn't there anymore")" }.joined(separator: "\n") + "\n"
        if !unsure.isEmpty { t += "\(unsure.count) couldn't be checked this way, because those sites only answer a real browser. That doesn't mean they're broken. Open them with open_page in their browser to see for yourself:\n" + unsure.prefix(8).map { "- \"\(seen.from[$0]?.words ?? "")\" goes to \($0.absoluteString.prefix(140))" }.joined(separator: "\n") + "\n" }
        if plain > 0 { t += "\(plain) links use the old http address instead of https.\n" }
        if !notes.isEmpty {
            // The same thing on every page is one thing to fix, not forty.
            var groups: [(what: String, pages: [URL])] = []; for (u, n) in notes { for x in n { if let i = groups.firstIndex(where: { $0.what == x }) { groups[i].pages.append(u) } else { groups.append((x, [u])) } } }
            t += "Worth a look:\n" + groups.sorted { $0.pages.count > $1.pages.count }.prefix(16).map { g in "- " + (g.pages.count > 3 && g.pages.count * 3 > seen.pages.count * 2 ? "Nearly every page" : g.pages.count > 4 ? "\(g.pages.count) pages, such as \(at(g.pages[0])) and \(at(g.pages[1])):" : g.pages.map(at).joined(separator: ", ") + ":") + " \(g.what)" }.joined(separator: "\n") + "\n"
        }
        t += "On the site somewhere: \"Equal Housing Opportunity\" \(all.range(of: "(?i)equal housing", options: .regularExpression) != nil ? "yes" : "no"), privacy policy \(all.range(of: "(?i)privacy policy", options: .regularExpression) != nil ? "yes" : "no"), a phone number \(all.range(of: #"\(?\d{3}\)?[ .-]\d{3}[ .-]\d{4}"#, options: .regularExpression) != nil ? "yes" : "no")."
        return (true, t)
    }
    public static func run(_ start: URL) async -> (ok: Bool, text: String) {
        let c = URLSessionConfiguration.ephemeral; c.httpCookieStorage = nil; c.urlCredentialStorage = nil; c.httpMaximumConnectionsPerHost = 5
        let s = URLSession(configuration: c, delegate: Guard(), delegateQueue: nil); defer { s.finishTasksAndInvalidate() }
        return await run(start) { u in await get(u, s) }
    }
}
