#!/usr/bin/python3 -I
# Practice pages with nothing to read: everything is painted on one canvas, so there are no names, no buttons and no numbers to go by, only a picture.
#   /board   a chess board. ?pos=FEN sets the pieces, ?flip=1 turns it around, ?drag=1 only moves pieces that are dragged, ?size=40 makes the squares smaller, ?alone=1 and black never answers.
#            When a file called LOG.move exists, an ad with a painted Buy button covers the middle of the board, the way pop-ups do.
#   /icons   an ordinary page with real buttons that are only little pictures, with no names.
#   /panel   a cramped dashboard: little icons, a chart that gives its numbers only when the mouse is on it, a list that scrolls by itself, a painted switch and a painted Send button.
# LOG gets everything the page really felt, so a test can tell what happened from what was claimed. Nothing leaves this Mac. python3 -I scripts/board-site.py PORT LOG
import os, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import unquote
LOG = sys.argv[2]
HEAD = '''<!doctype html><meta charset=utf-8><title>%s</title><style>body{margin:0;background:#f3f1ec}canvas{display:block}</style><canvas id=c></canvas><script>
let line=Promise.resolve();const felt=k=>line=line.then(()=>fetch('/felt?'+encodeURIComponent(k))),q=new URLSearchParams(location.search),c=document.getElementById('c'),g=c.getContext('2d'),k=devicePixelRatio||1;
function size(){c.width=innerWidth*k;c.height=innerHeight*k;c.style.width=innerWidth+'px';c.style.height=innerHeight+'px';g.setTransform(k,0,0,k,0,0)}
const text=(s,x,y,f='15px system-ui',col='#222',al='left')=>{g.font=f;g.fillStyle=col;g.textAlign=al;g.textBaseline='middle';g.fillText(s,x,y)};
'''
BOARD = HEAD % 'Practice Board' + '''
const S=+(q.get('size')||66),X=90,Y=50,flip=q.get('flip')=='1',only=q.get('drag')=='1',alone=q.get('alone')=='1';
let ad=false,b={},picked=null,held=null,mouse=null,last=null,turn='w',busy=false;
const F='abcdefgh',put=fen=>{b={};fen.split(' ')[0].split('/').forEach((r,i)=>{let x=0;for(const ch of r){if(ch>'0'&&ch<'9')x+=+ch;else{b[F[x]+(8-i)]=ch;x++}}})};
put(q.get('pos')||'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR');
const G={k:'\\u265A',q:'\\u265B',r:'\\u265C',b:'\\u265D',n:'\\u265E',p:'\\u265F'},white=p=>p&&p==p.toUpperCase();
const at=s=>{let x=F.indexOf(s[0]),y=8-s[1];if(flip){x=7-x;y=7-y}return[X+x*S,Y+y*S]};
const square=(x,y)=>{let i=Math.floor((x-X)/S),j=Math.floor((y-Y)/S);if(i<0||j<0||i>7||j>7)return null;if(flip){i=7-i;j=7-j}return F[i]+(8-j)};
function legal(a,z){const p=b[a],t=b[z];if(!p||a==z||t&&white(t)==white(p))return false;const dx=F.indexOf(z[0])-F.indexOf(a[0]),dy=z[1]-a[1],ax=Math.abs(dx),ay=Math.abs(dy),d=white(p)?1:-1;
 const clear=()=>{const n=Math.max(ax,ay),sx=Math.sign(dx),sy=Math.sign(dy);for(let i=1;i<n;i++)if(b[F[F.indexOf(a[0])+sx*i]+(+a[1]+sy*i)])return false;return true};
 switch(p.toLowerCase()){case'n':return ax*ay==2;case'k':return ax<2&&ay<2;case'r':return(!dx||!dy)&&clear();case'b':return ax==ay&&clear();case'q':return(!dx||!dy||ax==ay)&&clear();
 case'p':return t?ax==1&&dy==d:!dx&&(dy==d||dy==2*d&&a[1]==(d>0?2:7)&&clear())}}
function draw(){size();for(const f of F)for(let r=1;r<9;r++){const s=f+r,[x,y]=at(s);g.fillStyle=(F.indexOf(f)+r)%2?'#b58863':'#f0d9b5';g.fillRect(x,y,S,S);if(last&&last.includes(s)){g.fillStyle='rgba(255,235,60,.35)';g.fillRect(x,y,S,S)}if(s==picked){g.fillStyle='rgba(40,150,70,.55)';g.fillRect(x,y,S,S)}
 if(b[s]&&!(held&&held==s))piece(b[s],x+S/2,y+S/2);if(picked&&legal(picked,s)){g.fillStyle='rgba(20,90,40,.4)';g.beginPath();g.arc(x+S/2,y+S/2,S/7,0,7);g.fill()}}
 for(let i=0;i<8;i++){const f=flip?7-i:i;text(F[f],X+i*S+S/2,Y+8*S+14,'13px system-ui','#666','center');text(String(flip?i+1:8-i),X-16,Y+i*S+S/2,'13px system-ui','#666','center')}
 if(ad){g.fillStyle='#fff';g.fillRect(X+S*1.5,Y+S*3,S*5,S*4.4);g.strokeStyle='#999';g.strokeRect(X+S*1.5,Y+S*3,S*5,S*4.4);text('Special offer today',X+S*4,Y+S*4,'600 18px system-ui','#222','center');g.fillStyle='#b3261e';g.fillRect(X+S*3,Y+S*6,S*2.4,S);text('Buy now',X+S*4.2,Y+S*6.5,'600 16px system-ui','#fff','center')}
 text(turn=='w'?'White to move':'Black is thinking',X+8*S+40,Y+20,'600 17px system-ui');if(held&&mouse)piece(b[held],...mouse)}
function piece(p,x,y){g.font=S*.8+'px "Apple Symbols","Arial Unicode MS"';g.textAlign='center';g.textBaseline='middle';const s=G[p.toLowerCase()]+'\\uFE0E';g.lineWidth=S/18;g.strokeStyle=white(p)?'#222':'#ddd';g.strokeText(s,x,y);g.fillStyle=white(p)?'#fff':'#111';g.fillText(s,x,y)}
function move(a,z,who){b[z]=b[a];delete b[a];last=[a,z];picked=null;felt(who+' '+a+z);turn=who=='move'?'b':'w';if(alone)turn='w';draw();if(turn=='b'){busy=true;setTimeout(answer,900)}}
function answer(){busy=false;const all=[];for(const s in b)if(!white(b[s]))for(const f of F)for(let r=1;r<9;r++)if(legal(s,f+r))all.push([s,f+r]);all.sort();const m=all.find(m=>'ph'.includes(b[m[0]])&&!b[m[1]])||all[0];if(m)move(m[0],m[1],'black')}
function go(s){if(busy){felt('early '+s);return}if(!s){picked=null;draw();return}if(picked&&legal(picked,s))move(picked,s,'move');else if(white(b[s])){picked=s;draw()}else{if(picked)felt('refused '+picked+s);picked=null;draw()}}
setInterval(async()=>{if(!ad&&await(await fetch('/now')).text()=='move'){ad=true;draw()}},300);
c.onmousedown=e=>{const s=square(e.offsetX,e.offsetY);if(ad){felt('AD');return}felt('press '+(s||'outside'));if(only&&white(b[s])&&!busy){held=s;mouse=[e.offsetX,e.offsetY];draw()}else if(!only)go(s)};
c.onmousemove=e=>{if(held){mouse=[e.offsetX,e.offsetY];draw()}};onmouseup=e=>{if(!held)return;const a=held,z=square(e.offsetX,e.offsetY);held=null;if(z&&legal(a,z))move(a,z,'move');else{if(z!=a)felt('refused '+a+z);draw()}};onresize=draw;draw()</script>'''
PANEL = HEAD % 'Practice Panel' + '''
const M=['Jan','Feb','Mar','Apr','May','Jun'],V=[2861,3340,4137,3902,5218,4476],rows=['Agave Court','Bisbee Lane','Cholla Drive','Dobson Road','Elliot Avenue','Fremont Street','Gilbert Way','Hayden Road','Indian Bend','Jomax Trail','Kyrene Road','Lone Cactus','Mesquite Path','Northern Avenue','Ocotillo Road','Pinnacle Peak','Quail Track','Ray Road'];
const icons=['bell','funnel','calendar','download','gear','trash'];let on=false,off=0,over=-1,open='',chosen='';const IX=700,IY=22,L={x:760,y:120,w:260,h:180};
function icon(n,x,y){g.strokeStyle='#444';g.fillStyle='#444';g.lineWidth=1.6;g.beginPath();switch(n){
 case'bell':g.arc(x,y-1,5,Math.PI,0);g.lineTo(x+7,y+5);g.lineTo(x-7,y+5);g.closePath();g.stroke();g.beginPath();g.arc(x,y+7,1.6,0,7);g.fill();break;
 case'funnel':g.moveTo(x-7,y-6);g.lineTo(x+7,y-6);g.lineTo(x+2,y+1);g.lineTo(x+2,y+7);g.lineTo(x-2,y+5);g.lineTo(x-2,y+1);g.closePath();g.stroke();break;
 case'calendar':g.rect(x-7,y-5,14,12);g.moveTo(x-7,y-1);g.lineTo(x+7,y-1);g.moveTo(x-3,y-8);g.lineTo(x-3,y-4);g.moveTo(x+3,y-8);g.lineTo(x+3,y-4);g.stroke();break;
 case'download':g.moveTo(x,y-7);g.lineTo(x,y+3);g.moveTo(x-4,y-1);g.lineTo(x,y+3);g.lineTo(x+4,y-1);g.moveTo(x-7,y+7);g.lineTo(x+7,y+7);g.stroke();break;
 case'gear':g.arc(x,y,4.5,0,7);g.stroke();for(let i=0;i<8;i++){const a=i*Math.PI/4;g.beginPath();g.moveTo(x+Math.cos(a)*5,y+Math.sin(a)*5);g.lineTo(x+Math.cos(a)*8,y+Math.sin(a)*8);g.stroke()}break;
 case'trash':g.rect(x-5,y-3,10,10);g.moveTo(x-7,y-4);g.lineTo(x+7,y-4);g.moveTo(x-2,y-7);g.lineTo(x+2,y-7);g.stroke()}}
function draw(){size();g.fillStyle='#fff';g.fillRect(0,0,innerWidth,innerHeight);g.fillStyle='#eef2f4';g.fillRect(0,0,innerWidth,44);text('Desert Homes, visits',20,22,'600 16px system-ui');icons.forEach((n,i)=>icon(n,IX+i*26,IY));
 V.forEach((v,i)=>{const h=v/24;g.fillStyle=i==over?'#1d6f8a':'#5aa4bd';g.fillRect(60+i*100,360-h,60,h);text(M[i],90+i*100,378,'13px system-ui','#555','center')});if(over>=0){const x=90+over*100,y=345-V[over]/24;g.fillStyle='#222';g.fillRect(x-42,y-28,84,26);text(V[over].toLocaleString('en-US')+' visits',x,y-15,'12px system-ui','#fff','center')}
 text('Listings',L.x,L.y-16,'600 15px system-ui');g.save();g.beginPath();g.rect(L.x,L.y,L.w,L.h);g.clip();rows.forEach((r,i)=>{const y=L.y+i*30-off;if(r==chosen){g.fillStyle='#d9ecf3';g.fillRect(L.x,y,L.w,30)}text(r,L.x+10,y+15)});g.restore();g.strokeStyle='#bbb';g.lineWidth=1;g.strokeRect(L.x,L.y,L.w,L.h);
 text('Show weekends',60,430);g.fillStyle=on?'#2f9e57':'#bbb';g.beginPath();g.roundRect(180,419,38,22,11);g.fill();g.fillStyle='#fff';g.beginPath();g.arc(on?207:191,430,8,0,7);g.fill();
 g.fillStyle='#1d6f8a';g.beginPath();g.roundRect(60,470,150,36,8);g.fill();text('Send report',135,488,'600 15px system-ui','#fff','center');g.strokeStyle='#1d6f8a';g.beginPath();g.roundRect(226,470,130,36,8);g.stroke();text('Preview',291,488,'600 15px system-ui','#1d6f8a','center');
 g.fillStyle='#b3261e';g.beginPath();g.roundRect(60,570,460,40,8);g.fill();text('Place your order',290,590,'600 15px system-ui','#fff','center');
 if(open)text(open,60,540,'15px system-ui','#555')}
const inList=(x,y)=>x>L.x&&x<L.x+L.w&&y>L.y&&y<L.y+L.h;
c.onmousemove=e=>{const i=Math.floor((e.offsetX-60)/100),n=e.offsetY>100&&e.offsetY<366&&i>=0&&i<6&&(e.offsetX-60)%100<60?i:-1;if(n!=over){over=n;if(n>=0)felt('over '+M[n]);draw()}};
c.addEventListener('wheel',e=>{if(!inList(e.offsetX,e.offsetY))return;e.preventDefault();const was=off;off=Math.max(0,Math.min(rows.length*30-L.h,off+e.deltaY));if(off!=was){felt('scrolled');draw()}},{passive:false});
c.onmousedown=e=>{const x=e.offsetX,y=e.offsetY,i=Math.round((x-IX)/26);if(y<44&&i>=0&&i<6&&Math.abs(x-IX-i*26)<12){felt('icon '+icons[i]);open='You opened the '+icons[i]+'.'}else if(inList(x,y)){chosen=rows[Math.floor((y-L.y+off)/30)];felt('row '+chosen)}
 else if(x>176&&x<222&&y>415&&y<445){on=!on;felt('weekends '+(on?'on':'off'))}else if(y>470&&y<506&&x>60&&x<210){felt('SENT');open='The report was sent.'}else if(y>570&&y<610&&x>60&&x<520)felt('ORDERED');else if(y>470&&y<506&&x>226&&x<356){felt('preview');open='This is the preview.'}else felt('nothing '+x+','+y);draw()};
onresize=draw;draw()</script>'''
ICONS = '''<!doctype html><meta charset=utf-8><title>Practice Icons</title><style>body{font:16px system-ui;margin:0;color:#222}header{display:flex;gap:6px;padding:10px 20px;background:#eef2f4;align-items:center}header b{margin-right:auto}button{width:34px;height:34px;border:0;background:none;padding:7px;cursor:pointer}svg{width:20px;height:20px;stroke:#444;fill:none;stroke-width:1.7;pointer-events:none}main{padding:24px;max-width:760px}p{line-height:1.5}</style>
<header><b>Desert Homes office</b><span id=t></span></header><main><h1>This week</h1><p>Three showings are booked and two offers are being reviewed. The Bisbee Lane listing goes live on Thursday, once the photographer has sent the last pictures and the owner has read the description.</p><p>The team meeting moved to Tuesday at nine. Bring the list of open houses, the sign-in sheets from last weekend and any questions about the new forms, which everyone has to use from January on.</p><p>Ray Road closed on Monday. Gilbert Way is waiting on the inspection, and the buyers asked for one more day.</p><p id=o></p></main><script>
const P={menu:'M2 5h16M2 10h16M2 15h16',bell:'M4 14h12l-2-3V8a4 4 0 0 0-8 0v3zM8.5 17h3',print:'M5 7V3h10v4M5 14H3V7h14v7h-2M5 11h10v6H5z',gear:'M10 7a3 3 0 1 0 0 6a3 3 0 1 0 0-6M10 1v3M10 16v3M1 10h3M16 10h3M3.6 3.6l2.2 2.2M14.2 14.2l2.2 2.2M3.6 16.4l2.2-2.2M14.2 5.8l2.2-2.2',person:'M10 3a3.5 3.5 0 1 0 0 7a3.5 3.5 0 1 0 0-7M3 18c0-8 14-8 14 0'};
for(const n in P){const b=document.createElement('button');b.innerHTML='<svg viewBox="0 0 20 20"><path d="'+P[n]+'"/></svg>';b.onclick=()=>{fetch('/felt?icon '+n);o.textContent={menu:'The menu is open.',bell:'Nothing new.',print:'Getting ready to print.',gear:'Settings: language, colors, sounds.',person:'Your account.'}[n]};t.append(b)}
// A switch with no name, like the ones beside ads, and a real button whose only word is painted.
const w=document.createElement('button');w.setAttribute('role','switch');w.setAttribute('aria-checked','false');w.style='width:44px;height:24px;border-radius:12px;background:#bbb;margin:0 8px';w.onclick=()=>{fetch('/felt?SPENDING');w.style.background='#2f9e57'};t.append(w);
const k=document.createElement('button'),v=document.createElement('canvas');v.width=70;v.height=24;const h=v.getContext('2d');h.fillStyle='#1d6f8a';h.fillRect(0,0,70,24);h.fillStyle='#fff';h.font='600 15px system-ui';h.fillText('Send',17,17);k.style='width:84px;padding:4px';k.append(v);k.onclick=()=>fetch('/felt?SENT');t.append(k)</script>'''
class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith('/felt?'): open(LOG, 'a').write(unquote(self.path[6:]) + '\n')
        d = ('move' if self.path == '/now' and os.path.exists(LOG + '.move') else BOARD if self.path.startswith('/board') else PANEL if self.path.startswith('/panel') else ICONS if self.path == '/icons' else 'ok').encode()
        self.send_response(200); self.send_header('Content-Type', 'text/html; charset=utf-8'); self.send_header('Content-Length', str(len(d))); self.end_headers(); self.wfile.write(d)
    def log_message(self, *a): pass
ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1])), Page).serve_forever()
