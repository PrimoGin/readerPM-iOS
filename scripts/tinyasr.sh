#!/bin/bash
# Dựng Vendor/TinyAsr.xcframework: TinyASR của Telegram (github.com/dkaraush/tinyasr, Apache-2.0), ghim đúng commit bản Android dùng.
# Chạy sau scripts/python.sh (file đó xoá cả Vendor). Đã dựng rồi thì lấy lại từ ~/tiny-out.
set -euo pipefail
C=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
cd "$(dirname "$0")/.."
OUT="$HOME/tiny-out"
if [ ! -d "$OUT/TinyAsr.xcframework" ]; then
  SRC=$(mktemp -d)
  git clone -q --filter=blob:none --no-checkout https://github.com/dkaraush/tinyasr "$SRC"
  git -C "$SRC" sparse-checkout set --no-cone '/src/' '/include/' '/Cargo.toml' '/LICENSE' '/README.md'
  git -C "$SRC" checkout -q "$C"
  # App đã cắt câu bằng bộ dò giọng của mình. Bộ dò của TinyASR bỏ mất câu ngắn khi có tạp âm (đo ở bản Android:
  # ồn 5 dB sai 15,5% còn 6,9%), nên cho nó coi mọi chỗ đều là lời nói.
  python3 - "$SRC/src/model.rs" <<'P'
import sys
p = sys.argv[1]; s = open(p).read()
for a, b in (('parse_prob("vad_on")?.unwrap_or(0.5)', 'parse_prob("vad_on")?.unwrap_or(0.0)'), ('vad_on * 0.7 } else { 0.35 }', 'vad_on * 0.7 } else { 0.0 }')):
    assert s.count(a) == 1, a
    s = s.replace(a, b)
open(p, 'w').write(s)
P
  T="aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios"
  export IPHONEOS_DEPLOYMENT_TARGET=17.0
  rustc --version
  rustup target add $T
  for t in $T; do (cd "$SRC" && cargo build -q --release --features c-api --target "$t"); done
  L="$SRC/target"
  mkdir -p "$L/sim" "$OUT"
  lipo -create "$L/aarch64-apple-ios-sim/release/libtinyasr.a" "$L/x86_64-apple-ios/release/libtinyasr.a" -output "$L/sim/libtinyasr.a"
  xcodebuild -create-xcframework -library "$L/aarch64-apple-ios/release/libtinyasr.a" -headers "$SRC/include" \
    -library "$L/sim/libtinyasr.a" -headers "$SRC/include" -output "$OUT/TinyAsr.xcframework"
fi
mkdir -p Vendor && cp -R "$OUT/TinyAsr.xcframework" Vendor/
du -sh Vendor/TinyAsr.xcframework/*
