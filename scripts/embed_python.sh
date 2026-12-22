#!/bin/bash
# Bước cuối khi Xcode dựng app: chép Python vào gói. iOS chỉ cho nạp thư viện nhị phân nằm trong Frameworks,
# nên mỗi module .so thành một framework, chỗ cũ để file .fwork chỉ đường (cách của CPython 3.13).
set -euo pipefail
cd "$PROJECT_DIR"
APP="$CODESIGNING_FOLDER_PATH"
case "$EFFECTIVE_PLATFORM_NAME" in
  -iphoneos) SLICE=ios-arm64 ;;
  -iphonesimulator) SLICE=ios-arm64_x86_64-simulator ;;
  *) echo "error: chưa hỗ trợ $EFFECTIVE_PLATFORM_NAME"; exit 1 ;;
esac
LIB="$APP/python/lib/python3.13"
rm -rf "$APP/python" && mkdir -p "$APP/python/lib" "$APP/Frameworks"
cp -R Vendor/stdlib "$LIB" && cp -R Vendor/site "$APP/python/site" && cp python/rpm_ytdl.py "$APP/python/site/"
mkdir -p "$LIB/lib-dynload"
for so in "Vendor/Python.xcframework/$SLICE/lib-${ARCHS%% *}/python3.13/lib-dynload/"*.so; do
  file=$(basename "$so" .so); name=${file%%.*}
  case "$name" in _test*|_xx*|xx*|_ctypes_test|_sqlite3|_dbm|_lsprof|_interp*) continue ;; esac
  box="$APP/Frameworks/$name.framework"
  rm -rf "$box" && mkdir -p "$box"
  cp "$so" "$box/$name"
  cp Vendor/Python.xcframework/build/iOS-dylib-Info-template.plist "$box/Info.plist"
  plutil -replace CFBundleExecutable -string "$name" "$box/Info.plist"
  plutil -replace CFBundlePackageType -string FMWK "$box/Info.plist"
  plutil -replace CFBundleIdentifier -string "$PRODUCT_BUNDLE_IDENTIFIER.py.$(echo "$name" | tr '_' '-')" "$box/Info.plist"
  echo "Frameworks/$name.framework/$name" > "$LIB/lib-dynload/$file.fwork"
  echo "python/lib/python3.13/lib-dynload/$file.fwork" > "$box/$name.origin"
done
echo "đã chép Python: $(ls "$APP/Frameworks" | wc -l) thư viện"
