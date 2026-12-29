import threading,http.server,functools
from playwright.sync_api import sync_playwright
P={'native':"<video id=v></video><script>v.src='/a/film.m3u8'</script>",
'tag':"<video><source src='/a/film.mp4'></video>",
'hlsjs-xhr':"<video id=v></video><script>v.src=URL.createObjectURL(new MediaSource());var x=new XMLHttpRequest();x.open('GET','/a/list.m3u8');x.send()</script>",
'fetch-khong-duoi':"<script>fetch('/play?id=9')</script>",
'iframe-khac-ten-mien':"<iframe src='http://localhost:8099/native'></iframe>",
'worker':"<script>new Worker(URL.createObjectURL(new Blob([\"fetch('http://127.0.0.1:8099/a/w.m3u8')\"])))</script>",
'worker-khong-duoi':"<script>new Worker(URL.createObjectURL(new Blob([\"fetch('http://127.0.0.1:8099/play?id=8')\"])))</script>",
'gia-mp4-xhr':"<script>var x=new XMLHttpRequest();x.open('GET','/fake/film.mp4');x.send()</script>",
'gia-anh-fetch':"<script>fetch('/fake/list.png')</script>",
'gia-nhi-phan':"<script>var x=new XMLHttpRequest();x.open('GET','/fake/bin');x.responseType='arraybuffer';x.send()</script>",
'blob-xhr':"<script>var u=URL.createObjectURL(new Blob(['#EXTM3U\\n#EXTINF:4,\\nhttps://a.b/1.png\\n']));var x=new XMLHttpRequest();x.open('GET',u);x.send()</script>",
'blob-src':"<video id=v></video><script>v.src=URL.createObjectURL(new Blob(['#EXTM3U\\n#EXTINF:4,\\nhttps://a.b/1.png\\n'],{type:'application/x-mpegurl'}))</script>",
'track':"<video src='/a/film.mp4'><track kind=subtitles src='/s/phim.vi.vtt' srclang=vi label='Tiếng Việt'><track kind=metadata src='/s/thumbs.vtt'></video>",
'track-blob':"<video src='/a/film.mp4'><track id=t srclang=en label=English></video><script>t.src=URL.createObjectURL(new Blob(['WEBVTT\\n\\n00:01.000 --> 00:02.000\\nHi\\n']))</script>",
'phu-de-fetch':"<script>fetch('/s/ep1.srt')</script>",
'phu-de-khong-duoi':"<script>var x=new XMLHttpRequest();x.open('GET','/s/caption?id=3');x.send()</script>",
'anh-xem-truoc':"<script>fetch('/s/xywh')</script>",
'trang-thuong':"<script>fetch('/fake/no.json');var x=new XMLHttpRequest();x.open('GET','/fake/no.txt');x.send()</script>"}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(s,*a):pass
    def do_GET(s):
        k=s.path.strip('/');b=P.get(k,'#EXTM3U').encode();s.send_response(200)
        if k.startswith('fake/'):
            b=b'{"a":1}' if '/no' in k else b'#EXTM3U\n'+b'#EXTINF:4,\nhttps://a.b/1.png\n'*900
        if k.startswith('s/'):b=b'WEBVTT\n\n00:01.000 --> 00:02.000\n'+(b'a.jpg#xywh=0,0,1,1\n' if 'xywh' in k else b'Xin chao\n')
        if k.startswith('fake/'):s.send_header('Content-Type','video/mp4' if 'mp4' in k else 'image/png' if 'png' in k else 'text/plain')
        else:s.send_header('Content-Type','text/html' if k in P else 'application/vnd.apple.mpegurl' if 'm3u8' in k or 'play' in k else 'video/mp4')
        s.send_header('Access-Control-Allow-Origin','*');s.send_header('Content-Length',str(len(b)));s.end_headers();s.wfile.write(b)
srv=http.server.ThreadingHTTPServer(('',8099),H);threading.Thread(target=srv.serve_forever,daemon=True).start()
with sync_playwright() as p:
    b=p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-proxy-server'])
    for k in P:
        c=b.new_context();got=[];c.expose_binding('__m',lambda s,m:got.append((m['how'],m['type'][-7:],m['url'][-14:],len(m['text']),m.get('name',''),m.get('lang',''))))
        c.add_init_script("window.webkit={messageHandlers:{media:{postMessage:m=>window.__m(m)}}};"+open('capture.js').read())
        g=c.new_page();g.goto('http://127.0.0.1:8099/'+k);g.wait_for_timeout(700);print('OK ' if got else 'MISS',k,got);c.close()
    b.close()
