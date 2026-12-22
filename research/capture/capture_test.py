import threading,http.server,functools
from playwright.sync_api import sync_playwright
P={'native':"<video id=v></video><script>v.src='/a/film.m3u8'</script>",
'tag':"<video><source src='/a/film.mp4'></video>",
'hlsjs-xhr':"<video id=v></video><script>v.src=URL.createObjectURL(new MediaSource());var x=new XMLHttpRequest();x.open('GET','/a/list.m3u8');x.send()</script>",
'fetch-khong-duoi':"<script>fetch('/play?id=9')</script>",
'iframe-khac-ten-mien':"<iframe src='http://localhost:8099/native'></iframe>",
'worker':"<script>new Worker(URL.createObjectURL(new Blob([\"fetch('http://127.0.0.1:8099/a/w.m3u8')\"])))</script>",
'worker-khong-duoi':"<script>new Worker(URL.createObjectURL(new Blob([\"fetch('http://127.0.0.1:8099/play?id=8')\"])))</script>"}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(s,*a):pass
    def do_GET(s):
        k=s.path.strip('/');b=P.get(k,'#EXTM3U').encode();s.send_response(200)
        s.send_header('Content-Type','text/html' if k in P else 'application/vnd.apple.mpegurl' if 'm3u8' in k or 'play' in k else 'video/mp4')
        s.send_header('Access-Control-Allow-Origin','*');s.send_header('Content-Length',str(len(b)));s.end_headers();s.wfile.write(b)
srv=http.server.ThreadingHTTPServer(('',8099),H);threading.Thread(target=srv.serve_forever,daemon=True).start()
with sync_playwright() as p:
    b=p.chromium.launch(executable_path='/usr/bin/google-chrome',args=['--no-proxy-server'])
    for k in P:
        c=b.new_context();got=[];c.expose_binding('__m',lambda s,m:got.append((m['how'],m['url'][-14:])))
        c.add_init_script("window.webkit={messageHandlers:{media:{postMessage:m=>window.__m(m)}}};"+open('capture.js').read())
        g=c.new_page();g.goto('http://127.0.0.1:8099/'+k);g.wait_for_timeout(700);print('OK ' if got else 'MISS',k,got);c.close()
    b.close()
