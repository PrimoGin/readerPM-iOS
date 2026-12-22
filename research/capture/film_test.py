"""Thử PagePlayerScript trong Chrome: chọn đúng phim, tua, đổi tốc độ. Toàn màn hình kiểu iPhone thì giả lập hàm."""
import pathlib, subprocess, tempfile, threading, http.server, functools
from playwright.sync_api import sync_playwright
root = pathlib.Path(__file__).resolve().parents[2]
src = (root / 'Sources/Browser/PagePlayer.swift').read_text().split('#"""\n')[1].split('\n"""#')[0]
tmp = pathlib.Path(tempfile.mkdtemp())
for name, sec in (('phim', 60), ('qc', 8), ('dai', 90)):
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'lavfi', '-i', f'testsrc=s=160x90:r=5:d={sec}', '-c:v', 'libvpx', '-g', '10', str(tmp / f'{name}.webm')], check=True)
(tmp / 'a.html').write_text('<video id=q src=qc.webm muted autoplay loop></video><video id=p src=phim.webm muted autoplay></video>')
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):  # có Range thì mới tua được
        r = self.headers.get('Range'); f = tmp / self.path.lstrip('/')
        if not r or not f.is_file(): return super().do_GET()
        d = f.read_bytes(); a, _, z = r.split('=')[1].partition('-'); a = int(a); z = int(z or len(d) - 1)
        self.send_response(206); self.send_header('Content-Type', 'video/webm'); self.send_header('Accept-Ranges', 'bytes')
        self.send_header('Content-Range', f'bytes {a}-{z}/{len(d)}'); self.send_header('Content-Length', str(z - a + 1)); self.end_headers()
        self.wfile.write(d[a:z + 1])
srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(H, directory=str(tmp)))
threading.Thread(target=srv.serve_forever, daemon=True).start()
fake = """window.webkit={messageHandlers:{film:{postMessage:m=>(window.got=window.got||[]).push(m)}}};
var P=HTMLVideoElement.prototype;Object.defineProperty(P,'webkitSupportsFullscreen',{get(){return this.readyState>0}});
P.webkitEnterFullscreen=function(){window.wide=this.id};P.webkitSupportsPresentationMode=function(){return true};
P.webkitSetPresentationMode=function(m){this.webkitPresentationMode=m;this.dispatchEvent(new Event('webkitpresentationmodechanged'))};"""
with sync_playwright() as p:
    b = p.chromium.launch(executable_path='/usr/bin/google-chrome')
    g = b.new_page(); g.add_init_script(fake + src)
    g.goto(f'http://127.0.0.1:{srv.server_port}/a.html'); g.wait_for_function('window.got&&got.length'); g.wait_for_timeout(500)
    do = lambda c, x=0: g.evaluate(f"__rpmFilm('{c}',{x})")
    s = do('state'); print(s); assert s['on'] and 59 < s['length'] < 61 and not s['paused']
    s = do('rate', 1.5); assert s['rate'] == 1.5
    do('skip', 10); g.wait_for_timeout(300); t = do('state')['time']; assert 10 < t < 14, t
    do('skip', 500); g.wait_for_timeout(300); assert 58 < do('state')['time'] <= 60.5
    do('skip', -500); g.wait_for_timeout(300); assert do('state')['time'] < 3
    assert do('toggle')['paused'] and not do('toggle')['paused']
    do('full'); assert g.evaluate('wide') == 'p'
    assert do('float')['floating'] and not do('float')['floating']
    # đổi sang tập khác, ngắn hoặc dài hơn, trên cùng trình phát hay trình phát mới
    g.evaluate("p.remove()"); g.wait_for_timeout(100); assert not do('state')['on']
    g.evaluate("(()=>{var v=document.createElement('video');v.id='d';v.muted=true;v.src='dai.webm';document.body.append(v);v.play()})()")
    g.wait_for_timeout(700); s = do('state'); assert 89 < s['length'] < 91, s
    print('ĐẠT', g.evaluate('got.length'), 'tin'); b.close()
