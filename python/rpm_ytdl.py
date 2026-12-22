"""Cầu nối giữa app và yt-dlp: đọc một trang, trả về các link xem và tải được. Không tự tải phim, không cần ffmpeg."""
import io
import json
import os
import shutil
import sys

WEB = ('http', 'https')
HLS = ('m3u8', 'm3u8_native')


class Log:
    def __init__(self):
        self.errors = []

    def debug(self, text): pass
    def info(self, text): pass
    def warning(self, text): pass
    def error(self, text): self.errors.append(str(text))


def has(value):
    return value not in (None, 'none')


def usable(f):
    return f.get('url') and not f.get('has_drm') and f.get('protocol') in WEB + HLS


def number(value):
    return int(value) if isinstance(value, (int, float)) else 0


def choice(f, audio=None):
    size = number(f.get('filesize') or f.get('filesize_approx'))
    if audio:
        size += number(audio.get('filesize') or audio.get('filesize_approx'))
    height = number(f.get('height'))
    label = f'{height}p' if height else (f.get('format_note') or 'Video')
    codec = str(f.get('vcodec') or '')
    if codec.startswith(('hev', 'hvc')):
        label += ' · HEVC'
    return {
        'label': str(label), 'height': height, 'size': size, 'url': f['url'],
        'audio': audio['url'] if audio else '', 'headers': f.get('http_headers') or {},
    }


def describe(info):
    formats = [f for f in (info.get('formats') or [info]) if usable(f)]
    files = [f for f in formats if f['protocol'] in WEB]
    # vcodec, acodec không ghi thì coi là đủ hình lẫn tiếng.
    whole = [f for f in files if f.get('vcodec') != 'none' and f.get('acodec') != 'none']
    # Hình và tiếng riêng: chỉ nhận loại ghép được bằng bộ của Apple.
    pictures = [f for f in files if f.get('vcodec') != 'none' and f.get('acodec') == 'none' and f.get('ext') == 'mp4'
                and str(f.get('vcodec')).startswith(('avc', 'hev', 'hvc'))]
    sounds = [f for f in files if f.get('vcodec') == 'none' and has(f.get('acodec')) and f.get('ext') in ('m4a', 'mp4')]
    sound = max(sounds, key=lambda f: f.get('abr') or f.get('tbr') or 0, default=None)

    best = {}
    for f in whole:
        key = number(f.get('height'))
        if key not in best or (f.get('ext') == 'mp4', f.get('tbr') or 0) > best[key][0]:
            best[key] = ((f.get('ext') == 'mp4', f.get('tbr') or 0), choice(f))
    if sound:
        for f in sorted(pictures, key=lambda f: f.get('tbr') or 0):
            key = number(f.get('height'))
            if key not in best or best[key][1]['audio']:
                best[key] = ((), choice(f, sound))
    choices = [c for _, c in best.values()]
    choices.sort(key=lambda c: -c['height'])

    lists = []
    for f in formats:
        if f['protocol'] in HLS:
            url = f.get('manifest_url') or f['url']
            if url not in [x['url'] for x in lists]:
                lists.append({'url': url, 'headers': f.get('http_headers') or {}})
    return {
        'title': str(info.get('title') or ''), 'seconds': number(info.get('duration')),
        'live': bool(info.get('is_live')), 'choices': choices[:8], 'lists': lists[:3],
        'locked': not formats and any(f.get('has_drm') for f in info.get('formats') or []),
    }


def extract(ask):
    import yt_dlp
    log = Log()
    options = {
        'quiet': True, 'no_warnings': True, 'skip_download': True, 'logger': log, 'noplaylist': True, 'playlist_items': '1-5',
        'socket_timeout': 20, 'cachedir': ask['cache'], 'check_formats': False, 'color': 'never',
        'format': 'all', 'ignore_no_formats_error': True, 'allow_unplayable_formats': True,
    }
    if ask.get('cookies'):
        options['cookiefile'] = io.StringIO(ask['cookies'])
    # Chỉ HTTPS đi qua đường riêng của app; để trống thì nối thẳng.
    for name in ('https_proxy', 'HTTPS_PROXY'):
        os.environ.pop(name, None)
    if ask.get('proxy'):
        os.environ['https_proxy'] = ask['proxy']
    if ask.get('referer'):
        options['http_headers'] = {'Referer': ask['referer']}
    try:
        with yt_dlp.YoutubeDL(options) as ydl:
            info = ydl.extract_info(ask['url'], download=False)
            info = ydl.sanitize_info(info)
    except yt_dlp.utils.DownloadError as e:
        text = str(e.exc_info[1]) if e.exc_info and e.exc_info[1] else str(e)
        return {'error': text.split('; please report')[0][:300]}
    entries = info.get('entries') if info.get('_type') == 'playlist' else [info]
    films = [describe(e) for e in entries or [] if e]
    return {'films': [f for f in films if f['choices'] or f['lists'] or f['locked']]}


def version(_):
    from yt_dlp.version import __version__
    return {'version': __version__}


def update(ask):
    """Tải yt-dlp mới từ PyPI, kiểm mã băm, đặt vào `ask['home']`. Mở lại app mới dùng bản mới."""
    import hashlib
    import ssl
    import urllib.request
    import zipfile

    import certifi
    from yt_dlp.version import __version__
    context = ssl.create_default_context(cafile=certifi.where())

    def get(url):
        with urllib.request.urlopen(url, timeout=60, context=context) as r:
            return r.read()

    about = json.loads(get('https://pypi.org/pypi/yt-dlp/json'))
    newest = about['info']['version']

    def order(v):
        return [int(x) for x in v.split('.') if x.isdigit()]

    if order(newest) <= order(__version__):
        return {'version': __version__, 'changed': False}
    wheel = next(u for u in about['urls'] if u['packagetype'] == 'bdist_wheel')
    data = get(wheel['url'])
    if hashlib.sha256(data).hexdigest() != wheel['digests']['sha256']:
        return {'error': 'File tải về không khớp mã kiểm tra.'}
    home = ask['home']
    fresh = home + '.new'
    shutil.rmtree(fresh, ignore_errors=True)
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        z.extractall(fresh, [n for n in z.namelist() if n.startswith('yt_dlp/')])
    shutil.rmtree(home, ignore_errors=True)
    os.replace(fresh, home)
    return {'version': newest, 'changed': True}


ACTIONS = {'extract': extract, 'version': version, 'update': update}


def run(text):
    try:
        ask = json.loads(text)
        return json.dumps(ACTIONS[ask['do']](ask))
    except Exception as e:  # app chỉ nhận chữ, không nhận lỗi Python
        return json.dumps({'error': f'{type(e).__name__}: {e}'[:300]})
