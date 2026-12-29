/// Chọn phần tử để ẩn: chạm vào quảng cáo còn sót, "Rộng hơn", "Hẹp hơn", rồi "Ẩn". Chuyển từ `PICKER_JS` của readerPM.
/// Khác bản Android: khung nút tự lên đầu trang khi có thứ dính ở đáy (hoặc khi nó đè lên khối đang chọn), có nút đổi chỗ;
/// một tấm trong suốt hứng mọi cú chạm nên chọn được cả khung nhúng của trang khác. Chạy trong `AdPageScript.world`.
enum PickerScript {
    static let source = #"""
(function () {
  try {
    if (window.__rpmPick) window.__rpmPick();
    var d = document, de = d.documentElement, TOP = 'env(safe-area-inset-top)', LOW = 'env(safe-area-inset-bottom)';
    function mk(t, c, x) { var e = d.createElement(t); if (c) e.className = c; if (x) e.textContent = x; return e; }
    function css(e, o) { for (var k in o) e.style.setProperty(k, o[k], 'important'); }
    var shield = mk('div'), box = mk('div'), host = mk('div'), root = host.attachShadow({ mode: 'closed' });
    css(shield, { all: 'initial', position: 'fixed', inset: '0', 'z-index': '2147483645', display: 'block', background: 'transparent' });
    css(box, { all: 'initial', position: 'fixed', 'z-index': '2147483646', 'pointer-events': 'none', border: '2px solid #EF7168',
      background: 'rgba(239,113,104,.25)', 'border-radius': '4px', 'box-sizing': 'border-box', display: 'none' });
    css(host, { all: 'initial', position: 'fixed', left: '0', right: '0', 'z-index': '2147483647', display: 'block' });
    var STYLE = '.b{margin:8px;padding:8px 10px;background:#201716;color:#FFF3DC;border-radius:16px;font:14px -apple-system,sans-serif;box-shadow:0 4px 18px rgba(0,0,0,.45)}'
      + '.t{display:flex;align-items:center;gap:8px;margin:0 0 8px 4px}.s{flex:1;font:12px monospace;color:#CDB9A8;word-break:break-all;max-height:3.6em;overflow:hidden}'
      + '.r{display:flex;gap:6px}button{flex:1;border:0;border-radius:10px;padding:13px 4px;background:#4A3430;color:#FFF3DC;font:600 14px -apple-system,sans-serif}'
      + 'button.p{background:#EF7168;color:#1A0E0C}button.m{flex:none;min-width:44px;min-height:44px;padding:0 10px;font-size:13px}button:disabled{opacity:.4}';
    var st = mk('style', '', STYLE);
    root.appendChild(st);
    var bar = mk('div', 'b'), line = mk('div', 't'), lab = mk('div', 's'), row = mk('div', 'r'), B = {};
    function button(a, text, c, into) {
      var e = mk('button', c, text);
      e.setAttribute('data-a', a);
      B[a] = e;
      into.appendChild(e);
    }
    line.appendChild(lab);
    button('move', '', 'm', line);
    button('up', 'Rộng hơn', '', row);
    button('down', 'Hẹp hơn', '', row);
    button('hide', 'Ẩn', 'p', row);
    button('quit', 'Thoát', '', row);
    bar.appendChild(line);
    bar.appendChild(row);
    root.appendChild(bar);
    var cur = null, stack = [], atTop = false, moved = false, HINT = 'Chạm vào quảng cáo muốn ẩn';

    // ------------------------------------------------------------ chỗ đứng của khung nút
    function place(top) {
      atTop = top;
      css(host, top ? { top: TOP, bottom: 'auto' } : { top: 'auto', bottom: LOW });
      B.move.textContent = top ? '↓ Xuống' : '↑ Lên';
      B.move.setAttribute('aria-label', top ? 'Chuyển khung này xuống dưới' : 'Chuyển khung này lên trên');
    }
    function under(x, y) {
      return d.elementsFromPoint(x, y).filter(function (e) { return e !== shield && e !== box && e !== host && e !== d.body && e !== de; });
    }
    /** Có thứ gì của trang dính ở mép này không (thanh quảng cáo, catfish, khung nổi). */
    function stuck(top) {
      var h = host.offsetHeight || 130, w = innerWidth;
      for (var i = 0; i < 3; i++) for (var j = 0; j < 3; j++) {
        var y = 6 + (h - 12) * i / 2, es = under(w * (1 + 2 * j) / 6, top ? y : innerHeight - y);
        for (var k = 0; k < es.length; k++) {
          var c = getComputedStyle(es[k]), r = es[k].getBoundingClientRect();
          // Tấm phủ kín màn hình thì đứng đâu cũng vậy.
          if ((c.position === 'fixed' || c.position === 'sticky') && r.height < innerHeight * .8) return true;
        }
      }
      return false;
    }
    function covers(e) {
      var a = e.getBoundingClientRect(), b = host.getBoundingClientRect();
      return a.top < b.bottom - 8 && a.bottom > b.top + 8;
    }
    /** Trang có thể thả quảng cáo xuống đáy sau khi khung đã hiện; anh tự đổi chỗ rồi thì thôi không nhảy nữa. */
    function dodge() {
      if (moved || cur || atTop) return;
      if (stuck(false)) place(true);
    }

    // ------------------------------------------------------------ chọn
    function esc(s) { return window.CSS && CSS.escape ? CSS.escape(s) : s.replace(/([^a-zA-Z0-9_-])/g, '\\$1'); }
    function part(e, nth) {
      var t = e.tagName.toLowerCase();
      if (e.id && e.id.length < 40 && !/\d{3}/.test(e.id)) return '#' + esc(e.id);
      var s = t;
      [].slice.call(e.classList).filter(function (c) { return c.length < 40 && !/\d{4}/.test(c); }).slice(0, 3).forEach(function (c) { s += '.' + esc(c); });
      if (nth && e.parentElement) {
        var k = 1, p = e;
        while ((p = p.previousElementSibling)) if (p.tagName === e.tagName) k++;
        s += ':nth-of-type(' + k + ')';
      }
      return s;
    }
    function path(e, nth) {
      var a = [], n = e, s = '';
      for (var i = 0; i < 8 && n && n.nodeType === 1 && n !== de && n !== d.body; i++) {
        var p = part(n, nth);
        a.unshift(p);
        s = a.join(' > ');
        try { if (d.querySelectorAll(s).length === 1) return s; } catch (x) { }
        if (p.charAt(0) === '#') break;
        n = n.parentElement;
      }
      return nth ? s : null;
    }
    function sel(e) { return path(e, false) || path(e, true); }
    function draw() {
      if (!cur) { css(box, { display: 'none' }); return; }
      var r = cur.getBoundingClientRect();
      css(box, { display: 'block', left: r.left + 'px', top: r.top + 'px', width: r.width + 'px', height: r.height + 'px' });
    }
    function set(e) {
      cur = e;
      lab.textContent = e ? sel(e) : HINT;
      draw();
      var p = cur && cur.parentElement;
      B.hide.disabled = !cur;
      B.down.disabled = !stack.length;
      B.up.disabled = !p || p === d.body || p === de;
      // Đang đè lên khối vừa chọn thì sang mép kia, nếu bên kia trống hơn.
      if (cur && !moved && covers(cur)) {
        place(!atTop);
        if (covers(cur)) place(!atTop);
      }
    }
    var G = ['pointerdown', 'pointerup', 'mousedown', 'mouseup', 'touchstart', 'touchend', 'auxclick'];
    function guard(ev) { if (ev.target === host) return; ev.stopPropagation(); ev.stopImmediatePropagation(); }
    function tap(ev) {
      if (ev.target === host) return;
      ev.preventDefault();
      guard(ev);
      var e = under(ev.clientX, ev.clientY)[0];
      if (e) { stack = []; set(e); }
    }
    function send(m) { try { window.webkit.messageHandlers.picker.postMessage(m); } catch (x) { } }
    var clock = setInterval(dodge, 700);
    function stop() {
      clearInterval(clock);
      G.forEach(function (t) { window.removeEventListener(t, guard, true); });
      window.removeEventListener('click', tap, true);
      window.removeEventListener('scroll', draw, true);
      window.removeEventListener('resize', draw);
      [shield, box, host].forEach(function (e) { e.remove(); });
      window.__rpmPick = null;
      send({ done: true });
    }
    G.forEach(function (t) { window.addEventListener(t, guard, true); });
    window.addEventListener('click', tap, true);
    window.addEventListener('scroll', draw, true);
    window.addEventListener('resize', draw);
    window.__rpmPick = stop;
    stop.press = function (a) { B[a].click(); };
    root.addEventListener('click', function (ev) {
      var b = ev.target.closest && ev.target.closest('button');
      if (!b || b.disabled) return;
      var a = b.getAttribute('data-a');
      if (a === 'move') { moved = true; place(!atTop); }
      else if (a === 'up') { stack.push(cur); set(cur.parentElement); }
      else if (a === 'down') set(stack.pop());
      else if (a === 'hide') {
        var s = sel(cur);
        try { d.querySelectorAll(s).forEach(function (e) { e.style.setProperty('display', 'none', 'important'); }); } catch (x) { }
        stop();
        send({ hide: s, page: location.href });
      } else stop();
    });
    de.appendChild(shield);
    de.appendChild(box);
    de.appendChild(host);
    // Trang cấm <style> thì nạp kiểu bằng đường khác, không thì khung nút trắng trơn.
    if (!st.sheet) try { var sh = new CSSStyleSheet(); sh.replaceSync(STYLE); root.adoptedStyleSheets = [sh]; } catch (x) { }
    place(false);
    if (stuck(false)) place(true);
    set(null);
    return true;
  } catch (x) { return false; }
})()
"""#
}
