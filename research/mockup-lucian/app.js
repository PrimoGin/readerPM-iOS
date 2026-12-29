/* Bản mô phỏng readerPM iPhone. Chuyển động lấy từ Lucian UX/UI Prompt, MIT License (c) 2026 Seokwoooo,
   https://lucianlabs.dev/uxui-prompt/ : #013 #014 #017 #039 #061 #212 #277 #336 #343 #347 #416 #435 #436 #438 #474 #475 */
{
  const $ = s => document.querySelector(s), $$ = s => [...document.querySelectorAll(s)];
  const it = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const app = $('#app'), W = () => app.clientWidth, H = () => app.clientHeight;
  const kep = (v, a, b) => Math.max(a, Math.min(b, v));
  const nho = { doc(k) { try { return localStorage.getItem(k); } catch { return null; } }, ghi(k, v) { try { localStorage.setItem(k, v); } catch {} } };
  const the = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };

  // ---------- #416: thanh chọn, đầu đi trước giãn ra, đầu sau đuổi theo
  function thanhChon(root, khiChon) {
    const tabs = [...root.querySelectorAll('[role=tab]')], th = root.querySelector('.u416-th'); let cur = 0;
    const dat = (i, dong) => {
      const t = tabs[i], phai = i > cur;
      th.style.setProperty('--tl', dong ? (phai ? '.55s' : '.32s') : '0s'); th.style.setProperty('--tr', dong ? (phai ? '.32s' : '.55s') : '0s');
      th.style.setProperty('--l', t.offsetLeft + 'px'); th.style.setProperty('--r', root.clientWidth - t.offsetLeft - t.offsetWidth + 'px');
      cur = i; tabs.forEach((x, k) => { x.setAttribute('aria-selected', k === i); x.tabIndex = k === i ? 0 : -1; });
    };
    tabs.forEach((t, i) => { t.onclick = () => { dat(i, true); khiChon(i, t); }; });
    phim(root, tabs);
    new ResizeObserver(() => dat(cur, false)).observe(root);
    return i => { dat(i, false); };
  }
  function phim(root, tabs) {
    root.addEventListener('keydown', e => {
      const d = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : 0; if (!d) return;
      e.preventDefault(); const n = tabs[(tabs.indexOf(document.activeElement) + d + tabs.length) % tabs.length]; n.focus(); n.click();
    });
  }
  const doiMau = v => { document.body.dataset.mau = v; nho.ghi('mau', v); };
  const datMau = thanhChon($('#mau'), (i, t) => doiMau(t.dataset.v));
  const mauCu = nho.doc('mau'), oMau = ['toi', 'kem', 'tim'].indexOf(mauCu);
  if (oMau > 0) { doiMau(mauCu); datMau(oMau); }
  const NOI = ['Dùng được bảng tên riêng.', 'Nhanh, dùng được bảng tên riêng.', 'PikPak nghe và dịch luôn, không tốn lượt Gemini.'];
  thanhChon($('#dich'), i => { $('#dichNoi').textContent = NOI[i]; });

  // ---------- #435: thẻ báo có hoàn tác, vuốt ngang để bỏ
  const bao = (() => {
    const rg = $('#bao'), SONG = 4500; let ds = [];
    const xep = () => { const s = ds.filter(t => !t.het); s.forEach((t, k) => { const i = s.length - 1 - k; t.el.style.setProperty('--y', -i * 11 + 'px'); t.el.style.setProperty('--s', 1 - i * .055); t.el.style.setProperty('--o', i < 3 ? 1 : 0); t.el.style.zIndex = 20 - i; t.el.classList.toggle('is-back', i > 0); }); };
    const hen = (t, ms) => { clearTimeout(t.tm); t.el.querySelector('.u435-pb').innerHTML = `<i style="animation-duration:${ms}ms"></i>`; t.tm = setTimeout(() => bo(t), ms); };
    function bo(t, huong) {
      if (t.het) return; t.het = true; clearTimeout(t.tm); t.el.style.pointerEvents = 'none';
      const xong = () => { t.el.remove(); ds = ds.filter(x => x !== t); }; xep();
      if (it) return xong();
      const y = t.el.style.getPropertyValue('--y') || '0px';
      const cuoi = huong ? { transform: `translate3d(${huong * 420}px,${y},0) rotate(${huong * 6}deg)`, opacity: 0 } : { transform: `translate3d(0,calc(${y} + 14px),0) scale(.94)`, opacity: 0 };
      t.el.animate([{ transform: `translate3d(${t.dx || 0}px,${y},0)`, opacity: 1 }, cuoi], { duration: 260, easing: 'cubic-bezier(.4,0,.6,1)', fill: 'forwards' }).onfinish = xong;
    }
    return (chu, hoanTac, chuLai = 'Đã hoàn tác') => {
      const el = the('div', 'u435-t', '<span class="u435-ic" aria-hidden="true"><span class="ok"><svg viewBox="0 0 24 24"><path d="m6 12.5 4 4 8-9"/></svg></span><span class="bk"><svg viewBox="0 0 24 24"><path d="M9 14 4.5 9.5 9 5"/><path d="M4.5 9.5h9a5.5 5.5 0 0 1 0 11H11"/></svg></span></span><span class="u435-tx"><b></b><b aria-hidden="true"></b></span>' + (hoanTac ? '<button type="button" class="u435-un">Hoàn tác</button>' : '') + '<span class="u435-pb" aria-hidden="true"></span>');
      const b = el.querySelectorAll('.u435-tx b'); b[0].textContent = chu; b[1].textContent = chuLai;
      const t = { el };
      if (hoanTac) el.querySelector('.u435-un').onclick = () => { if (t.lai) return; t.lai = true; el.classList.add('is-undo'); b[1].removeAttribute('aria-hidden'); hoanTac(); hen(t, 1600); };
      let x0 = null, cu = [];
      el.onpointerdown = e => { if (e.target.closest('button') || t.het) return; x0 = e.clientX; cu = [[x0, e.timeStamp]]; el.classList.add('is-drag'); el.setPointerCapture(e.pointerId); };
      el.onpointermove = e => { if (x0 == null) return; t.dx = e.clientX - x0; cu.push([e.clientX, e.timeStamp]); if (cu.length > 5) cu.shift(); el.style.setProperty('--x', t.dx + 'px'); };
      el.onpointerup = el.onpointercancel = () => {
        if (x0 == null) return; x0 = null; el.classList.remove('is-drag');
        const a = cu[0], z = cu.at(-1), v = z[1] > a[1] ? (z[0] - a[0]) / (z[1] - a[1]) : 0;
        if (Math.abs(t.dx) > 80 || Math.abs(v) > .6) return bo(t, (Math.abs(v) > .6 ? v : t.dx) > 0 ? 1 : -1);
        t.dx = 0; el.style.setProperty('--x', '0px');
      };
      if (!it) { el.classList.add('is-in'); el.style.cssText = '--y:84px;--s:.9;--o:0;transition:none'; }
      rg.append(el); void el.offsetWidth; el.style.transition = '';
      ds.push(t); hen(t, SONG); const s = ds.filter(x => !x.het); if (s.length > 3) bo(s[0]); xep();
    };
  })();

  // ---------- #336: bảng trượt từ dưới, kéo xuống để đóng
  const bang = (() => {
    const sh = $('#bang'), hd = $('#bangHd'), nen = $('#moToi'); let cao = 0, y = 0, vy = 0, dich = 0, raf = 0, cuoi = 0, mo = false, ve = null;
    const paint = () => { sh.style.transform = `translateY(${y}px)`; nen.style.setProperty('--p', kep(-y / (cao || 1), 0, 1)); };
    const buoc = n => {
      raf = 0; const dt = Math.min(.032, Math.max(0, (n - cuoi) / 1000)); cuoi = n;
      vy += (-320 * (y - dich) - 28 * vy) * dt; y += vy * dt;
      if (Math.abs(y - dich) < .4 && Math.abs(vy) < 8) { y = dich; vy = 0; paint(); if (!mo) { sh.style.visibility = 'hidden'; ve?.focus({ preventScroll: true }); } return; }
      paint(); raf = requestAnimationFrame(buoc);
    };
    const chay = () => { if (it) { y = dich; vy = 0; paint(); if (!mo) sh.style.visibility = 'hidden'; return; } if (!raf) { cuoi = performance.now(); raf = requestAnimationFrame(buoc); } };
    const dong = () => { if (!mo) return; mo = false; nen.classList.remove('on'); dich = 0; chay(); };
    let y0 = null, s0 = 0, cu = [];
    hd.onpointerdown = e => { y0 = e.clientY; s0 = y; vy = 0; cu = [[performance.now(), y]]; cancelAnimationFrame(raf); raf = 0; hd.setPointerCapture(e.pointerId); };
    hd.onpointermove = e => { if (y0 == null) return; let v = s0 + e.clientY - y0; if (v < dich) v = dich + (v - dich) * .22; y = v; paint(); cu.push([performance.now(), y]); if (cu.length > 6) cu.shift(); };
    hd.onpointerup = hd.onpointercancel = () => { if (y0 == null) return; y0 = null; const a = cu[0], b = cu.at(-1), dt = (b[0] - a[0]) / 1000; vy = dt > .001 ? (b[1] - a[1]) / dt : 0; if (y + vy * .2 > dich * .55) dong(); else chay(); };
    nen.onclick = dong;
    sh.addEventListener('keydown', e => { if (e.key === 'Escape') { e.stopPropagation(); dong(); } });
    return { dong, mo(ten, phu, ruot) {
      ve = document.activeElement; $('#bangTen').textContent = ten; $('#bangPhu').textContent = phu || ''; const r = $('#bangRuot'); r.replaceChildren(...[].concat(ruot));
      cao = sh.offsetHeight - 34; dich = -cao; mo = true; sh.style.visibility = 'visible'; nen.classList.add('on'); chay(); (r.querySelector('button') || sh).focus({ preventScroll: true });
    } };
  })();
  const VE = {
    xem: '<path d="M8 5.5v13l11-6.5z"/>', dau: '<path d="M4 12.5l5 5 11-11"/>', tai: '<path d="M12 4v11M7 11l5 5 5-5M4 20h16"/>', doi: '<path d="M4 20h4L19 9l-4-4L4 16z"/>', luu: '<path d="M6 3h12v18l-6-5-6 5z"/>',
    xoa: '<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/>', link: '<path d="M10 14a4 4 0 0 0 6 0l3-3a4 4 0 0 0-6-6l-1 1M14 10a4 4 0 0 0-6 0l-3 3a4 4 0 0 0 6 6l1-1"/>', chia: '<path d="M12 15V4M8 8l4-4 4 4M5 13v6h14v-6"/>', muc: '<path d="M3 7h6l2 2h10v10H3zM12 11.5v5M9.5 14h5"/>', chu: '<path d="M3 6h18v12H3zM6.5 13h4M13 13h4.5"/>'
  };
  const svg = k => `<svg viewBox="0 0 24 24" aria-hidden="true">${VE[k]}</svg>`;
  const lenh = (k, chu, lam, them = '') => { const b = the('button', 'lenh ' + them, `<i>${svg(k)}</i><span></span>`); b.type = 'button'; b.querySelector('span').textContent = chu; b.onclick = () => { bang.dong(); lam(); }; return b; };

  // ---------- #436: hỏi trước khi xoá
  const hop = (() => {
    const r = $('#hop'); let xong = null, ban = false, ve = null;
    const dong = () => { r.classList.add('is-pre'); setTimeout(() => { r.hidden = true; r.classList.remove('is-del'); ban = false; ve?.focus?.({ preventScroll: true }); }, it ? 0 : 320); };
    $('#hopKhong').onclick = () => { if (!ban) dong(); };
    $('#hopCo').onclick = () => { if (ban) return; ban = true; r.classList.add('is-del'); setTimeout(() => { dong(); xong(); }, it ? 100 : 1300); };
    r.addEventListener('keydown', e => {
      if (e.key === 'Escape' && !ban) dong();
      if (e.key === 'Tab') { e.preventDefault(); (document.activeElement === $('#hopKhong') ? $('#hopCo') : $('#hopKhong')).focus(); }
    });
    return (ten, noi, lam) => { ve = document.activeElement; $('#hopT').textContent = ten; $('#hopP').textContent = noi; xong = lam; r.hidden = false; void r.offsetWidth; r.classList.remove('is-pre'); $('#hopKhong').focus({ preventScroll: true }); };
  })();

  // ---------- Danh sách phim: #039 thanh trượt, #014 dấu chọn, #343 về đầu trang
  let ma = 0; const P = (ten, phu, loai = 'phim', xem = false) => ({ id: ++ma, ten, phu, loai, xem });
  const KHO = [
    [P('Phim bộ', 'Thư mục, 24 mục', 'muc'), P('Phim lẻ', 'Thư mục, 12 mục', 'muc'), P('Phim tài liệu mẫu.mkv', '2,1 GB, 1 giờ 42 phút', 'phim', true), P('Video chuyến đi.mp4', '640 MB, 12 phút'), P('Buổi hoà nhạc mẫu.mp4', '1,4 GB, 58 phút'), P('Phỏng vấn mẫu.mkv', '820 MB, 31 phút'), P('Phim mẫu, tập 1.mkv', '1,2 GB, 45 phút', 'phim', true), P('Phim mẫu, tập 2.mkv', '1,2 GB, 44 phút', 'phim', true), P('Phim mẫu, tập 3.mkv', '1,2 GB, 46 phút'), P('Phim mẫu, tập 4.mkv', '1,3 GB, 47 phút'), P('Phim mẫu, tập 5.mkv', '1,2 GB, 45 phút'), P('Phụ đề mẫu.srt', '86 KB', 'chu')],
    [P('Kho nhà', 'Thư mục, 38 mục', 'muc'), P('Phim đang xem', 'Thư mục, 6 mục', 'muc'), P('Phim gia đình mẫu.mkv', '4,6 GB, 2 giờ 4 phút'), P('Quay ở cảng.mov', '900 MB, 7 phút')],
    [P('Kênh phim mẫu', '214 video', 'muc'), P('Tin đã lưu', '18 video', 'muc'), P('Clip bạn gửi.mp4', '46 MB, 3 phút'), P('Bài giảng mẫu.mp4', '310 MB, 52 phút')],
    [P('Phim đã tải.mp4', '1,1 GB, 1 giờ 12 phút'), P('Phu de', 'Thư mục, 9 mục', 'muc'), P('Ghi âm mẫu.m4a', '8 MB, 9 phút')]
  ];
  const hinh = l => l === 'muc' ? '<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path d="M2.5 5.5h7l2 2.3h10v11.7h-19z" fill="var(--cat)" stroke="var(--vien)" stroke-width="1.7" stroke-linejoin="round"/></svg>'
    : l === 'phim' ? '<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><rect x="2.5" y="4.5" width="19" height="15" rx="2.5" fill="#EF7168" stroke="var(--vien)" stroke-width="1.7" style="fill:var(--ux-accent)"/><path d="M10 8.5v7l5.5-3.5z" fill="var(--ux-accent-ink)"/></svg>'
    : '<svg class="ic" viewBox="0 0 24 24" fill="none" stroke="var(--ux-ink-2)" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 3h8l4 4v14H6zM9 12h6M9 16h6"/></svg>';
  const TICK = '<span class="u014-box" aria-hidden="true"><svg viewBox="0 0 26 26"><path d="M7.5 13.5l3.8 3.8 7.4-8"/></svg></span>';
  const ds = $('#ds'), m0 = $('#m0'); let nguon = 0, chon = new Set(), dangChon = false;
  const THAY = '<svg class="thay" viewBox="0 0 24 24" role="img" aria-label="Đã xem"><circle cx="12" cy="12" r="10" fill="var(--ok)"/><path d="M7.5 12.4l3 3 6-6.4" stroke="var(--ok-ink)" stroke-width="2.4" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>';
  function hang(p) {
    const e = the('div', 'hang', `<button class="o" type="button" aria-pressed="${chon.has(p.id)}">${TICK}</button><button class="mo" type="button">${hinh(p.loai)}<span style="flex:1;min-width:0"><b></b><small></small></span></button>${p.xem ? THAY : ''}<button class="ba" type="button"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="5" cy="12" r="2"/><circle cx="12" cy="12" r="2"/><circle cx="19" cy="12" r="2"/></svg></button>`);
    e.dataset.id = p.id; e.querySelector('b').textContent = p.ten; e.querySelector('small').textContent = p.phu;
    e.querySelector('.o').setAttribute('aria-label', 'Chọn ' + p.ten); e.querySelector('.ba').setAttribute('aria-label', 'Thêm lựa chọn cho ' + p.ten);
    e.querySelector('.o').onclick = () => tich(p, e);
    e.querySelector('.mo').onclick = () => dangChon ? tich(p, e) : p.loai === 'phim' ? phat.mo(p.ten.replace(/\.\w+$/, ''), e) : bao(p.loai === 'muc' ? 'Thư mục này chỉ để minh hoạ' : 'File này chỉ để minh hoạ');
    e.querySelector('.ba').onclick = () => bangPhim(p);
    return e;
  }
  const ANH = [['Bến cảng sớm', ['#FFC48A', '#EF7168', '#3A1D1B'], 210], ['Bãi Sau', ['#FFF3DC', '#E9A27C', '#7A3B35'], 80], ['Hải đăng', ['#F5CF90', '#CD5352', '#2A1412'], 200]];
  const veAnh = ([, c, x], k) => `<svg viewBox="0 0 300 400" preserveAspectRatio="xMidYMid slice" aria-hidden="true"><defs><linearGradient id="${k}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${c[0]}"/><stop offset=".6" stop-color="${c[1]}"/><stop offset="1" stop-color="${c[2]}"/></linearGradient></defs><rect width="300" height="400" fill="url(#${k})"/><circle cx="${x}" cy="150" r="46" fill="#fff" opacity=".55"/><path d="M0 270C70 220 130 250 190 230S270 210 300 240V400H0Z" fill="${c[2]}" opacity=".55"/><path d="M0 310C80 280 150 320 220 300S290 290 300 300V400H0Z" fill="${c[2]}" opacity=".85"/></svg>`;
  function veDs(huong = 0) {
    const cu = [...ds.children].filter(e => !e.dataset.di), moi = KHO[nguon].map(hang);
    if (nguon === 3) { const a = the('div', 'anh'); ANH.forEach((x, i) => { const b = the('button', '', veAnh(x, 'nho' + i)); b.type = 'button'; b.setAttribute('aria-label', 'Mở ảnh ' + x[0]); b.onclick = () => anh.mo(i); a.append(b); }); moi.unshift(a); }
    if (it || !huong) { ds.replaceChildren(...moi); return; }
    const giu = the('div'); giu.dataset.di = 1; giu.style.cssText = 'position:absolute;inset:0 0 auto;pointer-events:none'; giu.append(...cu); ds.replaceChildren(giu, ...moi);
    moi.forEach((e, k) => e.animate([{ transform: `translateX(${huong * 70}%)`, opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: 550, delay: Math.min(k, 8) * 45, easing: 'cubic-bezier(.34,1.3,.64,1)', fill: 'backwards' }));
    cu.forEach((e, k) => e.animate([{ opacity: 1 }, { transform: `translateX(${-huong * 60}%)`, opacity: 0 }], { duration: 380, delay: Math.min(k, 8) * 20, easing: 'cubic-bezier(.4,0,.7,1)', fill: 'forwards' }));
    setTimeout(() => giu.remove(), 620);
  }
  {
    const r = $('#nguon'), tabs = [...r.querySelectorAll('.u039-tab')], pill = r.querySelector('.u039-pill');
    const doi = () => { const t = tabs[nguon]; pill.style.setProperty('--x', t.offsetLeft + 'px'); pill.style.setProperty('--w', t.offsetWidth + 'px'); };
    tabs.forEach((t, i) => { t.tabIndex = i ? -1 : 0; t.onclick = () => { if (i === nguon) return; const h = i > nguon ? 1 : -1; nguon = i; thoiChon(); tabs.forEach((x, k) => { x.setAttribute('aria-selected', k === i); x.tabIndex = k === i ? 0 : -1; }); doi(); veDs(h); }; });
    phim(r, tabs); new ResizeObserver(doi).observe(r);
  }
  const lamMoi = p => { const e = ds.querySelector(`[data-id="${p.id}"]`); e?.replaceWith(hang(p)); };
  function xoaPhim(bo) {
    const n = nguon, truoc = KHO[n].slice(), id = new Set(bo.map(p => p.id));
    bo.forEach(p => ds.querySelector(`[data-id="${p.id}"]`)?.classList.add('bay'));
    KHO[n] = truoc.filter(p => !id.has(p.id));
    setTimeout(() => { if (n === nguon) veDs(); }, it ? 0 : 340);
    bao(bo.length > 1 ? `Đã xoá ${bo.length} mục` : 'Đã xoá ' + bo[0].ten, () => { KHO[n] = truoc; if (n === nguon) veDs(); }, 'Đã lấy lại');
  }
  const danhDau = bo => { const cu = bo.map(p => p.xem), dat = v => bo.forEach((p, i) => { p.xem = v ?? cu[i]; }); const v = !bo.every(p => p.xem); dat(v); veDs(); bao(v ? 'Đã đánh dấu đã xem' : 'Đã bỏ dấu đã xem', () => { dat(); veDs(); }); };
  function bangPhim(p) {
    const xoa = () => hop('Xoá mục này?', `“${p.ten}” sẽ rời khỏi danh sách. Đây là bản mô phỏng, không đụng tới phim thật.`, () => xoaPhim([p]));
    const r = [];
    if (p.loai === 'phim') r.push(lenh('xem', 'Xem', () => phat.mo(p.ten.replace(/\.\w+$/, ''))), lenh('dau', p.xem ? 'Bỏ dấu đã xem' : 'Đánh dấu đã xem', () => danhDau([p])), lenh('tai', 'Tải về máy', () => { themViec(p.ten); bao('Đã thêm vào Tải về'); }));
    r.push(lenh('luu', 'Thêm vào Danh sách của tôi', () => bao('Đã thêm vào Danh sách của tôi', () => {})), lenh('xoa', 'Xoá', xoa, 'do'));
    bang.mo(p.ten, p.phu, r);
  }
  function demChon() { $('#xoaNhieu').classList.toggle('on', dangChon && chon.size > 0); $('#xoaNhieu').setAttribute('aria-hidden', !(dangChon && chon.size)); $('#xoaHet').textContent = `Xoá (${chon.size})`; $('#duoi').style.visibility = dangChon && chon.size ? 'hidden' : ''; }
  function tich(p, e) { chon.has(p.id) ? chon.delete(p.id) : chon.add(p.id); e.querySelector('.o').setAttribute('aria-pressed', chon.has(p.id)); demChon(); }
  function thoiChon() { dangChon = false; chon.clear(); ds.classList.remove('chon'); $('#chonNhieu').textContent = 'Chọn nhiều'; $$('.o').forEach(o => o.setAttribute('aria-pressed', false)); demChon(); }
  $('#chonNhieu').onclick = () => { if (dangChon) return thoiChon(); dangChon = true; ds.classList.add('chon'); $('#chonNhieu').textContent = 'Xong'; };
  const daChon = () => KHO[nguon].filter(p => chon.has(p.id));
  $('#xemHet').onclick = () => { const b = daChon(); thoiChon(); danhDau(b); };
  $('#xoaHet').onclick = () => { const b = daChon(); hop(`Xoá ${b.length} mục?`, 'Các mục đã chọn sẽ rời khỏi danh sách. Đây là bản mô phỏng.', () => { thoiChon(); xoaPhim(b); }); };
  $('#tiep').onclick = () => phat.mo('Phim mẫu, tập 3', $('.anhnho'));
  veDs();

  // #343
  {
    const up = $('#len'), ring = up.querySelector('.u343-ring'), rk = up.querySelector('.u343-rk'), C = 2 * Math.PI * 24; let bay = false; ring.style.strokeDasharray = C;
    const ve = () => { const m = m0.scrollHeight - m0.clientHeight; ring.style.strokeDashoffset = C * (1 - (m ? m0.scrollTop / m : 0)); if (!bay) up.classList.toggle('show', m0.scrollTop > 160 && man === 0 && !(dangChon && chon.size)); };
    m0.addEventListener('scroll', ve, { passive: true });
    up.onclick = () => {
      if (bay) return; bay = true; up.classList.add('fly'); const s = m0.scrollTop, t0 = performance.now(), D = it ? 1 : 900;
      if (!it) rk.animate([{ transform: 'none' }, { transform: 'translateY(4px)', offset: .15 }, { transform: 'translateY(-260px)' }], { duration: 900, easing: 'cubic-bezier(.6,0,.8,.4)' });
      (function f(n) { const k = kep((n - t0) / D, 0, 1), e = k < .5 ? 4 * k ** 3 : 1 - (-2 * k + 2) ** 3 / 2; m0.scrollTop = s * (1 - e); if (k < 1) return requestAnimationFrame(f); setTimeout(() => { bay = false; up.classList.remove('fly'); ve(); }, 200); })(t0);
    };
  }

  // ---------- Thanh dưới
  var man = 0; const nav = $$('#duoi button');
  function sang(i) { if (i !== 0) thoiChon(); man = i; $$('.man').forEach(m => m.classList.toggle('on', m.id === 'm' + i)); nav.forEach((b, k) => k === i ? b.setAttribute('aria-current', 'page') : b.removeAttribute('aria-current')); $('#duoi').style.setProperty('--t', i); $('#len').classList.toggle('show', i === 0 && m0.scrollTop > 160); }
  nav.forEach((b, i) => { b.onclick = () => sang(i); });

  // ---------- #475: nút Thêm biến thành menu
  {
    const sh = $('#them'), tg = sh.querySelector('.u475-tg'), lb = sh.querySelector('.u475-lb'), mn = sh.querySelector('.u475-mn'); let mo = false, hen = [];
    const sau = (f, ms) => hen.push(setTimeout(f, ms));
    const rong = () => sh.style.setProperty('--u475-w', Math.ceil(40 + lb.offsetWidth + 18) + 'px');
    const nhan = (t, ok) => { lb.classList.add('is-swap'); sau(() => { lb.textContent = t; sh.classList.toggle('is-done', ok); rong(); lb.classList.remove('is-swap'); }, 160); };
    const dat = v => { mo = v; sh.classList.toggle('is-open', v); tg.setAttribute('aria-expanded', v); };
    tg.onclick = () => { hen.forEach(clearTimeout); hen = []; if (sh.classList.contains('is-done')) { sh.classList.remove('is-done'); } lb.classList.remove('is-swap'); lb.textContent = 'Thêm'; rong(); dat(!mo); };
    [['link', 'Thêm link vào PikPak', 'Đã thêm link'], ['chia', 'Mở link chia sẻ', 'Đã mở link'], ['muc', 'Thư mục mới', 'Đã tạo'], ['tai', 'Lấy file từ máy', 'Đã lấy file']].forEach(([k, chu, xong], i) => {
      const b = the('button', 'u475-it', `<i>${svg(k)}</i>${chu}`); b.type = 'button'; b.setAttribute('role', 'menuitem'); b.style.setProperty('--i', i); mn.append(b);
      b.onclick = () => { dat(false); sau(() => nhan(xong, true), it ? 0 : 260); sau(() => nhan('Thêm', false), 2100); };
    });
    app.addEventListener('pointerdown', e => { if (mo && !sh.contains(e.target)) dat(false); }, true);
    sh.addEventListener('keydown', e => { if (e.key === 'Escape' && mo) { dat(false); tg.focus(); } });
    rong();
  }

  // ---------- Tải về: thanh chạy thật, nút tạm dừng biến hình
  const VIEC = [];
  function themViec(ten, p = 0) {
    const e = the('div', 'viec is-play', '<div><b></b><span class="vach"><i></i></span><small></small></div><button class="tron" type="button"><span class="u474-ic" aria-hidden="true"><i></i><i></i></span></button>');
    const v = { p, chay: true, e }; e.querySelector('b').textContent = ten; const n = e.querySelector('button');
    v.ve = () => { e.querySelector('.vach i').style.width = v.p + '%'; e.querySelector('small').textContent = v.p >= 100 ? 'Xong, bấm để xem' : `${Math.floor(v.p)}%, ${v.chay ? '5,4 MB/s, còn ' + Math.max(1, Math.ceil((100 - v.p) / 9)) + ' phút' : 'đang tạm dừng'}`; e.classList.toggle('is-play', v.chay && v.p < 100); n.setAttribute('aria-label', v.p >= 100 ? 'Xem' : v.chay ? 'Tạm dừng' : 'Tải tiếp'); };
    n.onclick = () => { if (v.p >= 100) return phat.mo(ten.replace(/\.\w+$/, '')); v.chay = !v.chay; v.ve(); };
    v.ve(); VIEC.push(v); $('#viec').prepend(e);
  }
  themViec('Video chia sẻ mẫu.mp4', 18); themViec('Phim mẫu, tập 4.mkv', 62);
  setInterval(() => VIEC.forEach(v => { if (!v.chay || v.p >= 100 || document.hidden) return; v.p = Math.min(100, v.p + .7); v.ve(); if (v.p >= 100) bao('Tải xong ' + v.e.querySelector('b').textContent); }), 400);
  $('#timLink').onsubmit = e => { e.preventDefault(); const o = $('#link'); if (!o.value.trim()) { bao('Anh dán link vào ô trước đã'); return o.focus(); } o.value = ''; o.blur(); themViec('Video từ link.mp4'); bao('Đã bắt đầu tải'); };

  // ---------- #013: công tắc co giãn, kéo được
  [['Chờ phụ đề AI', 1], ['Tự sang tập kế', 1], ['Hiện cả tiếng gốc', 0], ['Ghi nhớ chỗ đang xem', 1]].forEach(([ten, bat], i) => {
    const d = the('div', 'dong', `<span id="ct${i}">${ten}</span><button class="u013-sw" type="button" role="switch" aria-labelledby="ct${i}"><span class="u013-knob" aria-hidden="true"><svg viewBox="0 0 24 24"><path class="u013-x" d="M7.5 7.5l9 9M16.5 7.5l-9 9"/><path class="u013-v" d="M5.5 12.5l4.5 4.5 8.5-9"/></svg></span></button>`);
    const sw = d.querySelector('button'), kn = sw.firstElementChild; let on, keo = null, bo = false, t;
    const dat = (v, dong) => { on = v; sw.classList.toggle('is-on', v); sw.setAttribute('aria-checked', v); if (dong && !it) { sw.classList.add('is-stretch'); clearTimeout(t); t = setTimeout(() => sw.classList.remove('is-stretch'), 170); } };
    dat(!!bat);
    sw.onpointerdown = e => { bo = false; keo = { x: e.clientX, di: false, s: on ? 29 : 3 }; sw.setPointerCapture(e.pointerId); };
    sw.onpointermove = e => { if (!keo) return; const dx = e.clientX - keo.x; if (Math.abs(dx) > 4) keo.di = true; if (!keo.di) return; sw.classList.add('is-drag'); kn.style.left = kep(keo.s + dx, 3, 29) + 'px'; kn.style.width = 26 + Math.min(8, Math.abs(dx) * .25) + 'px'; };
    sw.onpointerup = sw.onpointercancel = () => { if (!keo) return; const k = keo, x = parseFloat(kn.style.left || 0); keo = null; sw.classList.remove('is-drag'); kn.style.left = kn.style.width = ''; if (k.di) { dat(x > 16, true); bo = true; } };
    sw.onclick = () => { if (bo) { bo = false; return; } dat(!on, true); };
    $('#cong').append(d);
  });
  $('#xoaChuyen').onclick = () => hop('Xoá phụ đề đã lưu?', '86 file phụ đề sẽ mất và không lấy lại được. Đây là bản mô phỏng.', () => bao('Đã xoá phụ đề đã lưu'));

  // ---------- #277: đồng hồ đo tốc độ
  $('#doToc').onclick = () => {
    const VALS = [0, 5, 10, 25, 50, 100, 200, 400], CX = 130, CY = 130, R = 100, pt = (f, r) => { const a = (-120 + 240 * f) * Math.PI / 180; return [CX + r * Math.sin(a), CY - r * Math.cos(a)].map(n => +n.toFixed(1)); };
    const cung = `M${pt(0, R)} A${R} ${R} 0 1 1 ${pt(1, R)}`;
    const r = the('div', 'u277 is-idle', `<svg class="u277-sv" viewBox="0 0 260 210" aria-hidden="true"><path d="${cung}" fill="none" stroke="var(--ux-surface-3)" stroke-width="14" stroke-linecap="round"/><path class="pg" d="${cung}" fill="none" stroke="var(--ux-accent)" stroke-width="14" stroke-linecap="round" pathLength="100" stroke-dasharray="100 200" stroke-dashoffset="100" stroke-opacity="0"/>${VALS.map((v, i) => { const p = pt(i / 7, 74); return `<text class="u277-tl" x="${p[0]}" y="${p[1] + 3}">${v}</text>`; }).join('')}<g class="u277-nd"><g class="nr"><path d="M-3.4 0L0-88L3.4 0Z" fill="var(--ux-ink)"/><circle r="9" fill="var(--ux-ink)"/><circle r="4" fill="var(--ux-surface)"/></g></g></svg><div class="u277-ro"><div class="u277-num">0</div><div class="u277-ph">Mbps</div></div><button type="button" class="u277-go">Đo</button><p class="u277-kq" aria-live="polite">Đo thật khi có trong app, ở đây là số ví dụ.</p>`);
    const q = s => r.querySelector(s), frac = v => { for (let i = 0; i < 7; i++) if (v < VALS[i + 1]) return (i + Math.max(0, v - VALS[i]) / (VALS[i + 1] - VALS[i])) / 7; return 1; };
    const lop = n => { r.className = 'u277 is-' + n; };
    q('.u277-go').onclick = () => {
      const D = 148; let f = 0, t = 0, cu = performance.now(); lop('run');
      const dat = v => { f += (frac(v) - f) * .2; q('.nr').setAttribute('transform', `translate(${CX} ${CY}) rotate(${-120 + 240 * f})`); q('.pg').setAttribute('stroke-dashoffset', 100 - f * 100); q('.pg').setAttribute('stroke-opacity', f > .004 ? 1 : 0); };
      const xong = () => { lop('done'); q('.u277-num').textContent = D; q('.u277-go').textContent = 'Đo lại'; q('.u277-kq').textContent = 'Đủ cho phim 4K (số ví dụ).'; };
      if (it) { f = frac(D); dat(D); return xong(); }
      (function b(n) { if (!r.isConnected) return; t += Math.min(.05, (n - cu) / 1000); cu = n; const rung = Math.sin(t * 7.3) * .5 + Math.sin(t * 13.1 + 1) * .3 + Math.sin(t * 29.7 + 2) * .2, v = D * (1 - Math.exp(-t * 1.9)) * (1 + rung * .06); dat(v); q('.u277-num').textContent = Math.round(v); t < 3.8 ? requestAnimationFrame(b) : xong(); })(cu);
    };
    bang.mo('Đo tốc độ', 'Nguồn: PikPak', r);
  };

  // ---------- #061: xem ảnh, chạm hai lần để phóng, vuốt ngang đổi ảnh, vuốt xuống để đóng
  const anh = (() => {
    const v = $('#anhXem'), im = v.querySelector('.u061-img'), nen = $('#anhNen'), cap = v.querySelectorAll('.u061-cap span'); let i = 0, mo = false, z = 1, tx = 0, ty = 0;
    const o = k => $$('.anh button')[k], khung = k => { const a = o(k).getBoundingClientRect(), b = app.getBoundingClientRect(); return { left: a.left - b.left + 'px', top: a.top - b.top + 'px', width: a.width + 'px', height: a.height + 'px', borderRadius: '18px' }; };
    const DAY = () => ({ left: '0px', top: '0px', width: W() + 'px', height: H() + 'px', borderRadius: '0px' });
    const bien = (a, b, f) => { if (it) return f(); v.animate([a, b], { duration: 520, easing: 'cubic-bezier(.2,.8,.2,1)' }).onfinish = f; };
    const ghi = () => { im.innerHTML = veAnh(ANH[i], 'to' + i); cap[0].textContent = ANH[i][0]; cap[1].textContent = `${i + 1} / ${ANH.length}`; };
    const phong = (n, x, y) => { if (n > 1) { tx = kep(x - (x - tx) * n / z, W() - W() * n, 0); ty = kep(y - (y - ty) * n / z, H() - H() * n, 0); } else tx = ty = 0; z = n; im.style.transform = `translate(${tx}px,${ty}px) scale(${z})`; };
    const dong = () => { if (!mo) return; v.classList.remove('ready'); phong(1); v.style.transform = ''; nen.style.opacity = 0; bien(DAY(), khung(i), () => { mo = false; v.classList.remove('on'); nen.classList.remove('on'); nen.style.opacity = ''; o(i)?.classList.remove('away'); o(i)?.focus({ preventScroll: true }); }); };
    const di = d => { o(i).classList.remove('away'); i = (i + d + ANH.length) % ANH.length; o(i).classList.add('away'); phong(1); ghi(); if (!it) im.animate([{ transform: `translateX(${d * 40}px)`, opacity: .2 }, { transform: 'none', opacity: 1 }], { duration: 420, easing: 'cubic-bezier(.2,.8,.2,1)' }); };
    let k = null, cham = 0;
    v.onpointerdown = e => { if (!mo || e.target.closest('button')) return; k = { x: e.clientX, y: e.clientY, tx, ty, m: '' }; v.setPointerCapture(e.pointerId); };
    v.onpointermove = e => {
      if (!k) return; const dx = e.clientX - k.x, dy = e.clientY - k.y;
      if (!k.m && Math.hypot(dx, dy) > 6) k.m = z > 1 ? 'pan' : Math.abs(dy) > Math.abs(dx) ? 'xuong' : 'ngang'; if (!k.m) return; im.classList.add('now');
      if (k.m === 'pan') { tx = kep(k.tx + dx, W() - W() * z, 0); ty = kep(k.ty + dy, H() - H() * z, 0); im.style.transform = `translate(${tx}px,${ty}px) scale(${z})`; }
      else if (k.m === 'xuong') { const d = Math.max(0, dy); v.style.transform = `translateY(${d}px) scale(${1 - d / 1600})`; nen.style.setProperty('--so', Math.max(.2, 1 - d / 300)); }
      else im.style.transform = `translateX(${dx * .5}px)`;
    };
    v.onpointerup = v.onpointercancel = e => {
      if (!k) return; const dx = e.clientX - k.x, dy = e.clientY - k.y, m = k.m; k = null; im.classList.remove('now');
      if (!m) { const n = performance.now(), b = v.getBoundingClientRect(); if (n - cham < 320) { phong(z > 1 ? 1 : 2.2, e.clientX - b.left, e.clientY - b.top); cham = 0; } else cham = n; return; }
      if (m === 'xuong') { nen.style.removeProperty('--so'); if (dy > 110) return dong(); if (!it) v.animate([{ transform: v.style.transform }, { transform: 'none' }], { duration: 400, easing: 'cubic-bezier(.34,1.4,.64,1)' }); v.style.transform = ''; }
      if (m === 'ngang') { im.style.transform = ''; if (Math.abs(dx) > 70) di(dx < 0 ? 1 : -1); }
    };
    v.querySelector('.u061-x').onclick = dong;
    v.addEventListener('keydown', e => { if (e.key === 'Escape') dong(); if (e.key === 'ArrowRight') di(1); if (e.key === 'ArrowLeft') di(-1); });
    return { mo(n) { if (mo) return; mo = true; i = n; ghi(); phong(1); const a = khung(i); v.classList.add('on'); nen.classList.add('on'); o(i).classList.add('away'); bien(a, DAY(), () => { v.classList.add('ready'); v.querySelector('.u061-x').focus({ preventScroll: true }); }); } };
  })();

  // ---------- Trình phát: #347 thu nhỏ ném về góc, #474 nút phát biến hình, #017 thanh tua nghiêng
  const phat = (() => {
    const vid = $('#vid'), ph = $('#phat'), tab = $('#keoRa'), dk = $('#dk'), DAI = 4224; let che = 'tat', ben = 1, goc = [1, 1], P = { x: 0, y: 0, s: 1, vx: 0, vy: 0, vs: 0 }, raf = 0, cuoi = 0, keo = false, choi = false, t = 1930, cuT = 0, ovT = 0, tocDo = 1;
    const cao = () => W() * 9 / 16, tren = () => Math.max(66, (H() - cao() - 330) * .45), PW = 184, tl = () => PW / W(), PH = () => PW * 9 / 16;
    const bo = () => { vid.style.width = W() + 'px'; vid.style.height = cao() + 'px'; dk.style.top = tren() + cao() + 'px'; };
    const dichToi = () => { if (che === 'to') return [0, tren(), 1]; const y = goc[1] ? H() - 100 - PH() : 14; if (che === 'giau') return [ben < 0 ? -PW + 28 : W() - 28, y, tl()]; return [goc[0] ? W() - 14 - PW : 14, y, tl()]; };
    function ve() {
      vid.style.transform = `translate(${P.x}px,${P.y}px) scale(${P.s})`; const k = kep((1 - P.s) / (1 - tl()), 0, 1); vid.style.setProperty('--r', k * 40 + 'px'); vid.style.setProperty('--sh', k * .5);
      const d = dichToi(); tab.classList.toggle('on', che === 'giau' && !keo); tab.style.left = (ben < 0 ? 0 : W() - 28) + 'px'; tab.style.top = d[1] + (PH() - 60) / 2 + 'px'; tab.style.borderRadius = ben < 0 ? '0 14px 14px 0' : '14px 0 0 14px'; tab.textContent = ben < 0 ? '›' : '‹';
    }
    function buoc(n) {
      raf = 0; if (che === 'tat') return; const dt = Math.min(.03, Math.max(0, (n - cuoi) / 1000)); cuoi = n;
      if (!keo) { const d = dichToi(); P.vx += (240 * (d[0] - P.x) - 25 * P.vx) * dt; P.vy += (240 * (d[1] - P.y) - 25 * P.vy) * dt; P.vs += (300 * (d[2] - P.s) - 30 * P.vs) * dt; P.x += P.vx * dt; P.y += P.vy * dt; P.s += P.vs * dt; if (Math.abs(d[0] - P.x) + Math.abs(d[1] - P.y) < .3 && Math.abs(P.vx) + Math.abs(P.vy) < 4 && Math.abs(d[2] - P.s) < .001) { [P.x, P.y, P.s] = d; P.vx = P.vy = P.vs = 0; return ve(); } }
      ve(); raf = requestAnimationFrame(buoc);
    }
    const chay = () => { if (it) { [P.x, P.y, P.s] = dichToi(); return ve(); } if (!raf) { cuoi = performance.now(); raf = requestAnimationFrame(buoc); } };
    const sangChe = m => { che = m; ph.classList.toggle('on', m === 'to'); vid.classList.remove('is-ov'); $('#pd').hidden = m !== 'to'; vid.style.zIndex = m === 'to' ? 21 : 9; tab.style.zIndex = 10; chay(); };
    const gio = s => { s = Math.round(s); const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60; return (h ? h + ':' + String(m).padStart(2, '0') : m) + ':' + String(s % 60).padStart(2, '0'); };
    const tua = $('#tua'), num = tua.querySelector('.u017-thumb'), bub = tua.querySelector('.u017-bub');
    const veGio = () => { tua.style.setProperty('--v', t / DAI); $('#g1').textContent = gio(t); $('#g2').textContent = '-' + gio(DAI - t); bub.firstElementChild.textContent = gio(t); num.setAttribute('aria-valuenow', Math.round(t)); num.setAttribute('aria-valuetext', gio(t)); };
    const datChoi = v => { choi = v; [$('#choi'), $('#ovChoi')].forEach(b => { b.classList.toggle('is-play', v); b.setAttribute('aria-label', v ? 'Tạm dừng' : 'Phát'); }); vid.classList.toggle('dung', !v); };
    setInterval(() => { if (choi && che !== 'tat' && !tua.classList.contains('is-keo')) { t = Math.min(DAI, t + tocDo * .25); veGio(); } }, 250);
    const nhay = d => { t = kep(t + d, 0, DAI); veGio(); };
    $('#choi').onclick = () => datChoi(!choi); $('#lui').onclick = () => nhay(-10); $('#toi').onclick = () => nhay(10);
    // #017
    let lx = 0, lt = 0, yen; const nghieng = g => { if (it) return; bub.style.setProperty('--tilt', kep(g, -22, 22) + 'deg'); clearTimeout(yen); yen = setTimeout(() => bub.style.setProperty('--tilt', '0deg'), 90); };
    const theoX = x => { const r = tua.getBoundingClientRect(); t = kep((x - r.left) / r.width, 0, 1) * DAI; veGio(); };
    tua.onpointerdown = e => { tua.setPointerCapture(e.pointerId); tua.classList.add('is-keo'); lx = e.clientX; lt = performance.now(); theoX(lx); };
    tua.onpointermove = e => { if (!tua.classList.contains('is-keo')) return; const n = performance.now(); nghieng(-(e.clientX - lx) / Math.max(8, n - lt) * 14); lx = e.clientX; lt = n; theoX(lx); };
    tua.onpointerup = tua.onpointercancel = () => tua.classList.remove('is-keo');
    num.onkeydown = e => { const d = { ArrowRight: 10, ArrowLeft: -10, PageUp: 60, PageDown: -60 }[e.key]; if (d) { e.preventDefault(); nhay(d); } };
    // vuốt trên hình: sáng, tiếng; khi nhỏ thì kéo, ném
    const muc = $('#muc'), M = { sang: .8, tieng: .6 }; let k = null, ls = [], tat;
    const hienMuc = (ten, v) => { M[ten] = v; muc.style.setProperty('--m', v); muc.querySelector('b').textContent = Math.round(v * 100) + '%'; muc.querySelector('path').setAttribute('d', ten === 'sang' ? 'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5L19 19M19 5l-1.5 1.5M6.5 17.5L5 19' : 'M4 10v4h4l5 4V6L8 10zM17 9c1.5 2 1.5 4 0 6'); muc.classList.add('on'); clearTimeout(tat); tat = setTimeout(() => muc.classList.remove('on'), 900); if (ten === 'sang') vid.style.setProperty('--sang', .3 + v * .9); };
    vid.onpointerdown = e => { if (e.target.closest('button')) return; const r = vid.getBoundingClientRect(); k = { x: e.clientX, y: e.clientY, ox: P.x, oy: P.y, di: false, ten: e.clientX - r.left < r.width / 2 ? 'sang' : 'tieng' }; k.m = M[k.ten]; if (che !== 'to') { keo = true; ls = [[performance.now(), P.x, P.y]]; } try { vid.setPointerCapture(e.pointerId); } catch {} };
    vid.onpointermove = e => {
      if (!k) return; const dx = e.clientX - k.x, dy = e.clientY - k.y; if (Math.hypot(dx, dy) > 5) k.di = true; if (!k.di) return;
      if (che === 'to') return hienMuc(k.ten, kep(k.m - dy / 180, 0, 1));
      P.x = kep(k.ox + dx, -PW + 10, W() - 10); P.y = kep(k.oy + dy, 4, H() - PH() - 4); ls.push([performance.now(), P.x, P.y]); if (ls.length > 6) ls.shift(); ve();
    };
    vid.onpointerup = vid.onpointercancel = () => {
      if (!k) return; const di = k.di; k = null; if (che === 'to') { if (!di) datChoi(!choi); return; } keo = false;
      if (!di) { if (che === 'giau') return tab.click(); vid.classList.toggle('is-ov'); clearTimeout(ovT); ovT = setTimeout(() => vid.classList.remove('is-ov'), 2800); return chay(); }
      const a = ls[0], b = ls.at(-1), dt = (b[0] - a[0]) / 1000; P.vx = dt > .005 ? (b[1] - a[1]) / dt : 0; P.vy = dt > .005 ? (b[2] - a[2]) / dt : 0;
      const cx = P.x + P.vx * .18 + PW / 2, cy = P.y + P.vy * .18 + PH() / 2; goc = [cx < W() / 2 ? 0 : 1, cy < H() / 2 ? 0 : 1];
      if (cx < 24 || cx > W() - 24) { ben = cx < W() / 2 ? -1 : 1; sangChe('giau'); } else sangChe('nho');
    };
    vid.onkeydown = e => { if (e.target !== vid || che === 'to') return; const m = { ArrowLeft: [0, goc[1]], ArrowRight: [1, goc[1]], ArrowUp: [goc[0], 0], ArrowDown: [goc[0], 1] }[e.key]; if (m) { e.preventDefault(); goc = m; sangChe('nho'); } if (e.key === 'Enter') sangChe('to'); };
    tab.onclick = () => { goc = [ben < 0 ? 0 : 1, goc[1]]; sangChe('nho'); };
    $('#nho').onclick = () => { goc = [1, 1]; sangChe('nho'); };
    $('#ovTo').onclick = () => sangChe('to'); $('#ovChoi').onclick = () => { datChoi(!choi); clearTimeout(ovT); ovT = setTimeout(() => vid.classList.remove('is-ov'), 2800); };
    $('#ovTat').onclick = () => { che = 'tat'; vid.hidden = true; datChoi(false); tab.classList.remove('on'); };
    const chonMot = (ds, dang, lam) => ds.map((chu, i) => { const b = the('button', 'lenh', `<span></span><em>${TICK}</em>`); b.type = 'button'; b.setAttribute('role', 'radio'); b.setAttribute('aria-checked', i === dang()); b.firstElementChild.textContent = chu; const em = b.querySelector('em'), hop = em.firstElementChild; em.replaceWith(hop); hop.style.marginLeft = 'auto'; b.onclick = () => { [...b.parentNode.children].forEach(x => x.setAttribute('aria-checked', x === b)); lam(i); setTimeout(bang.dong, it ? 0 : 420); }; return b; });
    const TD = [.75, 1, 1.25, 1.5, 2]; $('#tocdo').onclick = () => bang.mo('Tốc độ', '', chonMot(TD.map(v => String(v).replace('.', ',') + 'x'), () => TD.indexOf(tocDo), i => { tocDo = TD[i]; $('#tocdo').textContent = 'Tốc độ ' + String(tocDo).replace('.', ',') + 'x'; }));
    let pd = 0; $('#phude').onclick = () => bang.mo('Phụ đề', 'Chọn một bản', chonMot(['PikPak nghe và dịch', 'SubtitleCat, tiếng Nhật', 'Phụ đề trong phim', 'Tắt phụ đề'], () => pd, i => { pd = i; $('#pd').style.visibility = i === 3 ? 'hidden' : ''; $('.phim').style.visibility = i === 0 ? '' : 'hidden'; }));
    $('#tapke').onclick = () => { const e = $('#tenPhim'), cu = e.textContent, ct = t; e.textContent = 'Phim mẫu, tập 4'; t = 0; veGio(); bao('Đã sang tập kế', () => { e.textContent = cu; t = ct; veGio(); }, 'Đã quay lại tập trước'); };
    new ResizeObserver(() => { bo(); if (che !== 'tat') { [P.x, P.y, P.s] = dichToi(); ve(); } }).observe(app);
    bo(); veGio(); datChoi(false);
    return { mo(ten, tu) {
      $('#tenPhim').textContent = ten; vid.hidden = false; bo();
      if (che === 'tat' && tu?.isConnected) { const a = tu.getBoundingClientRect(), b = app.getBoundingClientRect(); P = { x: a.left - b.left, y: a.top - b.top, s: Math.max(.2, a.width / W()), vx: 0, vy: 0, vs: 0 }; }
      datChoi(true); sangChe('to'); $('#nho').focus({ preventScroll: true });
    }, dong() { if (che !== 'tat') { goc = [1, 1]; sangChe('nho'); } } };
  })();

  // ---------- Bảng chọn 8 nhóm
  {
    const N = [['Công tắc, dấu chọn', 'Kéo hoặc bấm, nút giãn ra như cao su', () => { sang(3); nhay2('#cong'); }], ['Thanh chọn trượt', 'Đổi nguồn phim, từng dòng trượt vào', () => { sang(0); m0.scrollTop = 0; nhay2('#nguon'); }], ['Thẻ báo có Hoàn tác', 'Vuốt ngang để bỏ', () => { sang(0); bao('Đã đánh dấu đã xem', () => {}); }], ['Menu và hộp xoá', 'Nút Thêm, nút ba chấm, thùng rác', () => { sang(0); m0.scrollTop = 0; bangPhim(KHO[nguon].find(p => p.loai === 'phim') || KHO[nguon][0]); }], ['Danh sách, về đầu trang', 'Cuộn xuống sẽ hiện nút tên lửa', () => { if (nguon) $('#nguon [role=tab]').click(); sang(0); m0.scrollTo({ top: 420, behavior: it ? 'auto' : 'smooth' }); }], ['Trình phát, thu nhỏ', 'Thu nhỏ rồi kéo, ném về góc', () => phat.mo('Phim mẫu, tập 3')], ['Xem ảnh, đồng hồ tốc độ', 'Ảnh ở Trên máy, đồng hồ ở Cài đặt', () => { sang(0); m0.scrollTop = 0; if (nguon !== 3) $$('#nguon [role=tab]')[3].click(); setTimeout(() => nhay2('.anh'), 700); }], ['Kính mờ', 'Thanh dưới, thấy danh sách mờ phía sau', () => { sang(0); nhay2('#duoi'); }]];
    const nhay2 = s => { const e = $(s); if (!e) return; e.classList.remove('nhay'); void e.offsetWidth; e.classList.add('nhay'); e.style.borderRadius ||= getComputedStyle(e).borderRadius; setTimeout(() => e.classList.remove('nhay'), 2100); };
    let co; try { co = new Set(JSON.parse(nho.doc('chon8') || '[1,2,3,6,8]')); } catch { co = new Set([1, 2, 3, 6, 8]); }
    const p8 = $('#chon8'), noiMau = { toi: 'Tối', kem: 'Kem', tim: 'Tím cũ' };
    N.forEach(([ten, phu, thu], i) => {
      const e = the('div', 'mucchon', `<button class="tick" type="button" aria-pressed="${co.has(i + 1)}">${TICK}</button><button class="di" type="button"><b></b><small></small></button><button class="xem" type="button">Thử</button>`);
      e.querySelector('b').textContent = `${i + 1}. ${ten}`; e.querySelector('small').textContent = phu; const tk = e.querySelector('.tick'); tk.setAttribute('aria-label', 'Chọn nhóm ' + (i + 1)); e.querySelector('.xem').setAttribute('aria-label', 'Thử ' + ten);
      const doi = () => { co.has(i + 1) ? co.delete(i + 1) : co.add(i + 1); tk.setAttribute('aria-pressed', co.has(i + 1)); nho.ghi('chon8', JSON.stringify([...co])); };
      tk.onclick = doi; e.querySelector('.di').onclick = doi;
      e.querySelector('.xem').onclick = () => { const hep = p8.classList.contains('on'); p8.classList.remove('on'); bang.dong(); if (i !== 5) phat.dong(); setTimeout(thu, hep ? 350 : 0); };
      $('#ds8').append(e);
    });
    $('#moNhom').onclick = () => { p8.classList.add('on'); p8.querySelector('.tick').focus({ preventScroll: true }); };
    $('#dong8').onclick = () => { p8.classList.remove('on'); $('#moNhom').focus(); };
    addEventListener('keydown', e => { if (e.key === 'Escape') p8.classList.remove('on'); });
    document.addEventListener('pointerdown', e => { if (p8.classList.contains('on') && !p8.contains(e.target)) p8.classList.remove('on'); });
    $('#chep').onclick = async () => { const s = `Lucian: ${[...co].sort().join(', ') || 'không chọn nhóm nào'}. Màu: ${noiMau[document.body.dataset.mau]}.`; try { await navigator.clipboard.writeText(s); $('#chepRa').textContent = 'Đã chép: ' + s; } catch { $('#chepRa').textContent = 'Anh gửi em dòng này: ' + s; } };
  }
}
