import WebKit

/// Phần chặn quảng cáo chạy trong từng trang và từng khung, chuyển từ `assets/rpm/adblock.js` của readerPM:
/// luật ẩn nâng cao của uBlock (`:has-text`, `:upward`, `:xpath`, `:remove`, `:style`…) và tự nhận biết banner
/// không danh sách nào ghi. Ở "thế giới" riêng nên trang không thấy và không sửa được. Bài thử: `research/chan-quang-cao`.
enum AdPageScript {
    @MainActor static let world = WKContentWorld.world(name: "rpm-ads")

    static func engine(finds: Bool) -> String { "window.__rpmFinds=\(finds);\n" + source }

    /// Luật của một máy chủ; khung của máy chủ khác thì bỏ qua.
    static func rules(_ found: PageRules.Found, host: String) -> String {
        let body: JSONMap = ["css": found.css, "steps": found.steps, "quiet": found.isQuiet]
        return "if(location.hostname===\(PageRules.json(host))&&window.__rpmAb)window.__rpmAb(\(PageRules.json(body)))"
    }

    private static let source = #"""
(function () {
  try {
    var W = window, D0 = document;
    if (W.__rpmAb) return;
    // Khung không có địa chỉ riêng (about:blank, srcdoc) thì trang chứa nó lo, với luật của trang đó.
    if (!location.hostname) {
      try { if (W.parent !== W && W.parent.__rpmAb && W.parent.document) return; } catch (x) { }
    }

    // ---------------------------------------------------------------- địa chỉ trang
    function pageUrl() {
      var h = location.href, w = W;
      if (/^https?:/i.test(h)) return h;
      try {
        while (w !== w.parent) { w = w.parent; var u = w.location.href; if (/^https?:/i.test(u)) return u; }
      } catch (x) { }
      var a = location.ancestorOrigins;
      if (a && a.length && /^https?:/i.test(a[0])) return a[0] + '/';
      return D0.referrer || h;
    }
    var url = pageUrl();
    var finds = W.__rpmFinds !== false;                              // tự nhận biết banner
    var tag = Math.random().toString(36).slice(2, 8);
    var ATTR = 'data-r' + tag, BA = 'data-b' + tag, KEEP = 'data-k' + tag;
    var css = '', styles = '', nStyle = 0, procs = [], pages = [];

    // ---------------------------------------------------------------- luật nâng cao của uBlock
    var OPS = /^(has-text|-abp-contains|contains|upward|nth-ancestor|xpath|matches-css-before|matches-css-after|matches-css|matches-attr|matches-path|min-text-length|watch-attr|if-not|if|-abp-has|has|not|remove-attr|remove-class|remove|style|others|matches-prop)\(/;
    var PROC = /:(has-text|-abp-contains|contains|upward|nth-ancestor|xpath|matches-css|matches-attr|matches-path|min-text-length|watch-attr|if-not|if|-abp-has|remove|style|others|matches-prop)\(/;
    var ACTIONS = /^(remove|style|remove-attr|remove-class)$/;

    function close(s, i) {
      for (var d = 0; i < s.length; i++) {
        var c = s[i];
        if (c === '\\') { i++; continue; }
        if (c === '(') d++;
        else if (c === ')' && --d === 0) return i;
      }
      return -1;
    }
    function closeBr(s, i) {
      for (var q = ''; i < s.length; i++) {
        var c = s[i];
        if (c === '\\') { i++; continue; }
        if (q) { if (c === q) q = ''; } else if (c === '"' || c === "'") q = c; else if (c === ']') return i;
      }
      return -1;
    }
    // "div.a:has-text(Ad) > span:upward(2)" thành từng bước: css, op, css, op
    function split(s) {
      var out = [], css = '', i = 0, n = s.length;
      while (i < n) {
        var c = s[i], e;
        if (c === '\\') { css += s.substr(i, 2); i += 2; continue; }
        if (c === '[') { e = closeBr(s, i); if (e < 0) return null; css += s.slice(i, e + 1); i = e + 1; continue; }
        if (c === ':') {
          var m = OPS.exec(s.slice(i + 1));
          if (m) {
            var name = m[1], open = i + m[0].length;
            e = close(s, open);
            if (e < 0) return null;
            var arg = s.slice(open + 1, e);
            if ((name === 'has' || name === 'not') && !PROC.test(arg) && (name === 'not' || arg.indexOf(':has(') < 0)) { css += s.slice(i, e + 1); i = e + 1; continue; }
            if (css) out.push({ css: css });
            css = '';
            out.push({ op: name, arg: arg });
            i = e + 1;
            continue;
          }
        }
        if (c === '(') { e = close(s, i); if (e < 0) return null; css += s.slice(i, e + 1); i = e + 1; continue; }
        css += c;
        i++;
      }
      if (css) out.push({ css: css });
      return out;
    }
    function qsa(root, sel) {
      try { return Array.prototype.slice.call(root.querySelectorAll(sel)); } catch (x) { return []; }
    }
    function rel(el, sel) {
      var t = sel.replace(/^\s+/, '');
      if (t[0] !== '+' && t[0] !== '~') return qsa(el, ':scope ' + t);
      var p = el.parentElement, k = 1, e = el;
      if (!p) return [];
      while ((e = e.previousElementSibling)) k++;
      return qsa(p, ':scope > :nth-child(' + k + ') ' + t);
    }
    function uniq(a) { return a.length < 2 ? a : Array.from(new Set(a)); }
    function each(ns, f) { var out = []; for (var i = 0; i < ns.length; i++) { var x = f(ns[i]); if (x) out = out.concat(x); } return uniq(out); }
    function filter(ns, f) { return ns.filter(function (n) { try { return f(n); } catch (x) { return false; } }); }
    function re(a, exact) {
      var m = /^\/(.+)\/([imsu]*)$/.exec(a);
      if (m) { try { return new RegExp(m[1], m[2]); } catch (x) { return null; } }
      a = a.replace(/^(["'])(.*)\1$/, '$2');
      var q = a.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
      return new RegExp(exact ? '^' + q + '$' : q);
    }
    function step(name, arg) {
      var x, n;
      switch (name) {
        case 'has-text': case 'contains': case '-abp-contains':
          if (!(x = re(arg))) return null;
          return function (ns) { return filter(ns, function (e) { return x.test(e.textContent); }); };
        case 'min-text-length':
          n = parseInt(arg, 10) || 0;
          return function (ns) { return filter(ns, function (e) { return e.textContent.length >= n; }); };
        case 'upward': case 'nth-ancestor':
          if (/^\s*\d+\s*$/.test(arg)) {
            n = parseInt(arg, 10);
            if (n < 1 || n > 256) return null;
            return function (ns) {
              return each(ns, function (e) { for (var i = 0; i < n && e; i++) e = e.parentElement; return e ? [e] : null; });
            };
          }
          if (name === 'nth-ancestor') return null;
          return function (ns) {
            return each(ns, function (e) { try { var p = e.parentElement && e.parentElement.closest(arg); return p ? [p] : null; } catch (y) { return null; } });
          };
        case 'xpath':
          return function (ns) {
            return each(ns, function (e) {
              var out = [], d = e.ownerDocument || e;
              try {
                var s = d.evaluate(arg, e, null, XPathResult.ORDERED_NODE_SNAPSHOT_TYPE, null);
                for (var i = 0; i < s.snapshotLength; i++) { var it = s.snapshotItem(i); if (it.nodeType === 1) out.push(it); }
              } catch (y) { }
              return out;
            });
          };
        case 'matches-css': case 'matches-css-before': case 'matches-css-after':
          var k = arg.indexOf(':');
          if (k < 1) return null;
          var prop = arg.slice(0, k).trim(), val = re(arg.slice(k + 1).trim(), true);
          var pseudo = name === 'matches-css-before' ? '::before' : name === 'matches-css-after' ? '::after' : null;
          if (!val) return null;
          return function (ns) {
            return filter(ns, function (e) {
              var w = (e.ownerDocument || D0).defaultView || W;
              return val.test(w.getComputedStyle(e, pseudo).getPropertyValue(prop));
            });
          };
        case 'matches-attr':
          var m = /^\s*("[^"]*"|\/.+?\/[imsu]*|[^=]+?)\s*(?:=\s*(.+?))?\s*$/.exec(arg);
          if (!m) return null;
          var an = re(m[1], true), av = m[2] === undefined ? null : re(m[2], true);
          if (!an || (m[2] !== undefined && !av)) return null;
          return function (ns) {
            return filter(ns, function (e) {
              for (var i = 0; i < e.attributes.length; i++) {
                var a = e.attributes[i];
                if (an.test(a.name) && (!av || av.test(a.value))) return true;
              }
              return false;
            });
          };
        case 'matches-path':
          if (!(x = re(arg))) return null;
          return function (ns) {
            var p = '';
            try { var u = new URL(pageUrl()); p = u.pathname + u.search; } catch (y) { }
            return x.test(p) ? ns : [];
          };
        case 'watch-attr':
          return function (ns) { return ns; };
        case 'has': case 'if': case '-abp-has': case 'not': case 'if-not':
          var sub = compile(arg, true), want = name !== 'not' && name !== 'if-not';
          if (!sub) return null;
          return function (ns) { return filter(ns, function (e) { return (exec(sub, e).length > 0) === want; }); };
      }
      return null;
    }
    function cssStep(s) {
      var t = s.replace(/^\s+/, '');
      if (!t) return null;
      if (t !== s || /^[>+~]/.test(t)) return function (ns) { return each(ns, function (e) { return rel(e, s); }); };
      return function (ns) { return filter(ns, function (e) { return e.matches(t); }); };
    }
    function compile(s, sub) {
      var parts = split(s.trim());
      if (!parts || !parts.length) return null;
      var c = { prefix: null, steps: [], action: null };
      var last = parts[parts.length - 1];
      if (!sub && last.op && ACTIONS.test(last.op)) { c.action = [last.op, last.arg]; parts.pop(); }
      if (parts.length && parts[0].css !== undefined) c.prefix = parts.shift().css;
      for (var i = 0; i < parts.length; i++) {
        var f = parts[i].css !== undefined ? cssStep(parts[i].css) : ACTIONS.test(parts[i].op) ? null : step(parts[i].op, parts[i].arg);
        if (!f) return null;
        c.steps.push(f);
      }
      if (!c.prefix || !c.prefix.trim()) {
        if (sub) c.prefix = '*';
        else if (parts.length && parts[0].op === 'matches-path') c.prefix = ':root';
        else if (!(parts.length && parts[0].op === 'xpath')) return null;
        else c.prefix = null;
      }
      if (c.action) {
        var a = c.action;
        if (a[0] === 'style') {
          if (/url\(|\\|[{}]|expression|@import|<\//i.test(a[1])) return null;
          c.mark = ATTR + 's' + (nStyle++);
          styles += '[' + c.mark + ']{' + a[1] + '}\n';
        } else if (a[0] === 'remove-attr' || a[0] === 'remove-class') {
          c.match = a[1].charAt(0) === '/' ? re(a[1]) : new RegExp('^(' + a[1].split('|').map(function (v) {
            return v.trim().replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
          }).join('|') + ')$');
          if (!c.match) return null;
        }
      }
      return c;
    }
    function exec(c, root) {
      var ns;
      if (c.prefix === null) ns = [root.nodeType === 9 ? root.documentElement : root];
      else if (root.nodeType === 9) ns = qsa(root, c.prefix);
      else ns = /^\s*[>+~]/.test(c.prefix) ? rel(root, c.prefix) : qsa(root, c.prefix);
      for (var i = 0; i < c.steps.length && ns.length; i++) ns = c.steps[i](ns);
      return ns;
    }
    function act(c, ns) {
      var a = c.action;
      ns.forEach(function (e) {
        if (!a) { if (!e.hasAttribute(ATTR)) e.setAttribute(ATTR, ''); return; }
        switch (a[0]) {
          case 'remove': e.remove(); break;
          case 'style': if (!e.hasAttribute(c.mark)) e.setAttribute(c.mark, ''); break;
          case 'remove-attr':
            Array.prototype.slice.call(e.attributes).forEach(function (at) { if (c.match.test(at.name)) e.removeAttribute(at.name); });
            break;
          case 'remove-class':
            Array.prototype.slice.call(e.classList).forEach(function (k) { if (c.match.test(k)) e.classList.remove(k); });
            break;
        }
      });
    }

    // ---------------------------------------------------------------- banner không danh sách nào ghi, nhận theo hình dáng
    var BWORDS = ['catfish', 'banner-preload', 'banner_preload', 'preload-ad', 'preload_ad', 'ads-preload', 'ads_preload',
      'sticky-ad', 'sticky_ad', 'float-ad', 'float_ad', 'floating-ad', 'ads-float', 'ads_float', 'float-banner',
      'banner-float', 'popup-ad', 'popup_ad', 'ads-popup', 'ads_popup', 'ad-popup', 'balloon-ad', 'banner-ads',
      'banner_ads', 'ads-banner', 'ads_banner', 'top-ads', 'top_ads', 'bottom-ads', 'bottom_ads', 'ads-top', 'ads_top',
      'ads-bottom', 'ads_bottom', 'ads-left', 'ads-right', 'ads-mobile', 'mobile-ads', 'ads-pc', 'pc-ads', 'quangcao',
      'quang-cao', 'ads-catfish', 'ads-sticky', 'ads-fixed', 'fixed-ads', 'ads-overlay', 'overlay-ads', 'adsbanner'];
    // Chữ thường gặp chứa nhầm các chữ trên: "downloads-top", "threads-left", "popup-add", "sticky-address", "float-admin".
    var NOTADS = ['oads', 'eads', '-add', '_add', '-adm', '_adm', '-adj', '_adj', '-adap', '_adap'].map(function (k) {
      return '[id*="' + k + '" i],[class*="' + k + '" i]';
    }).join(',');
    var BSEL = ':is(' + BWORDS.map(function (k) {
      return '[id*="' + k + '" i],[class*="' + k + '" i]';
    }).join(',') + '):not(html,body,main,header,nav,video,[' + KEEP + '],' + NOTADS + ')';
    var GAMBLE = /(^|[^a-z])(\d*bet\d*|\d+win|casino|nohu|no-hu|nhacai|nha-cai|ca-do|taixiu|tai-xiu|xoso|xo-so|lo-de|baccarat|poker|jackpot|ban-ca|w88|fb88|kubet|sv388|hi88|jun88|new88|mu88|okvip|vic\d*|go88|sunwin|b52|rikvip|hitclub|789club|iwin|fun88|m88|v9bet|12bet|dafabet|cmd368|bk8|letou|k8)([^a-z]|$)/i;
    var ADW = /(^|[^a-z])(ads?|adv|advert\w*|banners?|qc|quangcao|quang-cao|sponsor\w*|promo\w*|catfish|preload|popup|aff|affiliate|partners?|campaign|bn)([^a-z0-9]|$)/i;
    var REDIR = /\/(go|out|away|redirect|redir|link|click|aff|ref|ads?|banner|qc)(\/|\.php|\?|$)|[?&](url|u|link|target|redirect|goto|to|dest)=/i;
    // Khung nhúng có ích: trình phát, mã xác nhận, bình luận, bản đồ, nhạc, đăng nhập, thanh toán, nhắn tin, hỏi cookie.
    var USEFUL = /embed|player|video|stream|watch|youtube|vimeo|dailymotion|facebook\.com\/plugins|captcha|challenge|turnstile|disqus|comment|\/maps|maps\.|spotify|soundcloud|twitter|instagram|tiktok|telegram|discord|login|accounts\.|oauth|checkout|payment|\bpay\.|stripe|paypal|chat|zalo|messenger|tawk\.|intercom|crisp\.|consent|cookie/i;
    var SIZES = [[300, 250], [320, 50], [320, 100], [728, 90], [970, 90], [970, 250], [300, 600], [160, 600], [468, 60],
      [336, 280], [300, 100], [300, 50], [250, 250], [200, 200], [120, 600], [980, 90], [1200, 90]];
    function base(h) {
      h = String(h || '').toLowerCase();
      if (/^[\d.]+$/.test(h) || h.indexOf(':') >= 0) return h;
      var p = h.split('.'), n = p.length;
      if (n > 2 && p[n - 1].length === 2 && /^(com|net|org|edu|gov|co|ac|info|biz|or|ne|go)$/.test(p[n - 2])) return p.slice(-3).join('.');
      return p.slice(-2).join('.');
    }
    var HOME = '';
    try { HOME = base(new URL(url).hostname); } catch (x) { }
    /** 2: đúng cỡ quảng cáo quen thuộc, 1: dải ngang, 0: cỡ khác, -1: nhỏ quá. */
    function shape(w, h) {
      if (w < 100 || h < 28 || w * h < 6000) return -1;
      for (var i = 0; i < SIZES.length; i++) {
        var s = SIZES[i];
        if (Math.abs(w - s[0]) <= s[0] * 0.08 && Math.abs(h - s[1]) <= s[1] * 0.08) return 2;
      }
      return w / h >= 2.8 && h <= 280 ? 1 : 0;
    }
    function txt(n) {
      return (n.innerText || n.textContent || '').replace(/\s+|[x×✕✖✗]|đóng|close|tắt|skip|bỏ qua|quảng cáo|advertisement|sponsored|ads?\b/gi, '').length;
    }
    function hasCloser(n) {
      return !!(n.querySelector && n.querySelector('[class*="close" i],[id*="close" i],[aria-label*="close" i],[aria-label*="đóng" i]'));
    }
    function bgUrl(e, win) {
      try { var m = /url\(["']?([^"')]+)/.exec(win.getComputedStyle(e).backgroundImage || ''); return m ? m[1] : ''; } catch (x) { return ''; }
    }
    function floating(e, D, win) {
      var top = null, n = e, k = 0;
      while (n && n.nodeType === 1 && n !== D.body && n !== D.documentElement && k++ < 15) {
        var p = win.getComputedStyle(n).position;
        if (p === 'fixed' || p === 'sticky') top = n;
        n = n.parentElement;
      }
      return top;
    }
    /** Thanh menu, đầu trang, ô tìm: không bao giờ ẩn cả khối. */
    function isChrome(n) {
      return /^(HEADER|NAV|MAIN|FORM)$/.test(n.tagName) || !!n.querySelector('nav,input:not([type=hidden]),select,textarea,[role=navigation],[role=search],[role=menubar],[role=tablist]');
    }
    function unit(n, rc, D) {
      var area = Math.max(1, rc.width * rc.height), p = n.parentElement;
      while (p && p !== D.body && p !== D.documentElement) {
        var pr = p.getBoundingClientRect();
        if (pr.width * pr.height > area * 1.8 + 8000 || txt(p) > 25) break;
        if (p.querySelector('video') || p.querySelectorAll('img,iframe').length > 3 || isChrome(p)) break;
        n = p; p = p.parentElement;
      }
      return n;
    }
    /** Khung trang tự viết quảng cáo vào (không có địa chỉ): có link dẫn sang nơi khác không. */
    function leadsOut(f) {
      try {
        var d = f.contentDocument;
        if (!d || d.querySelector('video')) return false;
        return Array.prototype.some.call(d.querySelectorAll('a[href],iframe[src]'), function (a) {
          var u = new URL(a.href || a.src, url);
          return /^https?:$/.test(u.protocol) && base(u.hostname) !== HOME;
        });
      } catch (x) { return false; }
    }
    /** Phần tử cần ẩn; null: không phải quảng cáo; 0: chưa hiện hình, xem lại sau. */
    function judge(c, D, win) {
      var tag = c.tagName;
      if (tag === 'IMG' && !(c.complete && c.naturalWidth)) return 0;
      var rc = c.getBoundingClientRect();
      if (rc.width < 2 || rc.height < 2) return 0;
      var sz = shape(rc.width, rc.height);
      if (sz < 0) return null;
      if (c.closest('video,audio,[contenteditable],form,nav')) return null;
      var a = c.closest('a[href]'), href = a ? a.href : '', s = Math.min(1, sz), out = false;
      var src = tag === 'IMG' ? (c.currentSrc || c.src || '') : tag === 'IFRAME' ? (c.src || '') : bgUrl(c, win);
      if (tag === 'IFRAME') {
        if (USEFUL.test(src) || (c.allowFullscreen && sz < 2)) return null;
        if (sz < 1) return null;
      }
      if (href) {
        try {
          var u = new URL(href, url);
          if (/^https?:$/.test(u.protocol) && HOME && base(u.hostname) !== HOME) { s += 2; out = true; }
          else if (REDIR.test(u.pathname + u.search)) { s += 2; out = true; }
        } catch (x) { }
      } else if (tag === 'IFRAME') {
        if (/^https?:/.test(src)) {
          // Khung của máy chủ khác, đúng cỡ quảng cáo.
          try { if (HOME && base(new URL(src).hostname) !== HOME) { s += sz === 2 ? 3 : 1; out = true; } } catch (x) { }
        } else if (leadsOut(c)) { s += sz === 2 ? 3 : 2; out = true; }
      }
      var name = (c.id || '') + ' ' + (typeof c.className === 'string' ? c.className : '') + ' ' + (c.alt || '') + ' '
        + (a ? (a.id || '') + ' ' + (typeof a.className === 'string' ? a.className : '') + ' ' + (a.title || '') : '');
      var bet = GAMBLE.test(src) || GAMBLE.test(href) || GAMBLE.test(name);
      if (bet) { s += 3; out = true; }
      if (ADW.test(src) || ADW.test(name)) s += 1;
      if (/\.gif([?#]|$)/i.test(src)) s += 1;
      if ((c.alt || '').trim().length > 30 && !bet) s -= 2;
      var fx = floating(c, D, win);
      if (fx) {
        if (fx.querySelector('video')) return null;
        var chrome = isChrome(fx), t = txt(fx);
        if (!out && (chrome || t > 30 || !(hasCloser(fx) || s >= 2))) return null;
        if (s + 2 < 4) return null;
        if (!chrome && t <= 60 && fx.querySelectorAll('img,iframe').length <= 3 && fx.querySelectorAll('a[href]').length <= 4) return fx;
        return out ? unit(a || c, rc, D) : null;
      }
      if (!out || s < 4) return null;
      return unit(a || c, rc, D);
    }
    function unlock(D, win) {
      [D.documentElement, D.body].forEach(function (n) {
        try { if (n && win.getComputedStyle(n).overflowY === 'hidden') n.style.setProperty('overflow', 'auto', 'important'); } catch (x) { }
      });
    }
    /** Khối lớn chỉ tình cờ mang tên giống quảng cáo (bọc cả trang, bọc trình phát, thanh menu): không ẩn. */
    function isContent(n) {
      if (n.querySelector('video,nav,main,article,h1,form')) return true;
      var fs = n.querySelectorAll('iframe[src]');
      for (var i = 0; i < fs.length; i++) if (USEFUL.test(fs[i].src)) return true;
      if (n.querySelectorAll('a[href]').length > 12) return true;
      var w = n.ownerDocument.createTreeWalker(n, 4, null), k = 0, x;
      while ((x = w.nextNode())) {
        if (/^(SCRIPT|STYLE|NOSCRIPT|TEMPLATE)$/.test(x.parentNode.nodeName)) continue;
        k += x.data.trim().length;
        if (k > 400) return true;
      }
      return false;
    }

    function fullCss() {
      return css + (procs.length ? '\n[' + ATTR + ']{display:none!important}\n' + styles : '')
        + (finds ? '\n[' + BA + ']{display:none!important}\n' + BSEL + '{display:none!important}' : '');
    }

    // ---------------------------------------------------------------- từng trang: trang này và các khung không có địa chỉ
    function setup(D) {
      if (D.__rpmIn) return;
      D.__rpmIn = 1;
      var own = null, sheet = null, pt = 0, gap = 100;
      var win = D.defaultView || W, judged = new WeakMap(), bt = 0, unlocked = false;

      function ensure() {
        var t = fullCss();
        if (!own || !own.isConnected) {
          var p = D.head || D.documentElement;
          if (!p) return;
          if (!own) own = D.createElement('style');
          p.appendChild(own);
        }
        if (own.textContent !== t) own.textContent = t;
        // Trang cấm <style> thì đi đường khác.
        if (!own.sheet && win.CSSStyleSheet && 'adoptedStyleSheets' in D) try {
          if (!sheet) sheet = new win.CSSStyleSheet();
          if (sheet.__t !== t) { sheet.replaceSync(t); sheet.__t = t; }
          if (Array.prototype.indexOf.call(D.adoptedStyleSheets, sheet) < 0) D.adoptedStyleSheets = Array.prototype.slice.call(D.adoptedStyleSheets).concat(sheet);
        } catch (x) { }
      }

      function proc() {
        if (!procs.length || pt) return;
        pt = setTimeout(function () {
          pt = 0;
          var t0 = Date.now();
          for (var i = 0; i < procs.length; i++) {
            try { var ns = exec(procs[i], D); if (ns.length) act(procs[i], ns); } catch (x) { }
          }
          gap = Math.min(1000, Math.max(100, (Date.now() - t0) * 8));
        }, gap);
      }

      function attach(f) {
        var w, d;
        try { w = f.contentWindow; d = f.contentDocument; if (!w || !d || w.__rpmAb) return; } catch (x) { return; }
        setup(d);
      }
      function hook(f) {
        if (!f.__rpmF) { f.__rpmF = 1; f.addEventListener('load', function () { attach(f); banners(); }); }
        attach(f);
      }
      function frames(n) {
        if (!n || n.nodeType !== 1) return;
        if (n.tagName === 'IFRAME' || n.tagName === 'FRAME') { hook(n); return; }
        var fs = n.querySelectorAll('iframe,frame');
        for (var i = 0; i < fs.length; i++) hook(fs[i]);
      }

      function banners() {
        if (!finds || bt) return;
        bt = setTimeout(function () {
          bt = 0;
          if (!finds) return;
          var hid = 0, big = false;
          try {
            qsa(D, BSEL).forEach(function (n) {
              if (isContent(n)) { n.setAttribute(KEEP, ''); return; }
              if (judged.has(n)) return;
              judged.set(n, 1);
              hid++;
              if (win.getComputedStyle(n).position === 'fixed') big = true;
            });
            var cs = D.querySelectorAll('img,iframe,a[style*="background"],div[style*="background-image"]');
            for (var i = 0, n = 0; i < cs.length && n < 600; i++) {
              var c = cs[i];
              var key = c.tagName === 'IMG' ? (c.currentSrc || c.src || '') : c.tagName === 'IFRAME' ? (c.src || '') : 'x';
              if (judged.get(c) === key || c.closest('[' + BA + ']')) continue;
              if (c.closest(BSEL)) { judged.set(c, key); continue; }
              n++;
              var v;
              try { v = judge(c, D, win); } catch (x) { v = null; }
              if (v === 0) continue;
              // Khung không có địa chỉ: ruột có thể tới sau, đừng chốt sớm.
              if (v || c.tagName !== 'IFRAME' || key) judged.set(c, key);
              if (!v || v === D.body || v === D.documentElement || v.hasAttribute(BA)) continue;
              var vr = v.getBoundingClientRect();
              if (vr.width * vr.height > win.innerWidth * win.innerHeight * 0.4) big = true;
              v.setAttribute(BA, '');
              hid++;
            }
          } catch (x) { }
          if (big && !unlocked) { unlocked = true; unlock(D, win); }
          if (hid) { try { W.webkit.messageHandlers.ads.postMessage({ n: hid }); } catch (x) { } }
        }, 250);
      }
      D.addEventListener('load', function (e) { var t = e.target; if (t && (t.tagName === 'IMG' || t.tagName === 'IFRAME')) banners(); }, true);
      [1000, 3000, 6000, 10000, 20000].forEach(function (ms) { setTimeout(banners, ms); });

      function all() { ensure(); frames(D.documentElement); proc(); banners(); }
      new MutationObserver(function (ms) {
        ensure();
        for (var i = 0; i < ms.length; i++)
          for (var j = 0; j < ms[i].addedNodes.length; j++) frames(ms[i].addedNodes[j]);
        proc();
        banners();
      }).observe(D, { childList: true, subtree: true, attributes: true, attributeFilter: ['class', 'id'] });
      pages.push(all);
      all();
      D.addEventListener('DOMContentLoaded', all);
      win.addEventListener('load', all);
    }

    // App đưa luật của trang vào đây, trước hoặc sau khi trang chạy đều được.
    W.__rpmAb = function (r) {
      if (r.css) css += '\n' + r.css;
      if (r.quiet) finds = false;
      (r.steps || []).forEach(function (s) { try { var c = compile(s, false); if (c) procs.push(c); } catch (x) { } });
      pages.forEach(function (f) { f(); });
    };
    setup(D0);
  } catch (x) { }
})();
"""#
}
