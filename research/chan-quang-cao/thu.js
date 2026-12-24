// Thử nhanh phần script chặn quảng cáo trên trang mẫu, không cần máy Mac: npm i jsdom && node thu.js
// jsdom không dàn trang: cỡ và chỗ đứng lấy từ data-r="trái,trên,rộng,cao". WebKit thật thì thử bằng SelfTest.swift ("chặn quảng cáo").
const fs = require('fs'), path = require('path'), { JSDOM, VirtualConsole } = require('jsdom');
const dir = path.join(__dirname, '../../Sources/Browser/');
const js = f => fs.readFileSync(dir + f, 'utf8').split('#"""\n')[1].split('"""#')[0];
const engine = js('AdPageScript.swift'), lets = js('Scriptlets.swift');
let bad = 0;
const ok = (name, v) => { if (!v) bad++; console.log((v ? 'ĐẠT  ' : 'HỎNG ') + name); };
const wait = ms => new Promise(r => setTimeout(r, ms));

function page(html, { rules = {}, finds = true, calls, url = 'https://phim.example/xem' } = {}) {
  const sent = [], errors = [], vc = new VirtualConsole();
  vc.on('jsdomError', e => errors.push(String(e.detail || e)));
  const dom = new JSDOM(html, {
    url, runScripts: 'dangerously', pretendToBeVisual: true, virtualConsole: vc,
    beforeParse(w) {
      w.webkit = { messageHandlers: { ads: { postMessage: m => sent.push(m) } } };
      w.Element.prototype.getBoundingClientRect = function () {
        const e = this.closest('[data-r]') || this, a = (e.getAttribute('data-r') || '0,0,0,0').split(',').map(Number);
        return { left: a[0], top: a[1], width: a[2], height: a[3], right: a[0] + a[2], bottom: a[1] + a[3] };
      };
      Object.defineProperty(w.HTMLImageElement.prototype, 'complete', { get: () => true });
      Object.defineProperty(w.HTMLImageElement.prototype, 'naturalWidth', { get: () => 100 });
      if (!w.Response) { w.Response = Response; w.Request = Request; }
      if (calls) w.eval('(' + lets + ')(' + JSON.stringify(calls) + ')');
      w.__rpmFinds = finds;
      w.eval(engine);
      w.__rpmAb(rules);
    }
  });
  return { w: dom.window, d: dom.window.document, sent, errors };
}
const gone = (p, id) => {
  for (let e = p.d.getElementById(id); e; e = e.parentElement) if (p.w.getComputedStyle(e).display === 'none' || [...e.attributes].some(a => /^data-b\w{6}$/.test(a.name))) return true;
  return false;
};

(async () => {
  const film = `<body>
  <header style="position:sticky;top:0" data-r="0,0,390,60"><a href="/"><img id="logo" src="/logo-banner.png" class="banner" data-r="0,0,200,50"></a><button aria-label="close">x</button></header>
  <nav class="ads-menu"><a id="menu" href="/">Phim lẻ</a></nav>
  <div class="downloads-top" id="tai">Tải nhiều</div>
  <div class="page has-banner-ads" id="trang"><h1>Phim</h1>
    <a href="/phim/a"><img id="poster" src="/poster/a.jpg" data-r="0,100,180,260"></a>
    <a href="/phim/b"><img id="slide" src="/slide/b.jpg" data-r="0,100,390,130"></a>
    <iframe id="phim" src="https://player.khac.example/embed/1" allowfullscreen data-r="0,400,360,202"></iframe>
    <a href="https://khac.example/go"><img id="badge" src="/play.png" alt="Tải ứng dụng xem phim trên Google Play miễn phí" data-r="0,0,135,40"></a>
    <a href="https://nhacai.example/?aff=1"><img id="gif" src="/images/9bet.gif" data-r="0,620,390,90"></a>
    <iframe id="khung" src="https://mang.example/slot" data-r="40,700,300,250"></iframe>
  </div>
  <div id="day" style="position:fixed;bottom:0" data-r="0,750,390,60"><span class="close-btn">x</span><a href="https://khac.example/x"><img id="day-anh" src="/up/a.jpg" data-r="0,750,390,60"></a></div>
  <div id="noi" style="position:fixed;top:0" data-r="0,0,390,844"><span class="close">Đóng</span><a href="/go/abc"><img src="/up/b.jpg" data-r="40,200,300,300"></a></div>
  <div id="tabbar" style="position:fixed;bottom:0" data-r="0,790,390,54"><a href="/"><img src="/i1.png" data-r="0,790,24,24"></a><a href="/x">Tài khoản</a></div>
  <div class="popup-ads" id="popup">Nổ hũ</div>
  </body>`;
  let p = page(film);
  await wait(700);
  for (const id of ['logo', 'menu', 'tai', 'trang', 'poster', 'slide', 'phim', 'badge', 'tabbar']) ok('giữ lại: ' + id, !gone(p, id));
  for (const id of ['gif', 'khung', 'day', 'noi', 'popup']) ok('ẩn: ' + id, gone(p, id));
  ok('báo số banner', p.sent.reduce((n, m) => n + m.n, 0) === 5);
  p = page(film, { finds: false });
  await wait(700);
  ok('tắt riêng trang thì không ẩn gì', !['gif', 'khung', 'day', 'noi', 'popup'].some(id => gone(p, id)));
  p = page(film, { rules: { quiet: true } });
  await wait(700);
  ok('bộ lọc dặn đừng ẩn chung thì thôi', !gone(p, 'gif'));

  p = page(`<body><div class="o" id="a"><p>Quảng cáo</p></div><div class="o" id="b"><p>Phim hay</p></div><div id="c"><div><i class="x"></i></div></div>
    <div id="h"><div><i class="nested"></i></div></div><p id="e" class="lock">x</p><section id="f"><b class="z"></b></section></body>`,
    { finds: false, rules: { css: '#css{display:none}', steps: ['.o:has-text(/quảng cáo/i)', '.x:upward(2)', '.lock:remove-class(lock)', '.z:upward(section):remove()', '.o:not(:has-text(Quảng))> p:style(color: red)', '.o:others()', 'div:has(> div:has(> .nested))'] } });
  await wait(400);
  const mark = id => [...p.d.getElementById(id).attributes].some(a => /^data-r\w{6}$/.test(a.name));
  ok('has-text', mark('a') && !mark('b'));
  ok('upward', mark('c'));
  ok('has lồng has', mark('h'));
  ok('remove-class', p.d.getElementById('e').className === '');
  ok('remove', !p.d.getElementById('f'));
  ok('style chỉ ở khối không có chữ', p.w.getComputedStyle(p.d.querySelector('#b p')).color === 'rgb(255, 0, 0)' && p.w.getComputedStyle(p.d.querySelector('#a p')).color !== 'rgb(255, 0, 0)');
  const late = p.d.createElement('div'); late.className = 'o'; late.id = 'g'; late.textContent = 'Quảng Cáo mới'; p.d.body.append(late);
  await wait(400);
  ok('phần tử thêm sau cũng ẩn', mark('g'));

  p = page(`<body><script>window.a1=0;try{popUp;window.a1=1}catch(e){}</script>
    <script>window.a2=1;document.addEventListener('click',function(){/*pop*/});window.a2=2</script>
    <script>window.a3=1;document.addEventListener('click',function(){/*lành*/});window.a3=2</script>
    <script>window.maxAds=5;window.cfg={ads:{on:true},x:1};</script>
    <script>window.t=[];setTimeout(function(){t.push('Adblock')},5);setTimeout(function(){t.push('ok')},5);</script>
    <script>window.got=window.open('https://qc.example/');window.j=JSON.parse('{"0":1,"ads":[1],"b":{"ad":2,"c":3}}');localStorage.x='';</script>
    <a id="r" onclick="qc()" href="https://di.example/?u=https%3A%2F%2Fthat.example%2Fa">x</a></body>`,
    { finds: false, calls: [['abort-on-property-read', 'popUp'], ['abort-current-script', 'document.addEventListener', 'pop'], ['set-constant', 'maxAds', '0'],
      ['set-constant', 'cfg.ads.on', 'false'], ['prevent-setTimeout', 'Adblock'], ['prevent-window-open'], ['json-prune', 'ads b.ad'], ['set-local-storage-item', 'seen', '1'],
      ['remove-attr', 'onclick', 'a'], ['href-sanitizer', '#r', '?u'], ['prevent-fetch', 'url:qc.example method:HEAD'], ['prevent-xhr', '/qc\\.example/'], ['trusted-x', 'a']] });
  await wait(300);
  const w = p.w;
  ok('aopr', w.a1 === 0);
  ok('acs dừng đúng đoạn', w.a2 === 1 && w.a3 === 2);
  ok('set', w.maxAds === 0 && w.cfg.ads.on === false && w.cfg.x === 1);
  ok('nostif', w.t.join() === 'ok');
  ok('nowoif', w.got === null);
  ok('json-prune', JSON.stringify(w.j) === '{"0":1,"b":{"c":3}}');
  ok('set-local-storage-item', w.localStorage.seen === '1');
  ok('ra', !p.d.getElementById('r').hasAttribute('onclick'));
  ok('href-sanitizer', p.d.getElementById('r').href === 'https://that.example/a');
  const x = new w.XMLHttpRequest(); let st; x.onload = () => { st = x.status + '|' + x.responseText; }; x.open('GET', 'https://qc.example/a'); x.send();
  await wait(60);
  ok('no-xhr-if', st === '200|');
  ok('không có lỗi lạ', p.errors.every(e => /ReferenceError: rpm/.test(e)) || console.log(p.errors));
  console.log(bad ? bad + ' bài hỏng' : 'XONG, đạt hết');
  process.exit(bad ? 1 : 0);
})();
