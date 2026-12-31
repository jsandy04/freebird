#!/usr/bin/python3 -I
# A pretend dashboard that behaves like the hard ones: it loads late, moves while it loads, throws its buttons away and draws them again,
# has ten buttons with the same name, a chart that is only a picture, and a long table that only keeps the rows you can see.
# It moves down once a file called LOG.move exists, so a test can say when. Nothing leaves this Mac. python3 -I scripts/dash-site.py PORT LOG      then open / (LOG gets every click the page really felt)
import os, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import unquote
LOG = sys.argv[2]
PAGE = '''<!doctype html><meta charset=utf-8><title>Practice Insights</title><style>body{font:16px system-ui;margin:0;color:#222}header{padding:12px 20px;background:#eef2f4;font-weight:600}
nav{float:left;width:190px;padding:14px}nav div{padding:9px;cursor:pointer}main{margin-left:220px;padding:14px}.b{display:inline-block;padding:8px 14px;margin:4px;border:1px solid #99a;border-radius:7px;background:#fff;cursor:pointer}
#rows{height:200px;overflow:auto;border:1px solid #ccc;position:relative}#rows div{position:absolute;height:24px;padding:2px 8px}#pop{position:absolute;background:#fff;border:1px solid #888;padding:6px}#note{background:#fff3cd;padding:18px}</style>
<header>Practice Insights</header><nav id=n></nav><main><div id=note hidden>Some numbers are still being counted.</div><div id=bar>Loading…</div><canvas id=c width=560 height=170></canvas><div id=cards></div><div id=rows><p style="height:24000px;margin:0"></p></div></main>
<script>const said=k=>fetch('/felt?'+encodeURIComponent(k)),$=i=>document.getElementById(i);let range='Last 7 days',tab='Home',name='';
const B=(t,f,x='')=>{const d=document.createElement('div');d.className='b';d.setAttribute('role','button');d.tabIndex=0;d.textContent=t;d.onclick=()=>{said(t);f&&f()};if(x)d.setAttribute('aria-label',x);return d};
function menu(){const p=document.createElement('div');p.id='pop';p.setAttribute('role','menu');for(const t of['Today','Last 28 days','Last 90 days']){const i=document.createElement('div');i.setAttribute('role','menuitem');i.textContent=t;i.style.padding='8px';i.onclick=()=>{said(t);range=t;p.remove();draw()};p.append(i)}const r=$('bar').getBoundingClientRect();p.style.left=r.left+'px';p.style.top=(r.bottom+scrollY)+'px';document.body.append(p)}
function draw(){const b=$('bar');b.replaceChildren(B(range,menu,'Dates: '+range),B('Add filter',()=>{const i=document.createElement('input');i.placeholder='Filter name';i.style.font='inherit';i.onkeydown=e=>{if(e.key=='Enter'){said('typed');name=i.value;keep=false;draw()}};keep=true;b.append(i)}),B('Share'));if(name)b.append(' Filter: '+name)}
let keep=false;for(const t of['Home','Reports','Explore','Advertising']){const d=document.createElement('div');d.setAttribute('role','link');d.tabIndex=0;d.textContent=t;d.onclick=()=>{said(t);tab=t;document.title=t+' - Practice Insights';if(t=='Explore'){$('bar').replaceChildren(B('Blank exploration'));keep=true}else{keep=false;draw()}};$('n').append(d)}
setTimeout(draw,900);setInterval(async()=>{if($('note').hidden&&await(await fetch('/now')).text()=='move')$('note').hidden=false},400);setInterval(()=>{if(!keep&&!$('pop'))draw()},1100);
for(let i=0;i<10;i++)$('cards').append(B('More'));const g=$('c').getContext('2d');g.beginPath();for(let x=0;x<560;x+=8)g.lineTo(x,90+60*Math.sin(x/50));g.stroke();
const R=$('rows'),rows=()=>{R.querySelectorAll('div').forEach(e=>e.remove());const s=Math.floor(R.scrollTop/24);for(let i=s;i<s+10;i++){const d=document.createElement('div');d.style.top=i*24+'px';d.textContent='Campaign '+(i+1)+'   '+(i*37%991)+' clicks';R.append(d)}};R.onscroll=rows;rows()</script>'''
class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith('/felt?'): open(LOG, 'a').write(unquote(self.path[6:]) + '\n')
        d = PAGE.encode() if self.path == '/' else b'move' if self.path == '/now' and os.path.exists(LOG + '.move') else b'ok'
        self.send_response(200); self.send_header('Content-Type', 'text/html; charset=utf-8'); self.send_header('Content-Length', str(len(d))); self.end_headers(); self.wfile.write(d)
    def log_message(self, *a): pass
ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1])), Page).serve_forever()
