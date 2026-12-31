import AppKit
import PDFKit
import WebKit

/// Turns a finished design into one Canva can take apart: every line of text, photo and block of color as its own piece, exactly where it was.
/// Canva reads a web page well when each piece is simple. The designer's page isn't, so it is measured after it is drawn and written out again.
extension Press {
    /// The page again as simple pieces, and how different that looks, from 0 to 1.
    func pieces(_ folder: URL, size: Size) async throws -> (html: String, off: Double)? {
        let c = WKWebViewConfiguration(); c.defaultWebpagePreferences.allowsContentJavaScript = false; c.websiteDataStore = .nonPersistent()
        func draw(_ name: String, _ then: (WKWebView) async throws -> Void) async throws {
            let v = WKWebView(frame: .init(x: 0, y: 0, width: size.w, height: size.h), configuration: c); v.navigationDelegate = self
            let w = NSWindow(contentRect: .init(x: -30_000, y: -30_000, width: size.w, height: size.h), styleMask: .borderless, backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.contentView = v; defer { w.close() }
            try await load(v, folder.appending(path: name), folder); try? await Task.sleep(for: .milliseconds(200)); try await then(v)
        }
        func look(_ v: WKWebView) async throws -> CGImage? {
            let k = WKPDFConfiguration(); k.rect = .init(x: 0, y: 0, width: size.w, height: size.h)
            return PDFDocument(data: try await v.pdf(configuration: k))?.page(at: 0).flatMap { Self.picture($0, width: 240) }?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        }
        var before: CGImage?, after: CGImage?, html: String?
        try await draw("good.html") { v in before = try await look(v); html = try await v.evaluateJavaScript(Self.takeApart(size)) as? String }
        guard let html, html.contains("data-document-role") else { return nil }
        let flat = folder.appending(path: "canva.html"); try html.write(to: flat, atomically: true, encoding: .utf8)
        try await draw("canva.html") { v in after = try await look(v) }
        guard let before, let after else { return nil }
        return (html, Self.apart(before, after))
    }
    /// For the tester.
    public func tryPieces(_ folder: URL, w: Int, h: Int) async -> (Bool, String) {
        do { guard let t = try await pieces(folder, size: Size(name: "test", w: w, h: h, print: nil, about: "")) else { return (false, "nothing came out") }; return (t.off < 0.035, "\(t.html.components(separatedBy: "position:absolute").count - 1) pieces, \(t.off < 0.035 ? "the same to the eye" : "looks different: \(t.off)")") } catch { return (false, error.localizedDescription) }
    }
    /// How different two pictures are, from 0 to 1.
    nonisolated static func apart(_ a: CGImage, _ b: CGImage) -> Double {
        func gray(_ i: CGImage) -> [UInt8] {
            var d = [UInt8](repeating: 0, count: 120 * 160); d.withUnsafeMutableBytes { p in CGContext(data: p.baseAddress, width: 120, height: 160, bitsPerComponent: 8, bytesPerRow: 120, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?.draw(i, in: .init(x: 0, y: 0, width: 120, height: 160)) }; return d
        }
        let x = gray(a), y = gray(b); return zip(x, y).reduce(0.0) { $0 + abs(Double($1.0) - Double($1.1)) } / 255 / Double(x.count)
    }
    /// Measures every piece on the drawn page.
    nonisolated private static func takeApart(_ s: Size) -> String { #"""
    (()=>{ const W=\#(s.w), H=\#(s.h), pages=[], n2=v=>Math.round(v*100)/100, esc=t=>t.replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');
      // Decorations that aren't real elements become real ones first.
      const extra=[]; for(const e of document.body.querySelectorAll('*')) for(const p of ['::before','::after']){ const c=getComputedStyle(e,p); if(c.content==='none'||c.content==='normal'||c.display==='none') continue;
        const x=document.createElement('span'); for(const k of c) x.style.setProperty(k,c.getPropertyValue(k)); x.style.removeProperty('content'); const m=c.content.match(/^"(.*)"$/s); if(m) x.textContent=m[1]; extra.push([e,p,x]) }
      if(extra.length){ const st=document.createElement('style'); st.textContent='*::before,*::after{content:none!important}'; document.head.appendChild(st); for(const [e,p,x] of extra) p==='::before'?e.prepend(x):e.append(x) }
      const clear=c=>{ if(!c||c==='transparent') return true; const m=c.match(/rgba?\(([^)]+)\)/); if(!m) return false; const p=m[1].split(/[ ,\/]+/); return p.length>3&&+p[3]===0 };
      const put=(b,css,inner,tag)=>{ const p=Math.max(0,Math.floor((b.top+b.height/2)/H)); (pages[p]=pages[p]||[]).push('<'+(tag||'div')+' style="position:absolute;left:'+n2(b.left)+'px;top:'+n2(b.top-p*H)+'px;width:'+n2(b.width)+'px;height:'+n2(b.height)+'px;'+css.replace(/"/g,"'")+'"'+(tag==='img'?inner+'>':'>'+(inner||'')+'</div>')) };
      const round=c=>{ const r=[c.borderTopLeftRadius,c.borderTopRightRadius,c.borderBottomRightRadius,c.borderBottomLeftRadius]; return r.some(x=>parseFloat(x))?'border-radius:'+r.map(x=>x.split(' ')[0]).join(' ')+';':'' };
      const clip=e=>{ for(let p=e.parentElement;p&&p!==document.body;p=p.parentElement){ const c=getComputedStyle(p); if(c.overflow!=='visible') return {b:p.getBoundingClientRect(),c} } return null };
      const picture=(e,src,b,c,fit,pos,o)=>{ const w=['Top','Right','Bottom','Left'].map(k=>parseFloat(c['border'+k+'Width'])||0), r=round(c); if(w[0]&&!clear(c.borderTopColor)) put(b,'background:'+c.borderTopColor+';'+r+o);
        let q={left:b.left+w[3],top:b.top+w[0],width:b.width-w[1]-w[3],height:b.height-w[0]-w[2]}; const s=' src="'+src+'" alt=""', css='object-fit:'+fit+';object-position:'+pos+';'+(c.mixBlendMode!=='normal'?'mix-blend-mode:'+c.mixBlendMode+';':'')+(c.filter!=='none'?'filter:'+c.filter+';':'')+o, z=clip(e);
        if(z&&(q.left<z.b.left-1||q.top<z.b.top-1||q.left+q.width>z.b.right+1||q.top+q.height>z.b.bottom+1||parseFloat(z.c.borderTopLeftRadius))) put({left:z.b.left,top:z.b.top,width:z.b.width,height:z.b.height},'overflow:hidden;'+round(z.c),'<img'+s+' style="position:absolute;left:'+n2(q.left-z.b.left)+'px;top:'+n2(q.top-z.b.top)+'px;width:'+n2(q.width)+'px;height:'+n2(q.height)+'px;'+css+'">');
        else put(q,css+r,s,'img') };
      const box=(e,c,o)=>{ const b=e.getBoundingClientRect(); if(b.width<0.5||b.height<0.5) return; const g=c.backgroundImage, u=g.match(/url\("?([^")]+)"?\)/), r=round(c), sides=['Top','Right','Bottom','Left'].map(k=>({w:parseFloat(c['border'+k+'Width'])||0,c:c['border'+k+'Color'],s:c['border'+k+'Style']})), same=sides.every(x=>x.w===sides[0].w&&x.c===sides[0].c), line=sides[0].w&&same&&sides[0].s!=='none'&&!clear(sides[0].c);
        let css=''; if(!clear(c.backgroundColor)) css+='background-color:'+c.backgroundColor+';'; if(g!=='none'&&!u) css+='background-image:'+g+';'; if(line) css+='box-sizing:border-box;border:'+sides[0].w+'px '+sides[0].s+' '+sides[0].c+';';
        if(c.boxShadow!=='none') css+='box-shadow:'+c.boxShadow+';'; if(css) put(b,css+r+o); if(u) picture(e,u[1].split('/').pop(),b,{...['Top','Right','Bottom','Left'].reduce((a,k)=>(a['border'+k+'Width']='0',a),{}),borderTopLeftRadius:c.borderTopLeftRadius,borderTopRightRadius:c.borderTopRightRadius,borderBottomRightRadius:c.borderBottomRightRadius,borderBottomLeftRadius:c.borderBottomLeftRadius,mixBlendMode:'normal',filter:'none',borderTopColor:'transparent'},c.backgroundSize.includes('contain')?'contain':'cover',c.backgroundPosition,o);
        if(!line) sides.forEach((x,i)=>{ if(!x.w||x.s==='none'||clear(x.c)) return; put(i===0?{left:b.left,top:b.top,width:b.width,height:x.w}:i===2?{left:b.left,top:b.bottom-x.w,width:b.width,height:x.w}:i===1?{left:b.right-x.w,top:b.top,width:x.w,height:b.height}:{left:b.left,top:b.top,width:x.w,height:b.height},'background-color:'+x.c+';'+o) }) };
      const caps=(t,c)=>c.textTransform==='uppercase'?t.toUpperCase():c.textTransform==='lowercase'?t.toLowerCase():c.textTransform==='capitalize'?t.replace(/\b\p{L}/gu,x=>x.toUpperCase()):t;
      const isInline=e=>getComputedStyle(e).display==='inline';
      // All the words that flow together in one block, line by line as they were really set.
      const text=(host,o)=>{ const words=[]; const walk=x=>{ for(const n of x.childNodes){ if(n.nodeType===3){ const c=getComputedStyle(n.parentElement); for(const m of n.nodeValue.matchAll(/\S+/g)){ const r=document.createRange(); r.setStart(n,m.index); r.setEnd(n,m.index+m[0].length); const b=r.getClientRects()[0]; if(b&&b.width) words.push({t:caps(m[0],c),b,c,gap:m.index>0||undefined,k:[c.fontSize,c.fontFamily].join()}) } } else if(n.nodeType===1&&n.tagName!=='IMG'&&isInline(n)&&getComputedStyle(n).position==='static') walk(n) } }; walk(host);
        const runs=[]; for(const w of words){ const l=runs[runs.length-1]; if(l&&l[0].k===w.k) l.push(w); else runs.push([w]) }
        for(const run of runs){ const c=run[0].c, size=parseFloat(c.fontSize), lines=[]; for(const w of run){ const l=lines[lines.length-1]; if(l&&Math.abs(l[0].b.top-w.b.top)<size*0.5) l.push(w); else lines.push([w]) }
          const L=Math.min(...lines.map(l=>l[0].b.left)), R=Math.max(...lines.map(l=>l[l.length-1].b.right)), f=run[0].b, step=lines.length>1?(lines[lines.length-1][0].b.top-f.top)/(lines.length-1):(parseFloat(c.lineHeight)||f.height), slack=Math.max(8,(R-L)*0.07), al=c.textAlign.replace('-webkit-','').replace('start','left').replace('end','right').replace('justify','left');
          let left=L, w=R-L; if(al==='center'){ const s=Math.min(slack/2,Math.max(0,L-2),Math.max(0,W-R-2)); left=L-s; w+=2*s } else if(al==='right'){ const s=Math.min(slack,Math.max(0,L-2)); left=L-s; w+=s } else w+=Math.min(slack,Math.max(0,W-R-2));
          const st=q=>'color:'+q.color+';font-weight:'+q.fontWeight+';font-style:'+q.fontStyle+';'+(q.textDecorationLine!=='none'?'text-decoration:'+q.textDecorationLine+';':''), base=st(c);
          const html=lines.map(l=>{ let h=''; for(let i=0;i<l.length;i++){ const q=st(l[i].c), sp=i&&l[i].b.left-l[i-1].b.right>size*0.08?' ':''; h+=sp+(q===base?esc(l[i].t):'<span style="'+q+'">'+esc(l[i].t)+'</span>') } return h }).join('<br>');
          put({left,top:f.top+f.height/2-step/2,width:w,height:step*lines.length},"font-family:"+c.fontFamily.split(',')[0].replace(/"/g,"'")+';font-size:'+size+'px;line-height:'+n2(step)+'px;letter-spacing:'+c.letterSpacing+';text-align:'+al+';white-space:nowrap;'+(c.textShadow!=='none'?'text-shadow:'+c.textShadow+';':'')+base+o,html) } };
      const go=(e,op)=>{ const c=getComputedStyle(e); if(c.display==='none') return; op*=+c.opacity; if(op<=0.01) return; const o=op<0.995?'opacity:'+n2(op)+';':'', shown=c.visibility!=='hidden', b=e.getBoundingClientRect();
        if(shown){ if(e.tagName==='IMG'){ picture(e,e.getAttribute('src'),b,c,c.objectFit,c.objectPosition,o); return } if(e.tagName.toLowerCase()==='svg'){ put(b,o,e.outerHTML); return } if(e!==document.body) box(e,c,o); else if(c.backgroundImage!=='none') box(e,c,o); if(c.display!=='inline'||c.position!=='static') text(e,o) }
        const kids=[...e.children].map((k,i)=>{ const q=getComputedStyle(k); return {k,i,z:q.position==='static'?-0.5:(parseInt(q.zIndex)||0)} }); kids.sort((a,b)=>a.z-b.z||a.i-b.i); for(const {k} of kids) go(k,op) };
      go(document.body,1);
      const bg=[document.body,document.documentElement].map(e=>getComputedStyle(e).backgroundColor).find(x=>!clear(x))||'#ffffff';
      return '<!DOCTYPE html><html><head><meta charset="utf-8"><title>Design</title><style>html,body{margin:0;padding:0}.page{position:relative;overflow:hidden;width:'+W+'px;height:'+H+'px;background-color:'+bg+'}</style></head><body>'+Array.from({length:Math.max(1,pages.length)},(_,i)=>'<div class="page" data-document-role="page" data-label="Page '+(i+1)+'">'+(pages[i]||[]).join('\n')+'</div>').join('')+'</body></html>' })()
    """# }
}
