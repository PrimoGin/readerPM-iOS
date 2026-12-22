"""Máy giả cho bài thử trên iPhone giả lập: NAS FTP (2121), NAS WebDAV (8081), qBittorrent 4 (18080)."""
import hashlib, http.server, json, os, threading, urllib.parse
from pyftpdlib.authorizers import DummyAuthorizer
from pyftpdlib.handlers import FTPHandler
from pyftpdlib.servers import FTPServer
from wsgidav.wsgidav_app import WsgiDAVApp
from cheroot import wsgi

ROOT = os.path.abspath('nas-gia')
os.makedirs(ROOT + '/Phim bộ', exist_ok=True)
data = hashlib.sha256(b'x').digest() * 700_000  # 22,4 MB
for name in ('Tập 1.mp4', 'Tập 2.mp4'):
    open(f'{ROOT}/Phim bộ/{name}', 'wb').write(data)
print('sha', hashlib.sha256(data).hexdigest())

auth = DummyAuthorizer(); auth.add_user('son', 'mat khau&1', ROOT, perm='elr')
handler = type('H', (FTPHandler,), {'authorizer': auth, 'use_sendfile': False})
threading.Thread(target=FTPServer(('127.0.0.1', 2121), handler).serve_forever, daemon=True).start()
dav = WsgiDAVApp({'provider_mapping': {'/': ROOT}, 'simple_dc': {'user_mapping': {'*': {'son': {'password': 'mat khau&1'}}}},
                  'http_authenticator': {'accept_basic': True, 'accept_digest': False}, 'verbose': 0})
threading.Thread(target=wsgi.Server(('127.0.0.1', 8081), dav).start, daemon=True).start()


class Files(http.server.BaseHTTPRequestHandler):
    """Các file trong research/tieng ở cổng 8090, cho đọc từng khúc."""
    protocol_version = 'HTTP/1.1'
    def log_message(self, *a): pass
    def do_GET(self):
        f = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tieng', os.path.basename(self.path))
        if not os.path.isfile(f): self.send_response(404); self.send_header('Content-Length', '0'); self.end_headers(); return
        d = open(f, 'rb').read(); r = self.headers.get('Range'); a, z = 0, len(d) - 1
        if r:
            x, _, y = r.split('=')[1].partition('-'); a = int(x); z = min(z, int(y or z))
        self.send_response(206 if r else 200); self.send_header('Accept-Ranges', 'bytes')
        if r: self.send_header('Content-Range', f'bytes {a}-{z}/{len(d)}')
        self.send_header('Content-Length', str(z - a + 1)); self.end_headers()
        try: self.wfile.write(d[a:z + 1])
        except OSError: pass


threading.Thread(target=http.server.ThreadingHTTPServer(('127.0.0.1', 8090), Files).serve_forever, daemon=True).start()

items = [{'hash': 'a1', 'name': 'Phim bộ', 'state': 'downloading', 'progress': .42, 'dlspeed': 5_000_000, 'size': 8_000_000_000, 'eta': 900,
          'content_path': '/srv/disk/data/Phim bộ'},
         {'hash': 'b2', 'name': 'Tập 2.mp4', 'state': 'uploading', 'progress': 1, 'dlspeed': 0, 'size': len(data), 'eta': 8640000,
          'content_path': '/srv/disk/data/Phim bộ/Tập 2.mp4'}]


class QBit(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass

    def reply(self, code, text='', cookie=None):
        b = text.encode(); self.send_response(code); self.send_header('Content-Length', str(len(b)))
        if cookie: self.send_header('Set-Cookie', cookie)
        self.end_headers(); self.wfile.write(b)

    def go(self):
        form = dict(urllib.parse.parse_qsl(self.rfile.read(int(self.headers.get('Content-Length') or 0)).decode()))
        path = urllib.parse.urlparse(self.path).path.removeprefix('/api/v2/')
        if self.headers.get('Origin') != 'http://127.0.0.1:18080': return self.reply(401)
        if path == 'auth/login':
            ok = form == {'username': 'admin', 'password': 'a&b=c+d'}
            return self.reply(200, 'Ok.' if ok else 'Fails.', 'SID=xyz; HttpOnly; path=/' if ok else None)
        if 'SID=xyz' not in (self.headers.get('Cookie') or ''): return self.reply(403)
        if path == 'app/version': return self.reply(200, 'v4.6.7')
        if path == 'torrents/info': return self.reply(200, json.dumps(items))
        if path == 'torrents/add':
            items.insert(0, {'hash': 'c3', 'name': form['urls'][:40], 'state': 'metaDL', 'progress': 0, 'size': 0}); return self.reply(200, 'Ok.')
        for command, state in (('pause', 'pausedDL'), ('resume', 'downloading')):
            if path == 'torrents/' + command:
                for i in items:
                    if i['hash'] == form['hashes']: i['state'] = state
                return self.reply(200)
        if path == 'torrents/delete':
            items[:] = [i for i in items if i['hash'] != form['hashes']]; return self.reply(200)
        self.reply(404)
    do_GET = do_POST = go


print('sẵn sàng', flush=True)
http.server.ThreadingHTTPServer(('127.0.0.1', 18080), QBit).serve_forever()
