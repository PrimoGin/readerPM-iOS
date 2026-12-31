#!/bin/bash
# tools/kiem-ipa.sh <số bản> ["chuỗi mới cần có" ...]: tải bản đã phát hành và kiểm. Chuỗi ngắn (dưới 16 byte) Swift không để nguyên trong file, đừng dùng để kiểm.
. "$(dirname "$0")/chung.sh"; set -e
ban=$1; shift; d=$(mktemp -d); cd "$d"
gh api "repos/$REPO/releases/tags/ban-$ban" -q '.published_at+" "+.target_commitish+"\n"+.body'
curl -fsSL -o a.ipa "https://github.com/$REPO/releases/download/ban-$ban/readerPM-ban$ban.ipa"; echo "$(stat -c %s a.ipa) byte"; unzip -q a.ipa
python3 -I - "$ban" "$@" <<'P'
import glob, os, plistlib, sys
app = glob.glob("Payload/*.app")[0]; info = plistlib.load(open(app + "/Info.plist", "rb")); code = open(f"{app}/{info['CFBundleExecutable']}", "rb").read()
libs = os.listdir(app + "/Frameworks"); ok = info["CFBundleVersion"] == sys.argv[1]
print("số bản", info["CFBundleVersion"], "đúng" if ok else "SAI", "|", info["DTSDKName"], "| tối thiểu iOS", info["MinimumOSVersion"], "|", len(libs), "thư viện")
for need in ("MobileVLCKit", "AMSMB2", "Python", "TDLibFramework", "SherpaOnnxC", "onnxruntime"):
    if need + ".framework" not in libs: ok = False; print("THIẾU thư viện", need)
if b"--selftest" in code: ok = False; print("LẪN bài thử vào bản phát hành")
for text in sys.argv[2:]:
    has = text.encode() in code; ok &= has; print("có:" if has else "THIẾU:", text)
sys.exit(not ok)
P
rm -rf "$d"
