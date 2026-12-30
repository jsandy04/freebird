# A pretend "send a message" page for testing the lock. Usage: python3 -I scripts/lock-page.py PORT sent.txt
import http.server,sys
P='''<!doctype html><title>Test Messages</title><body style="font:18px system-ui;margin:40px;max-width:520px"><h1>New message</h1>
<p><label>To <input id=to aria-label="To" style="font:inherit;width:100%"></label></p><p><label>Message <textarea id=m aria-label="Message" rows=5 style="font:inherit;width:100%"></textarea></label></p>
<button style="font:inherit;padding:8px 20px" onclick="fetch('/sent?to='+encodeURIComponent(to.value)+'&m='+encodeURIComponent(m.value)).then(()=>{s.textContent='Message sent.'})">Send</button><p id=s role=status></p><p><input type=file aria-label="Attach a file" onchange="document.getElementById('f').textContent='Attached: '+this.files[0].name"> <span id=f></span></p><button onclick="if(this.textContent=='Next'){this.textContent='Submit'}else{fetch('/sent?flip')}">Next</button>'''
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(s):
        if s.path.startswith('/sent'): open(sys.argv[2],'a').write(s.path+'\n')
        s.send_response(200); s.send_header('Content-Type','text/html'); s.end_headers(); s.wfile.write(P.encode())
    def log_message(s,*a): pass
http.server.HTTPServer(('127.0.0.1',int(sys.argv[1])),H).serve_forever()
