#!/usr/bin/python3 -I
# Takes in Freebird reports. They arrive locked and only their owner has the key, so this server can't read them.
# It can add a file and nothing else: no listing, no reading back, no accounts, no addresses kept.
import hashlib, os, re, secrets, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

BOX, START = os.environ['STATE_DIRECTORY'], b'FREEBIRD-REPORT-1\n'
MOST, EACH, ALL, ROOM, DAYS = 700_000, 12, 300, 150_000_000, 60       # bytes a report, a day from one place, a day in all, bytes in all, days kept
LETTERS = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'                             # none that look alike when read over the phone
lock, today, salt, seen, total = threading.Lock(), None, b'', {}, 0

def allowed(who):
    """Counts by a scrambled address that is forgotten every day."""
    global today, salt, seen, total
    d = time.strftime('%Y-%m-%d', time.gmtime())
    if d != today: today, salt, seen, total = d, secrets.token_bytes(16), {}, 0
    k = hashlib.sha256(salt + who.encode()).digest()[:12]
    if total >= ALL or seen.get(k, 0) >= EACH: return False
    seen[k] = seen.get(k, 0) + 1; total += 1; return True

def room():
    """Lets old ones go, and says whether there is space."""
    size, now = 0, time.time()
    for f in os.scandir(BOX):
        s = f.stat()
        if now - s.st_mtime > DAYS * 86400: os.unlink(f.path)
        else: size += s.st_size
    return size < ROOM

class Slot(BaseHTTPRequestHandler):
    server_version, sys_version, timeout = 'freebird', '', 20
    def say(self, code, words):
        b = words.encode(); self.send_response(code); self.send_header('Content-Type', 'text/plain; charset=utf-8'); self.send_header('Content-Length', str(len(b)))
        self.send_header('Cache-Control', 'no-store'); self.send_header('Connection', 'close'); self.end_headers(); self.wfile.write(b); self.close_connection = True
    def do_GET(self): self.say(200, 'Freebird reports go here.') if self.path == '/' else self.say(404, 'Nothing here.')
    def do_POST(self):
        n = self.headers.get('Content-Length', '')
        if self.path != '/report': return self.say(404, 'Nothing here.')
        if not re.fullmatch(r'\d{1,7}', n) or not 100 <= int(n) <= MOST: return self.say(413, 'Too big.')
        b = self.rfile.read(int(n))
        if len(b) != int(n) or not b.startswith(START): return self.say(400, 'Not a report.')
        with lock:
            if not allowed(self.headers.get('CF-Connecting-IP') or self.client_address[0]): return self.say(429, 'Too many today.')
            if not room(): return self.say(507, 'Full.')
            code = ''.join(secrets.choice(LETTERS) for _ in range(6)); name = os.path.join(BOX, time.strftime('%Y%m%d-%H%M%S', time.gmtime()) + '-' + code)
            with open(os.open(name + '.part', os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), 'wb') as f: f.write(b)
            os.rename(name + '.part', name + '.locked')
        self.say(200, code)
    def log_message(self, *a): pass

if __name__ == '__main__': ThreadingHTTPServer(('127.0.0.1', int(sys.argv[1]) if len(sys.argv) > 1 else 3410), Slot).serve_forever()
