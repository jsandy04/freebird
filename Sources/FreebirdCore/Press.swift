import AppKit
import CoreImage
import PDFKit
import Vision
import WebKit

/// Turns a designed page into a real file: a print-ready PDF, or a picture for social media. Uses only what every Mac has.
/// Pages can't run code or reach the internet, and can only use the pictures in their own folder.
@MainActor
public final class Press: NSObject, WKNavigationDelegate {
    public struct Size: Sendable { public let name: String, w: Int, h: Int, print: CGSize?, about: String }
    /// Sizes are in screen points at 96 to the inch. `print` is the paper size in inches; without one it is a picture.
    nonisolated public static let sizes: [String: Size] = Dictionary(uniqueKeysWithValues: [
        Size(name: "flyer", w: 816, h: 1056, print: .init(width: 8.5, height: 11), about: "Letter flyer, 8.5 x 11 in"),
        Size(name: "flyer_wide", w: 1056, h: 816, print: .init(width: 11, height: 8.5), about: "Letter flyer on its side, 11 x 8.5 in"),
        Size(name: "half_sheet", w: 528, h: 816, print: .init(width: 5.5, height: 8.5), about: "Half sheet, 5.5 x 8.5 in"),
        Size(name: "postcard", w: 864, h: 576, print: .init(width: 9, height: 6), about: "Postcard, 9 x 6 in"),
        Size(name: "sign", w: 1056, h: 1632, print: .init(width: 11, height: 17), about: "Poster or sign, 11 x 17 in"),
        Size(name: "letter", w: 816, h: 1056, print: .init(width: 8.5, height: 11), about: "Letter or plain document, 8.5 x 11 in, as many pages as it needs"),
        Size(name: "email", w: 1200, h: 1800, print: nil, about: "Designed email to customers, seen at half this size"),
        Size(name: "square_post", w: 1080, h: 1080, print: nil, about: "Square social media post"),
        Size(name: "story", w: 1080, h: 1920, print: nil, about: "Tall story or reel cover"),
        Size(name: "wide_post", w: 1200, h: 630, print: nil, about: "Wide social media or link picture"),
    ].map { ($0.name, $0) })
    public struct Proof { public let pdf: PDFDocument, picture: NSImage, problems: [String] }

    private var web: WKWebView?, window: NSWindow?, loaded: CheckedContinuation<Void, Error>?
    public override init() { super.init() }

    public func webView(_ w: WKWebView, didFinish n: WKNavigation!) { loaded?.resume(); loaded = nil }
    public func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { loaded?.resume(throwing: e); loaded = nil }
    public func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { loaded?.resume(throwing: e); loaded = nil }
    public func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy { a.request.url?.isFileURL == true ? .allow : .cancel }

    /// Lays the page out in its folder and looks it over for the mistakes that ruin a print.
    public func proof(_ html: String, size: Size, folder: URL, expectQR: String? = nil) async throws -> Proof {
        let page = folder.appending(path: "page.html")
        let lock = "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; img-src file: data:; style-src 'unsafe-inline'; font-src file: data:\"><meta charset=\"utf-8\">"
        let base = "<style>html,body{margin:0;padding:0;-webkit-print-color-adjust:exact}body{display:flow-root}@page{margin:0}</style>"
        try (lock + base + html).write(to: page, atomically: true, encoding: .utf8)
        let c = WKWebViewConfiguration(); c.defaultWebpagePreferences.allowsContentJavaScript = false; c.websiteDataStore = .nonPersistent()
        let v = WKWebView(frame: .init(x: 0, y: 0, width: size.w, height: size.h), configuration: c); v.navigationDelegate = self
        // It needs a window to be drawn, so it gets an invisible one.
        let w = NSWindow(contentRect: .init(x: -30_000, y: -30_000, width: size.w, height: size.h), styleMask: .borderless, backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.contentView = v
        web = v; window = w; defer { web = nil; window = nil; w.close() }
        try await load(v, page, folder)
        try? await Task.sleep(for: .milliseconds(250))
        let long = size.name == "letter"
        let found = try await v.evaluateJavaScript(Self.inspect(size, long: long)) as? [String: Any] ?? [:]
        var problems = found["problems"] as? [String] ?? []
        let tall = max(size.h, (found["height"] as? NSNumber)?.intValue ?? size.h), pages = long ? max(1, Int((Double(tall) / Double(size.h)).rounded(.up))) : 1
        if long { v.setFrameSize(.init(width: size.w, height: size.h * pages)); try? await Task.sleep(for: .milliseconds(120)) }
        let doc = PDFDocument()
        for p in 0..<pages {
            let k = WKPDFConfiguration(); k.rect = .init(x: 0, y: p * size.h, width: size.w, height: size.h)
            guard let one = PDFDocument(data: try await v.pdf(configuration: k))?.page(at: 0) else { throw Failure("The page couldn't be drawn.") }
            doc.insert(size.print.flatMap { Self.fit(one, $0) } ?? one, at: p)
        }
        guard let first = doc.page(at: 0), let pic = Self.picture(first, width: 1100) else { throw Failure("The page couldn't be drawn.") }
        if let q = expectQR, !Self.codes(pic).contains(q) { problems.append("The QR code can't be scanned from the finished page. Make it bigger (at least 1 inch), pure black on white, with white space around it, and nothing on top.") }
        return Proof(pdf: doc, picture: pic, problems: Array(problems.prefix(14)))
    }
    func load(_ v: WKWebView, _ page: URL, _ folder: URL) async throws { try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in loaded = k; v.loadFileURL(page, allowingReadAccessTo: folder) } }
    public struct Failure: LocalizedError { public let errorDescription: String?; init(_ s: String) { errorDescription = s } }

    private static func fit(_ p: PDFPage, _ inches: CGSize) -> PDFPage? {
        let from = p.bounds(for: .mediaBox); var to = CGRect(x: 0, y: 0, width: inches.width * 72, height: inches.height * 72); let d = NSMutableData()
        guard let c = CGDataConsumer(data: d), let g = CGContext(consumer: c, mediaBox: &to, nil), let r = p.pageRef else { return nil }
        g.beginPDFPage(nil); g.scaleBy(x: to.width / from.width, y: to.height / from.height); g.translateBy(x: -from.minX, y: -from.minY); g.drawPDFPage(r); g.endPDFPage(); g.closePDF()
        return PDFDocument(data: d as Data)?.page(at: 0)
    }
    nonisolated public static func picture(_ p: PDFPage, width: Int) -> NSImage? {
        let b = p.bounds(for: .mediaBox), h = Int((Double(width) * b.height / b.width).rounded())
        guard let g = CGContext(data: nil, width: width, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        g.setFillColor(.white); g.fill(.init(x: 0, y: 0, width: width, height: h)); g.interpolationQuality = .high
        g.scaleBy(x: Double(width) / b.width, y: Double(h) / b.height); p.draw(with: .mediaBox, to: g)
        return g.makeImage().map { NSImage(cgImage: $0, size: .init(width: width, height: h)) }
    }
    /// The first page of a file, or the picture itself. The document has to stay open while its page is drawn.
    nonisolated public static func picture(file: String, width: Int) -> NSImage? {
        guard file.lowercased().hasSuffix("pdf") else { return NSImage(contentsOfFile: file) }
        guard let d = PDFDocument(url: URL(fileURLWithPath: file)), let p = d.page(at: 0) else { return nil }
        return withExtendedLifetime(d) { picture(p, width: width) }
    }
    nonisolated public static func data(_ i: NSImage, png: Bool = false) -> Data? {
        i.cgImage(forProposedRect: nil, context: nil, hints: nil).flatMap { NSBitmapImageRep(cgImage: $0).representation(using: png ? .png : .jpeg, properties: png ? [:] : [.compressionFactor: 0.82]) }
    }
    nonisolated public static func codes(_ i: NSImage) -> [String] {
        guard let c = i.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [] }
        let r = VNDetectBarcodesRequest(); r.symbologies = [.qr]; try? VNImageRequestHandler(cgImage: c).perform([r]); return (r.results ?? []).compactMap(\.payloadStringValue)
    }
    nonisolated public static func qr(_ text: String) -> Data? {
        guard let f = CIFilter(name: "CIQRCodeGenerator", parameters: ["inputMessage": Data(text.utf8), "inputCorrectionLevel": "Q"]), let o = f.outputImage?.transformed(by: .init(scaleX: 24, y: 24)), let c = CIContext().createCGImage(o, from: o.extent) else { return nil }
        return NSBitmapImageRep(cgImage: c).representation(using: .png, properties: [:])
    }
    /// Brings a picture into the job's folder, small enough to be quick and big enough to print well.
    nonisolated public static func bring(_ from: URL, to: URL) -> CGSize? {
        guard let s = CGImageSourceCreateWithURL(from as CFURL, nil), let c = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2400, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        let r = NSBitmapImageRep(cgImage: c), png = to.pathExtension == "png"
        guard let d = r.representation(using: png ? .png : .jpeg, properties: png ? [:] : [.compressionFactor: 0.88]), (try? d.write(to: to)) != nil else { return nil }
        return .init(width: c.width, height: c.height)
    }

    private static func inspect(_ s: Size, long: Bool) -> String { """
    (()=>{ const W=\(s.w), H=\(s.h), long=\(long), small=\(s.print == nil ? 22 : 10.5), out=[], seen=new Set(); let height=H;
      const say=t=>{ if(!seen.has(t)){ seen.add(t); out.push(t) } }, name=e=>'"'+(e.innerText||e.alt||e.tagName).trim().replace(/\\s+/g,' ').slice(0,50)+'"';
      for(const i of document.images) if(!i.complete||!i.naturalWidth) say('A picture did not load: '+(i.getAttribute('src')||'').slice(0,80)+'. Use only the file names you were given.');
        else { const b=i.getBoundingClientRect(), k=i.naturalWidth/Math.max(1,b.width); if(k<1.0&&b.width>150) say('The picture '+i.getAttribute('src')+' is stretched beyond its real size and will look blurry. Show it smaller.'); const f=getComputedStyle(i).objectFit, r=(b.width/b.height)/(i.naturalWidth/i.naturalHeight); if(f==='fill'&&b.height>4&&(r>1.04||r<0.96)) say('The picture '+i.getAttribute('src')+' is squashed. Use object-fit: cover or contain.') }
      const w=document.createTreeWalker(document.body,NodeFilter.SHOW_TEXT); let n, boxes=[];
      while(n=w.nextNode()){ if(!n.nodeValue.trim()) continue; const e=n.parentElement, c=getComputedStyle(e); if(c.visibility==='hidden'||c.display==='none'||+c.opacity===0) continue;
        const r=document.createRange(); r.selectNodeContents(n); const b=r.getBoundingClientRect(); if(b.width<1) continue; height=Math.max(height,b.bottom);
        if(b.left<-1||b.right>W+1||b.top<-1||(!long&&b.bottom>H+1)) say('Text runs off the page: '+name(e)); else if(b.left<14||b.right>W-14||b.top<14||(!long&&b.bottom>H-14)) say('Text is too close to the edge to print safely: '+name(e));
        if(parseFloat(c.fontSize)<small) say('Text is too small to read ('+Math.round(parseFloat(c.fontSize))+'px, use at least '+small+'): '+name(e));
        for(let p=e;p&&p!==document.body;p=p.parentElement){ const q=getComputedStyle(p); if(q.overflow!=='visible'||q.overflowX!=='visible'){ const z=p.getBoundingClientRect(); if(b.right>z.right+2||b.bottom>z.bottom+2||b.left<z.left-2||b.top<z.top-2){ say('Text is cut off inside its box: '+name(e)); break } } }
        boxes.push({b,e,t:n.nodeValue}) }
      for(let i=0;i<boxes.length&&i<220;i++) for(let j=i+1;j<boxes.length&&j<220;j++){ const a=boxes[i], b=boxes[j]; if(a.e.contains(b.e)||b.e.contains(a.e)) continue; const x=Math.min(a.b.right,b.b.right)-Math.max(a.b.left,b.b.left), y=Math.min(a.b.bottom,b.b.bottom)-Math.max(a.b.top,b.b.top); if(x>6&&y>Math.min(a.b.height,b.b.height)*0.45) say('Two pieces of text are on top of each other: '+name(a.e)+' and '+name(b.e)) }
      if(!document.body.innerText.trim()&&!document.images.length) say('The page is empty.');
      if(/\\[[^\\]]{2,40}\\]|lorem ipsum|\\bTBD\\b|XX+|555-\\d{4}/i.test(document.body.innerText)) say('There is placeholder text on the page. Leave out anything you do not know.');
      return {problems:out,height:Math.ceil(long?Math.max(height,document.documentElement.scrollHeight>H+4?document.documentElement.scrollHeight:0):H)} })()
    """ }
}
