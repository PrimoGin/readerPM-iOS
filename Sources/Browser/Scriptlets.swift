/// Các đoạn mã chống quảng cáo (scriptlet) mà bộ lọc uBlock gọi bằng `##+js(tên, …)`. Tự viết theo tài liệu của uBlock,
/// không chép mã của họ. Chạy trong thế giới của trang, trước mọi mã của trang.
/// Không làm: nhóm `trusted-…` (được sửa nội dung trang tuỳ ý) và vài đoạn hiếm; quy tắc gọi chúng thì bỏ qua.
enum Scriptlets {
    private static let names: [String: String] = {
        let list: [String: [String]] = [
            "abort-on-property-read": ["aopr"],
            "abort-on-property-write": ["aopw"],
            "abort-current-script": ["acs", "acis", "abort-current-inline-script"],
            "abort-on-stack-trace": ["aost"],
            "set-constant": ["set"],
            "prevent-addEventListener": ["aeld", "addEventListener-defuser"],
            "prevent-setTimeout": ["nostif", "no-setTimeout-if", "setTimeout-defuser"],
            "prevent-setInterval": ["nosiif", "no-setInterval-if", "setInterval-defuser"],
            "adjust-setTimeout": ["nano-stb", "nano-setTimeout-booster"],
            "adjust-setInterval": ["nano-sib", "nano-setInterval-booster"],
            "prevent-requestAnimationFrame": ["norafif", "no-requestAnimationFrame-if"],
            "prevent-window-open": ["nowoif", "no-window-open-if", "window.open-defuser"],
            "remove-node-text": ["rmnt"],
            "prevent-fetch": ["no-fetch-if"],
            "prevent-xhr": ["no-xhr-if"],
            "json-prune": [],
            "set-local-storage-item": [],
            "set-session-storage-item": [],
            "set-cookie": [],
            "remove-cookie": ["cookie-remover"],
            "remove-attr": ["ra"],
            "remove-class": ["rc"],
            "set-attr": [],
            "href-sanitizer": [],
            "noeval": [],
            "prevent-eval-if": ["noeval-if"],
            "nowebrtc": [],
            "popads-dummy": ["popads.net"],
            "nofab": ["fuckadblock.js-3.2.0"],
            "disable-newtab-links": [],
        ]
        var out: [String: String] = [:]
        for (name, others) in list {
            out[name] = name
            others.forEach { out[$0] = name }
        }
        return out
    }()

    /// Ruột của `+js(…)` thành tên chuẩn và tham số; `nil` khi app không có đoạn đó.
    static func parse(_ text: String) -> [String]? {
        var parts: [String] = []
        var now = "", quote: Character?, escaped = false
        for c in text {
            if escaped {
                if c != "," { now.append("\\") }
                now.append(c)
                escaped = false
            } else if c == "\\" {
                escaped = true
            } else if let open = quote {
                now.append(c)
                if c == open { quote = nil }
            } else if c == "," {
                parts.append(now)
                now = ""
            } else {
                // Chỉ dấu nháy đứng đầu tham số mới là bao cả tham số.
                if "\"'`".contains(c), now.allSatisfy(\.isWhitespace), closes(text, c, parts.count) { quote = c }
                now.append(c)
            }
        }
        if escaped { now.append("\\") }
        parts.append(now)
        parts = parts.map { part in
            let clean = part.trimmingCharacters(in: .whitespaces)
            guard clean.count >= 3, let first = clean.first, first == clean.last, "\"'`".contains(first) else { return clean }
            return String(clean.dropFirst().dropLast())
        }
        guard var name = parts.first else { return nil }
        if name.hasSuffix(".js") { name = String(name.dropLast(3)) }
        guard let known = names[name] else { return nil }
        return [known] + parts.dropFirst()
    }

    /// Dấu nháy mở ở tham số này có dấu đóng ngay trước dấu phẩy hay cuối không; không thì nó chỉ là chữ thường.
    private static func closes(_ text: String, _ mark: Character, _ index: Int) -> Bool {
        text.filter { $0 == mark }.count >= 2
    }

    static func script(_ calls: [[String]], host: String) -> String {
        "if(location.hostname===\(PageRules.json(host)))(" + source + ")(\(PageRules.json(calls)))"
    }

    private static let source = #"""
function (rules) {
  var W = window, D = document;
  function esc(s) { return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'); }
  /** "/re/i" là biểu thức, chữ thường thì tìm chữ đó, trống là khớp hết. */
  function rx(p) {
    if (!p || p === '*') return /^/;
    var m = /^\/(.+)\/([gimsu]*)$/.exec(p);
    if (m) try { return new RegExp(m[1], m[2].replace('g', '')); } catch (x) { return /^\b$/; }
    return new RegExp(esc(p));
  }
  /** "!chữ" là khớp khi KHÔNG có chữ đó. */
  function test(p) {
    var no = !!p && p.charAt(0) === '!', r = rx(no ? p.slice(1) : p);
    return function (s) { return r.test(s) !== no; };
  }
  function code(f) {
    try { return typeof f === 'function' ? Function.prototype.toString.call(f) : f && f.handleEvent ? String(f.handleEvent) : String(f); } catch (x) { return ''; }
  }
  var own = 'rpm' + Math.random().toString(36).slice(2), listens = false;
  /** Dừng đúng đoạn mã đang chạy, không để lỗi này hiện ra trang. */
  function abort() {
    if (!listens) {
      listens = true;
      W.addEventListener('error', function (e) {
        if (String(e.message).indexOf(own) >= 0) { e.preventDefault(); e.stopImmediatePropagation(); }
      }, true);
    }
    throw new ReferenceError(own);
  }
  /** Bọc một hàm có sẵn; toString vẫn ra như hàm gốc. */
  function wrap(o, k, f) {
    var native = o && o[k];
    if (typeof native !== 'function') return;
    var p = new Proxy(native, { apply: function (t, me, args) { return f(t, me, args); } });
    try { o[k] = p; } catch (x) { }
    if (o[k] !== p) try { Object.defineProperty(o, k, { value: p, configurable: true, writable: true }); } catch (x) { }
  }
  /** Đi theo "a.b.c"; phần nào trang chưa tạo thì chờ tới lúc tạo. */
  function reach(o, chain, put) {
    var i = chain.indexOf('.');
    if (i < 0) { put(o, chain); return; }
    var k = chain.slice(0, i), rest = chain.slice(i + 1), v;
    try { v = o[k]; } catch (x) { return; }
    if (v !== null && (typeof v === 'object' || typeof v === 'function')) { reach(v, rest, put); return; }
    try {
      Object.defineProperty(o, k, {
        configurable: true, enumerable: true, get: function () { return v; },
        set: function (n) { v = n; if (n !== null && (typeof n === 'object' || typeof n === 'function')) reach(n, rest, put); }
      });
    } catch (x) { }
  }
  function watch(f, sel) {
    function run() { try { f(D); } catch (x) { } }
    var t = 0;
    new MutationObserver(function () { if (!t) t = setTimeout(function () { t = 0; run(); }, 60); })
      .observe(D, { childList: true, subtree: true, attributes: true, attributeFilter: sel });
    run();
    D.addEventListener('DOMContentLoaded', run);
  }
  var NOOP = function () { };
  /** Giá trị vô hại được phép đặt. */
  function plain(v) {
    switch (v) {
      case 'undefined': return { v: undefined };
      case 'false': return { v: false };
      case 'true': return { v: true };
      case 'null': return { v: null };
      case '': case "''": case 'emptyStr': return { v: '' };
      case '[]': case 'emptyArr': return { v: [] };
      case '{}': case 'emptyObj': return { v: {} };
      case 'noopFunc': return { v: function () { } };
      case 'trueFunc': return { v: function () { return true; } };
      case 'falseFunc': return { v: function () { return false; } };
      case 'throwFunc': return { v: function () { throw ''; } };
      case 'noopCallbackFunc': return { v: function () { return NOOP; } };
      case 'noopPromiseResolve': return { v: function () { return Promise.resolve(new Response()); } };
      case 'noopPromiseReject': return { v: function () { return Promise.reject(); } };
      case 'yes': case 'no': case 'on': case 'off': return { v: v };
    }
    return /^-?\d+(\.\d+)?$/.test(v) && Math.abs(+v) <= 32767 ? { v: +v } : null;
  }
  function stored(v) {
    if (/^(|undefined|null|true|false|yes|no|y|n|on|off|ok|accept|accepted|accept(ed)?all|reject|rejected|allow|allowed|deny|denied|essential|necessary|required|hide|hidden|closed?|dismissed|done|seen|visited|\{\}|\[\]|""|\$remove\$)$/i.test(v)) return true;
    return /^\d+$/.test(v) && +v <= 32767;
  }
  /** "method:POST url:/ads/", hoặc chỉ một địa chỉ. */
  function asks(p) {
    if (!p) return null;
    var t = [];
    (/^\/.*\/$/.test(p) ? [p] : p.split(/\s+/)).forEach(function (one) {
      var m = /^(url|method|body|mode|credentials|cache|redirect|referrer|integrity):(.*)$/.exec(one);
      t.push(m ? [m[1], test(m[2])] : ['url', test(one)]);
    });
    return function (q) { return t.every(function (x) { return q[x[0]] !== undefined && x[1](String(q[x[0]])); }); };
  }
  function filler(b) {
    if (b === 'emptyObj') return '{}';
    if (b === 'emptyArr') return '[]';
    if (b === 'true') return Math.random().toString(36).slice(2, 12);
    return '';
  }
  function prune(o, path) {
    if (o === null || typeof o !== 'object') return false;
    var i = path.indexOf('.'), k = i < 0 ? path : path.slice(0, i), rest = i < 0 ? '' : path.slice(i + 1), hit = false;
    if (k === '[]' || k === '{}' || k === '*') {
      if (k === '[]' && !Array.isArray(o)) return false;
      Object.keys(o).forEach(function (x) {
        if (rest) { if (prune(o[x], rest)) hit = true; } else { delete o[x]; hit = true; }
      });
      return hit;
    }
    if (!Object.prototype.hasOwnProperty.call(o, k)) return false;
    if (rest) return prune(o[k], rest);
    delete o[k];
    return true;
  }
  function has(o, path) {
    var ks = path.split('.');
    return (function go(v, i) {
      if (i === ks.length) return true;
      if (v === null || typeof v !== 'object') return false;
      if (ks[i] === '[]' || ks[i] === '{}' || ks[i] === '*') return Object.keys(v).some(function (x) { return go(v[x], i + 1); });
      return Object.prototype.hasOwnProperty.call(v, ks[i]) && go(v[ks[i]], i + 1);
    })(o, 0);
  }
  function timer(name) {
    return function (needle, wait) {
      if (!needle && !wait) return;
      var hit = test(needle), no = !!wait && wait.charAt(0) === '!', at = wait ? parseInt(no ? wait.slice(1) : wait, 10) : NaN;
      wrap(W, name, function (t, me, a) {
        if (typeof a[0] === 'function' || typeof a[0] === 'string')
          if (hit(code(a[0])) && (isNaN(at) || (parseInt(a[1] || 0, 10) === at) !== no))
            a = [NOOP].concat(Array.prototype.slice.call(a, 1));
        return Reflect.apply(t, me, a);
      });
    };
  }
  function faster(name) {
    return function (needle, wait, rate) {
      var hit = test(needle), w = wait === '*' ? -1 : parseInt(wait, 10) || 1000, r = Math.min(50, Math.max(0.001, parseFloat(rate) || 0.05));
      wrap(W, name, function (t, me, a) {
        if ((w === -1 || +a[1] === w) && hit(code(a[0]))) { a = Array.prototype.slice.call(a); a[1] = a[1] * r; }
        return Reflect.apply(t, me, a);
      });
    };
  }
  function keep(kind) {
    return function (k, v) {
      if (!k || !stored(v || '')) return;
      try {
        var box = W[kind];
        if (v === '$remove$') {
          var r = rx(k), all = /^\/.+\/$/.test(k);
          Object.keys(box).forEach(function (x) { if (all ? r.test(x) : x === k) box.removeItem(x); });
        } else box.setItem(k, v === '""' || v === undefined ? '' : v);
      } catch (x) { }
    };
  }

  var LIB = {
    'abort-on-property-read': function (chain) {
      if (chain) reach(W, chain, function (o, k) { try { Object.defineProperty(o, k, { get: abort, set: NOOP }); } catch (x) { } });
    },
    'abort-on-property-write': function (chain) {
      if (chain) reach(W, chain, function (o, k) {
        try { var v = o[k]; Object.defineProperty(o, k, { get: function () { return v; }, set: abort }); } catch (x) { }
      });
    },
    'abort-current-script': function (chain, needle, from) {
      if (!chain) return;
      var hit = test(needle), src = from ? rx(from) : null;
      reach(W, chain, function (o, k) {
        var d = Object.getOwnPropertyDescriptor(o, k), v;
        if (d && !d.configurable) return;
        if (!d || !d.get) try { v = o[k]; } catch (x) { return; }
        function look() {
          var s = D.currentScript;
          if (!s || !(s instanceof HTMLScriptElement)) return;
          if (src && !src.test(s.src)) return;
          var t = s.textContent;
          if (/^data:/.test(s.src)) try { t = /;base64,/.test(s.src) ? atob(s.src.split(',')[1]) : decodeURIComponent(s.src); } catch (x) { }
          if (hit(t)) abort();
        }
        try {
          Object.defineProperty(o, k, {
            configurable: true, enumerable: !d || d.enumerable,
            get: function () { look(); return d && d.get ? d.get.call(o) : v; },
            set: function (n) { look(); if (d && d.set) d.set.call(o, n); else v = n; }
          });
        } catch (x) { }
      });
    },
    'abort-on-stack-trace': function (chain, needle) {
      if (!chain) return;
      var hit = test(needle), here = location.href.split('#')[0];
      function look() {
        var st = String(new Error().stack || '');
        if (hit(needle === 'inlineScript' && st.indexOf(here) >= 0 ? 'inlineScript' : st)) abort();
      }
      reach(W, chain, function (o, k) {
        try { var v = o[k]; Object.defineProperty(o, k, { get: function () { look(); return v; }, set: function (n) { look(); v = n; } }); } catch (x) { }
      });
    },
    'set-constant': function (chain, value) {
      var c = plain(value === undefined ? '' : value);
      if (!chain || !c || (value === undefined)) return;
      reach(W, chain, function (o, k) {
        var v = c.v, cur;
        try { cur = o[k]; } catch (x) { return; }
        function other(n) { return n !== undefined && n !== null && v !== undefined && v !== null && typeof n !== typeof v; }
        if (other(cur)) return;
        try {
          Object.defineProperty(o, k, { configurable: true, enumerable: true, get: function () { return v; }, set: function (n) { if (other(n)) v = n; } });
        } catch (x) { try { o[k] = v; } catch (y) { } }
      });
    },
    'prevent-addEventListener': function (type, needle, how, sel) {
      if (!type && !needle) return;
      var t1 = type ? /^\/.+\/$/.test(type) ? rx(type) : new RegExp('^(' + esc(type) + ')$') : rx(''), hit = test(needle);
      function on(me) {
        if (how !== 'elements' || !sel) return true;
        if (sel === 'window') return me === W || me === undefined || me === null;
        if (sel === 'document') return me === D;
        try { return !!(me && me.matches && me.matches(sel)); } catch (x) { return false; }
      }
      var P = W.EventTarget && EventTarget.prototype;
      function f(t, me, a) { return t1.test(String(a[0])) && hit(code(a[1])) && on(me) ? undefined : Reflect.apply(t, me, a); }
      wrap(P, 'addEventListener', f);
      // Có mã khác đã đặt riêng hàm này lên document hay window.
      [D, W].forEach(function (o) { if (Object.prototype.hasOwnProperty.call(o, 'addEventListener')) wrap(o, 'addEventListener', f); });
    },
    'prevent-setTimeout': timer('setTimeout'),
    'prevent-setInterval': timer('setInterval'),
    'adjust-setTimeout': faster('setTimeout'),
    'adjust-setInterval': faster('setInterval'),
    'prevent-requestAnimationFrame': function (needle) {
      var hit = test(needle);
      if (needle) wrap(W, 'requestAnimationFrame', function (t, me, a) { return Reflect.apply(t, me, hit(code(a[0])) ? [NOOP] : a); });
    },
    'prevent-window-open': function (p, a, b) {
      var no = p === '0', wait = a;
      if (p === '0' || p === '1') { p = b || ''; if (!/^\d*$/.test(a || '')) { p = a; wait = b; } }
      var hit = test(p), fake = function () {
        return new Proxy(function () { }, {
          get: function (t, k) { return k === 'closed' ? false : k === 'opener' || k === Symbol.toPrimitive ? null : fake2; }, set: function () { return true; }
        });
      }, fake2 = function () { return null; };
      wrap(W, 'open', function (t, me, args) {
        if (hit(Array.prototype.join.call(args, ' ')) === no) return Reflect.apply(t, me, args);
        return wait ? fake() : null;
      });
    },
    'remove-node-text': function (name, needle, how, more) {
      if (!name || !needle) return;
      var tag = /^\/.+\/$/.test(name) ? rx(name) : new RegExp('^' + esc(name) + '$', 'i'), hit = test(needle), also = how === 'condition' && more ? test(more) : null;
      function one(n) {
        if (!n || !tag.test(n.nodeName) || !n.textContent) return;
        if (hit(n.textContent) && (!also || also(n.textContent))) n.textContent = '';
      }
      new MutationObserver(function (ms) {
        ms.forEach(function (m) { m.addedNodes.forEach(one); if (m.target.nodeName === 'SCRIPT') one(m.target); });
      }).observe(D, { childList: true, subtree: true });
      if (D.documentElement) D.querySelectorAll('*').forEach(function (n) { if (n !== D.currentScript) one(n); });
    },
    'prevent-fetch': function (p, body) {
      var hit = asks(p);
      if (!hit) return;
      wrap(W, 'fetch', function (t, me, a) {
        var q = { method: 'GET' }, i = a[0], o = a[1];
        [i instanceof Request ? i : null, o].forEach(function (x) {
          if (x) ['method', 'body', 'mode', 'credentials', 'cache', 'redirect', 'referrer', 'integrity'].forEach(function (k) { if (typeof x[k] === 'string') q[k] = x[k]; });
        });
        q.url = i instanceof Request ? i.url : String(i);
        if (!hit(q)) return Reflect.apply(t, me, a);
        var r = new Response(filler(body), { status: 200, statusText: 'OK' });
        try { Object.defineProperty(r, 'url', { value: new URL(q.url, location.href).href }); } catch (x) { }
        return Promise.resolve(r);
      });
    },
    'prevent-xhr': function (p, body) {
      var hit = asks(p), P = W.XMLHttpRequest && XMLHttpRequest.prototype, kept = new WeakMap();
      if (!hit || !P) return;
      wrap(P, 'open', function (t, me, a) {
        var q = { method: String(a[0]), url: String(a[1]) };
        if (hit(q)) kept.set(me, { url: q.url, wait: a[2] !== false }); else kept.delete(me);
        return Reflect.apply(t, me, a);
      });
      wrap(P, 'send', function (t, me, a) {
        var q = kept.get(me);
        if (!q) return Reflect.apply(t, me, a);
        var text = filler(body), v = text;
        if (me.responseType === 'json') try { v = JSON.parse(text); } catch (x) { v = null; }
        if (me.responseType === 'arraybuffer') v = new ArrayBuffer(0);
        if (me.responseType === 'blob') v = new Blob([]);
        function done() {
          var set = { readyState: 4, status: 200, statusText: 'OK', response: v, responseURL: q.url };
          if (!me.responseType || me.responseType === 'text') set.responseText = text;
          Object.keys(set).forEach(function (k) { try { Object.defineProperty(me, k, { value: set[k], configurable: true }); } catch (x) { } });
          ['readystatechange', 'load', 'loadend'].forEach(function (e) { me.dispatchEvent(new Event(e)); });
        }
        if (q.wait) setTimeout(done, 1); else done();
      });
    },
    'json-prune': function (gone, need, stack) {
      if (!gone || stack) return;
      var a = gone.split(/\s+/), b = need ? need.split(/\s+/) : [];
      function clean(o) {
        try { if (b.every(function (p) { return has(o, p); })) a.forEach(function (p) { prune(o, p); }); } catch (x) { }
        return o;
      }
      wrap(JSON, 'parse', function (t, me, args) { return clean(Reflect.apply(t, me, args)); });
      if (W.Response) wrap(Response.prototype, 'json', function (t, me, args) { return Reflect.apply(t, me, args).then(clean); });
    },
    'set-local-storage-item': keep('localStorage'),
    'set-session-storage-item': keep('sessionStorage'),
    'set-cookie': function (k, v, path) {
      if (!k || !v || !stored(v) || v === '$remove$') return;
      if (D.cookie.split(/;\s*/).indexOf(k + '=' + v) >= 0) return;
      D.cookie = k + '=' + v + '; path=' + (path === 'none' ? '' : '/');
    },
    'remove-cookie': function (p) {
      var r = rx(p), all = /^\/.+\/$/.test(p || '');
      function run() {
        D.cookie.split(';').forEach(function (c) {
          var k = c.split('=')[0].trim();
          if (!k || !(all || !p ? r.test(k) : k === p)) return;
          var off = k + '=; expires=Thu, 01 Jan 1970 00:00:00 GMT', h = location.hostname, up = h.replace(/^www/, '');
          ['', '; domain=' + h, '; domain=.' + h, '; domain=' + up].forEach(function (d) { D.cookie = off + d; D.cookie = off + d + '; path=/'; });
        });
      }
      run();
      W.addEventListener('beforeunload', run);
    },
    'remove-attr': function (names, sel) {
      if (!names) return;
      var a = names.split(/\s*\|\s*/), s = sel || a.map(function (n) { return '[' + n + ']'; }).join(',');
      watch(function () { D.querySelectorAll(s).forEach(function (e) { a.forEach(function (n) { if (e.hasAttribute(n)) e.removeAttribute(n); }); }); }, a);
    },
    'remove-class': function (names, sel) {
      if (!names) return;
      var a = names.split(/\s*\|\s*/), s = sel || a.map(function (n) { return '.' + CSS.escape(n); }).join(',');
      watch(function () { D.querySelectorAll(s).forEach(function (e) { a.forEach(function (n) { if (e.classList.contains(n)) e.classList.remove(n); }); }); }, ['class']);
    },
    'set-attr': function (sel, name, v) {
      if (!sel || !name || /^on|^src|^href/i.test(name) || !(v === undefined || stored(v) || /^\[[\w-]+\]$/.test(v))) return;
      watch(function () {
        D.querySelectorAll(sel).forEach(function (e) {
          var n = v && v.charAt(0) === '[' && v.length > 2 ? e.getAttribute(v.slice(1, -1)) : v || '';
          if (n !== null && e.getAttribute(name) !== n) e.setAttribute(name, n);
        });
      }, [name]);
    },
    'href-sanitizer': function (sel, from) {
      if (!sel) return;
      from = from || 'text';
      function get(e) {
        var t = '';
        if (from === 'text') t = e.textContent.trim();
        else if (/^\[.+\]$/.test(from)) t = e.getAttribute(from.slice(1, -1)) || '';
        else if (/^\?\S+$/.test(from)) t = new URL(e.href, location.href).searchParams.get(from.slice(1)) || '';
        if (!/^https?:\/\/\S+$/.test(t)) return '';
        try { return new URL(t).href; } catch (x) { return ''; }
      }
      watch(function () {
        D.querySelectorAll(sel).forEach(function (e) {
          if (e.nodeName !== 'A' || !e.hasAttribute('href')) return;
          try { var u = get(e); if (u && e.href !== u) e.setAttribute('href', u); } catch (x) { }
        });
      }, ['href']);
    },
    'noeval': function () { wrap(W, 'eval', function () { }); },
    'prevent-eval-if': function (needle) {
      var hit = test(needle);
      wrap(W, 'eval', function (t, me, a) { return hit(String(a[0])) ? undefined : Reflect.apply(t, me, a); });
    },
    'nowebrtc': function () {
      ['RTCPeerConnection', 'webkitRTCPeerConnection'].forEach(function (k) {
        if (!W[k]) return;
        var f = function () { };
        f.prototype = { close: NOOP, createDataChannel: NOOP, createOffer: NOOP, setRemoteDescription: NOOP, addEventListener: NOOP, toString: function () { return '[object RTCPeerConnection]'; } };
        try { W[k] = f; } catch (x) { }
      });
    },
    'popads-dummy': function () {
      ['PopAds', 'popns'].forEach(function (k) { try { Object.defineProperty(W, k, { value: {} }); } catch (x) { } });
    },
    'nofab': function () {
      var F = function () { };
      ['check', 'clearEvent', 'emitEvent', 'on', 'onDetected', 'setOption', 'options'].forEach(function (k) { F.prototype[k] = function () { return this; }; });
      F.prototype.onNotDetected = function (f) { try { if (typeof f === 'function') f(); } catch (x) { } return this; };
      F.prototype.on = function (seen, f) { if (!seen) this.onNotDetected(f); return this; };
      ['FuckAdBlock', 'BlockAdBlock', 'SniffAdBlock'].forEach(function (k) { try { Object.defineProperty(W, k, { value: F }); } catch (x) { } });
      ['fuckAdBlock', 'blockAdBlock', 'sniffAdBlock'].forEach(function (k) { try { Object.defineProperty(W, k, { value: new F() }); } catch (x) { } });
    },
    'disable-newtab-links': function () {
      D.addEventListener('click', function (e) {
        for (var n = e.target; n; n = n.parentNode) if (n.localName === 'a' && n.hasAttribute('target')) { e.stopPropagation(); e.preventDefault(); return; }
      }, true);
    }
  };
  rules.forEach(function (r) { try { LIB[r[0]].apply(null, r.slice(1)); } catch (x) { } });
}
"""#
}
