import Foundation

/// Writes real Word documents, for lists, tables and letters they want to change themselves. No Word needed to make one.
public enum Papers {
    /// Only plain parts of a page: headings, paragraphs, lists, tables and simple styling. Nothing that runs or loads anything.
    public static func plain(_ html: String) -> String {
        var t = html
        for p in ["(?is)<(script|style|iframe|object|embed|svg|video|audio|form|link|meta|base)\\b[^>]*>.*?</\\1\\s*>", "(?is)<(script|style|iframe|object|embed|link|meta|base|img|input|button)\\b[^>]*/?>", "(?is)</?(html|head|body|title|!doctype)\\b[^>]*>", "(?i)\\s(on[a-z]+|src|srcset|background|action)\\s*=\\s*(\"[^\"]*\"|'[^']*'|[^\\s>]+)", "(?i)url\\([^)]*\\)"] { t = t.replacingOccurrences(of: p, with: "", options: .regularExpression) }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    @MainActor public static func write(title: String, html: String, in folder: URL, replacing: Bool) async -> URL? {
        let body = plain(html), name = Filing.clean(title); guard body.count > 10, body.count < 600_000, !name.isEmpty else { return nil }
        let fm = FileManager.default; try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let work = fm.temporaryDirectory.appending(path: "Freebird-paper-\(UUID().uuidString)"), pack = work.appending(path: "pack"), made = work.appending(path: "page.docx"); defer { try? fm.removeItem(at: work) }
        guard let parts = word(body, title: title) else { return nil }
        for (path, text) in parts { let u = pack.appending(path: path); try? fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); guard (try? text.write(to: u, atomically: true, encoding: .utf8)) != nil else { return nil } }
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/zip"); p.currentDirectoryURL = pack; p.arguments = ["-q", "-X", "-D", "-r", made.path, "[Content_Types].xml", "_rels", "word"]; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return nil }; await Task.detached { p.waitUntilExit() }.value
        guard p.terminationStatus == 0, fm.fileExists(atPath: made.path) else { return nil }
        var to = folder.appending(path: name + ".docx"), n = 2
        if replacing, fm.fileExists(atPath: to.path) {
            // The one before stays, out of the way, so nothing they changed is ever lost.
            let old = folder.appending(path: "Earlier versions"); try? fm.createDirectory(at: old, withIntermediateDirectories: true); var keep = old.appending(path: name + ".docx"), k = 2; while fm.fileExists(atPath: keep.path) { keep = old.appending(path: "\(name) \(k).docx"); k += 1 }
            guard (try? fm.moveItem(at: to, to: keep)) != nil else { return nil }
        }
        while fm.fileExists(atPath: to.path) { to = folder.appending(path: "\(name) \(n).docx"); n += 1 }
        return (try? fm.moveItem(at: made, to: to)) != nil ? to : nil
    }

    // MARK: The Word file itself
    // The converter on every Mac drops tables without a word, and tables are most of what people want in a document. So this writes the file directly.

    /// The parts of a Word file for some simple HTML: headings, paragraphs, lists, tables, bold, italic and links.
    static func word(_ html: String, title: String) -> [(String, String)]? {
        guard let doc = try? XMLDocument(xmlString: "<!DOCTYPE html><html><head><meta charset=\"utf-8\"/><title>x</title></head><body>\(html)</body></html>", options: [.documentTidyHTML]), let body = doc.rootElement()?.elements(forName: "body").first else { return nil }
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;").filter { $0 == "\n" || $0 == "\t" || $0.unicodeScalars.allSatisfy { $0.value >= 32 } } }
        var links: [String] = []
        struct Look { var bold = false, italic = false, link: String? }
        func run(_ s: String, _ l: Look) -> String {
            let t = s.replacingOccurrences(of: "[\\s\\n]+", with: " ", options: .regularExpression); guard !t.isEmpty else { return "" }
            let r = "<w:r><w:rPr>\(l.bold ? "<w:b/>" : "")\(l.italic ? "<w:i/>" : "")\(l.link != nil ? "<w:color w:val=\"1F6F68\"/><w:u w:val=\"single\"/>" : "")</w:rPr><w:t xml:space=\"preserve\">\(esc(t))</w:t></w:r>"
            guard let to = l.link else { return r }; if !links.contains(to) { links.append(to) }; return "<w:hyperlink r:id=\"link\(links.firstIndex(of: to)! + 1)\">\(r)</w:hyperlink>"
        }
        let blocks = Set(["p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "ul", "ol", "li", "table", "thead", "tbody", "tfoot", "tr", "td", "th", "blockquote", "section", "article", "header", "footer", "hr"])
        func inline(_ n: XMLNode, _ l: Look) -> String {
            if n.kind == .text { return run(n.stringValue ?? "", l) }
            guard let e = n as? XMLElement else { return "" }; var l = l
            switch e.name?.lowercased() ?? "" {
            case "br": return "<w:r><w:br/></w:r>"
            case "b", "strong": l.bold = true
            case "i", "em": l.italic = true
            case "a": if let h = e.attribute(forName: "href")?.stringValue, let u = URL(string: h), ["http", "https", "mailto"].contains(u.scheme?.lowercased() ?? "") { l.link = h }
            default: break
            }
            return (e.children ?? []).map { inline($0, l) }.joined()
        }
        func para(_ runs: String, style: String = "", list: Int = 0, depth: Int = 0) -> String {
            "<w:p><w:pPr>\(style.isEmpty ? "" : "<w:pStyle w:val=\"\(style)\"/>")\(list > 0 ? "<w:numPr><w:ilvl w:val=\"\(min(depth, 2))\"/><w:numId w:val=\"\(list)\"/></w:numPr>" : "")</w:pPr>\(runs)</w:p>"
        }
        /// Whatever sits side by side goes in one paragraph, and each block gets its own.
        func flow(_ e: XMLElement, bold: Bool = false, list: Int = 0, depth: Int = 0) -> String {
            var out = "", line = "", first = true
            func flush() { if !line.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces).isEmpty { out += para(line, list: first ? list : 0, depth: depth); first = false }; line = "" }
            for c in e.children ?? [] { if let x = c as? XMLElement, blocks.contains(x.name?.lowercased() ?? "") { flush(); out += block(x, bold: bold, depth: depth + (list > 0 && ["ul", "ol"].contains(x.name?.lowercased() ?? "") ? 1 : 0)) } else { line += inline(c, Look(bold: bold)) } }
            flush(); return out
        }
        func table(_ e: XMLElement) -> String {
            func rows(_ x: XMLElement) -> [XMLElement] { (x.children ?? []).compactMap { $0 as? XMLElement }.flatMap { ["thead", "tbody", "tfoot"].contains($0.name?.lowercased() ?? "") ? rows($0) : $0.name?.lowercased() == "tr" ? [$0] : [] } }
            let r = rows(e).map { ($0.children ?? []).compactMap { $0 as? XMLElement }.filter { ["td", "th"].contains($0.name?.lowercased() ?? "") } }.filter { !$0.isEmpty }
            guard let wide = r.map({ $0.reduce(0) { $0 + max(1, Int($1.attribute(forName: "colspan")?.stringValue ?? "") ?? 1) } }).max(), wide > 0, wide <= 14 else { return "" }
            // Each column gets room for what's in it, between a tenth and half of the page.
            let page = 9360.0; var need = [Double](repeating: 6, count: wide); for c in r { for (i, x) in c.enumerated() where i < wide { need[i] = max(need[i], min(46, Double((x.stringValue ?? "").count))) } }
            let sum = need.reduce(0, +); var w = need.map { max(page * 0.1, min(page * 0.55, page * $0 / sum)) }; let k = page / w.reduce(0, +); w = w.map { ($0 * k).rounded() }
            let edge = ["top", "left", "bottom", "right", "insideH", "insideV"].map { "<w:\($0) w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"9AA0A0\"/>" }.joined()
            var out = "<w:tbl><w:tblPr><w:tblW w:w=\"9360\" w:type=\"dxa\"/><w:tblBorders>\(edge)</w:tblBorders><w:tblLayout w:type=\"fixed\"/><w:tblCellMar><w:top w:w=\"70\" w:type=\"dxa\"/><w:left w:w=\"110\" w:type=\"dxa\"/><w:bottom w:w=\"70\" w:type=\"dxa\"/><w:right w:w=\"110\" w:type=\"dxa\"/></w:tblCellMar></w:tblPr><w:tblGrid>\(w.map { "<w:gridCol w:w=\"\(Int($0))\"/>" }.joined())</w:tblGrid>"
            for (n, c) in r.enumerated() {
                let head = c.allSatisfy { $0.name?.lowercased() == "th" }; var at = 0
                out += "<w:tr><w:trPr><w:cantSplit/>\(head && n == 0 ? "<w:tblHeader/>" : "")</w:trPr>"       // the headings come back at the top of each new page
                for x in c where at < wide {
                    let span = min(wide - at, max(1, Int(x.attribute(forName: "colspan")?.stringValue ?? "") ?? 1)), th = x.name?.lowercased() == "th", inside = flow(x, bold: th)
                    out += "<w:tc><w:tcPr><w:tcW w:w=\"\(Int(w[at..<(at + span)].reduce(0, +)))\" w:type=\"dxa\"/>\(span > 1 ? "<w:gridSpan w:val=\"\(span)\"/>" : "")\(th ? "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"E6EFED\"/>" : "")</w:tcPr>\(inside.isEmpty ? "<w:p/>" : inside.replacingOccurrences(of: "<w:pPr></w:pPr>", with: "<w:pPr><w:pStyle w:val=\"Cell\"/></w:pPr>"))</w:tc>"; at += span
                }
                while at < wide { out += "<w:tc><w:tcPr><w:tcW w:w=\"\(Int(w[at]))\" w:type=\"dxa\"/></w:tcPr><w:p/></w:tc>"; at += 1 }
                out += "</w:tr>"
            }
            return out + "</w:tbl><w:p/>"
        }
        func block(_ e: XMLElement, bold: Bool = false, depth: Int = 0) -> String {
            switch e.name?.lowercased() ?? "" {
            case "h1": return para(inline(e, Look()), style: "Title1")
            case "h2": return para(inline(e, Look()), style: "Heading2")
            case "h3", "h4", "h5", "h6": return para(inline(e, Look()), style: "Heading3")
            case "ul", "ol": let kind = e.name?.lowercased() == "ul" ? 1 : 2; return e.elements(forName: "li").map { flow($0, bold: bold, list: kind, depth: depth) }.joined()
            case "table": return table(e)
            case "hr": return "<w:p/>"
            default: return flow(e, bold: bold, depth: depth)
            }
        }
        let inside = flow(body); guard !inside.isEmpty else { return nil }
        let ns = "xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"", top = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>", rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships", of = "application/vnd.openxmlformats-officedocument.wordprocessingml"
        func style(_ id: String, _ name: String, _ size: Int, _ before: Int, _ after: Int, bold: Bool = false, color: String = "") -> String { "<w:style w:type=\"paragraph\" w:styleId=\"\(id)\"\(id == "Normal" ? " w:default=\"1\"" : "")><w:name w:val=\"\(name)\"/>\(id == "Normal" ? "" : "<w:basedOn w:val=\"Normal\"/>")<w:qFormat/><w:pPr>\(bold ? "<w:keepNext/>" : "")<w:spacing w:before=\"\(before)\" w:after=\"\(after)\" w:line=\"\(id == "Cell" ? 252 : 276)\" w:lineRule=\"auto\"/></w:pPr><w:rPr><w:rFonts w:ascii=\"Arial\" w:hAnsi=\"Arial\" w:eastAsia=\"Arial\" w:cs=\"Arial\"/>\(bold ? "<w:b/>" : "")\(color.isEmpty ? "" : "<w:color w:val=\"\(color)\"/>")<w:sz w:val=\"\(size)\"/></w:rPr></w:style>" }
        func levels(_ n: Int, _ bullet: Bool) -> String { "<w:abstractNum w:abstractNumId=\"\(n)\">" + (0..<3).map { d in "<w:lvl w:ilvl=\"\(d)\"><w:start w:val=\"1\"/><w:numFmt w:val=\"\(bullet ? "bullet" : "decimal")\"/><w:lvlText w:val=\"\(bullet ? "•" : "%\(d + 1).")\"/><w:lvlJc w:val=\"left\"/><w:pPr><w:ind w:left=\"\(420 * (d + 1))\" w:hanging=\"300\"/></w:pPr></w:lvl>" }.joined() + "</w:abstractNum>" }
        return [
            ("[Content_Types].xml", "\(top)<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/word/document.xml\" ContentType=\"\(of).document.main+xml\"/><Override PartName=\"/word/styles.xml\" ContentType=\"\(of).styles+xml\"/><Override PartName=\"/word/numbering.xml\" ContentType=\"\(of).numbering+xml\"/></Types>"),
            ("_rels/.rels", "\(top)<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"r1\" Type=\"\(rel)/officeDocument\" Target=\"word/document.xml\"/></Relationships>"),
            ("word/_rels/document.xml.rels", "\(top)<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"s1\" Type=\"\(rel)/styles\" Target=\"styles.xml\"/><Relationship Id=\"n1\" Type=\"\(rel)/numbering\" Target=\"numbering.xml\"/>" + links.enumerated().map { "<Relationship Id=\"link\($0.offset + 1)\" Type=\"\(rel)/hyperlink\" Target=\"\(esc($0.element))\" TargetMode=\"External\"/>" }.joined() + "</Relationships>"),
            ("word/styles.xml", "\(top)<w:styles \(ns)><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii=\"Arial\" w:hAnsi=\"Arial\" w:eastAsia=\"Arial\" w:cs=\"Arial\"/><w:sz w:val=\"23\"/></w:rPr></w:rPrDefault></w:docDefaults>" + style("Normal", "Normal", 23, 0, 120) + style("Title1", "heading 1", 44, 0, 160, bold: true, color: "17302D") + style("Heading2", "heading 2", 30, 300, 100, bold: true, color: "17302D") + style("Heading3", "heading 3", 25, 220, 80, bold: true) + style("Cell", "Table text", 21, 0, 0) + "</w:styles>"),
            ("word/numbering.xml", "\(top)<w:numbering \(ns)>\(levels(0, true))\(levels(1, false))<w:num w:numId=\"1\"><w:abstractNumId w:val=\"0\"/></w:num><w:num w:numId=\"2\"><w:abstractNumId w:val=\"1\"/></w:num></w:numbering>"),
            ("word/document.xml", "\(top)<w:document \(ns)><w:body>\(inside)<w:sectPr><w:pgSz w:w=\"12240\" w:h=\"15840\"/><w:pgMar w:top=\"1200\" w:right=\"1440\" w:bottom=\"1200\" w:left=\"1440\" w:header=\"600\" w:footer=\"600\" w:gutter=\"0\"/></w:sectPr></w:body></w:document>"),
        ]
    }
}
