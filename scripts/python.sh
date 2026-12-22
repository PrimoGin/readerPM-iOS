#!/bin/bash
# Chuẩn bị Python và yt-dlp cho app, chạy trước xcodegen. Kết quả nằm ở Vendor/ (không đưa vào git).
# Đổi phiên bản: sửa bốn dòng dưới, tính lại mã băm, rồi chạy bài thử (thu.yml).
set -euo pipefail
PYTHON_URL=https://github.com/beeware/Python-Apple-support/releases/download/3.13-b20/Python-3.13-iOS-support.b20.tar.gz
PYTHON_SHA=817b564fc4cc89be39ae1b165c8e1840efcbbfa3dfdd4e66dc2937319ce229a5
YTDLP=2026.12.12
CERTIFI=2026.11.20
PY=${PY:-python3.13} # phải là 3.13: file .pyc chỉ chạy đúng phiên bản

cd "$(dirname "$0")/.."
rm -rf Vendor && mkdir -p Vendor/tmp && cd Vendor
curl -fsSL --retry 3 "$PYTHON_URL" -o tmp/py.tgz
echo "$PYTHON_SHA  tmp/py.tgz" | shasum -a 256 -c - >/dev/null
tar xzf tmp/py.tgz Python.xcframework

cp -R Python.xcframework/lib/python3.13 stdlib
cd stdlib
rm -rf test idlelib tkinter turtledemo ensurepip pydoc_data lib2to3 venv sqlite3 curses dbm unittest/test site-packages lib-dynload \
  config-* turtle.py pydoc.py doctest.py pdb.py antigravity.py this.py __phello__ _pyrepl
find . -name __pycache__ -type d -prune -exec rm -rf {} +
cd ..

# yt-dlp lấy từ mã nguồn để tạo được danh sách trang rút gọn (mở lần đầu nhanh hơn nhiều)
git clone -q --depth 1 -b "$YTDLP" https://github.com/yt-dlp/yt-dlp.git tmp/yt-dlp
(cd tmp/yt-dlp && "$PY" devscripts/make_lazy_extractors.py >/dev/null)
"$PY" -m pip download -q --no-deps -d tmp "certifi==$CERTIFI"
mkdir site && cp -R tmp/yt-dlp/yt_dlp site/ && unzip -qo tmp/certifi-*.whl 'certifi/*' -d site
rm -rf site/yt_dlp/__pyinstaller
find site -name __pycache__ -type d -prune -exec rm -rf {} +

# chỉ giữ bản đã dịch sẵn: nhẹ hơn, khỏi dịch lại trên iPhone
"$PY" -m compileall -q -b stdlib site
find stdlib site -name '*.py' -delete
rm -rf tmp
du -sh stdlib site
