#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/module-cache"
swift build -c release --disable-sandbox
BIN_DIR=$(swift build -c release --show-bin-path --disable-sandbox)
APP="$PWD/dist/EyeRest.app"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN_DIR/EyeRest" "$APP/Contents/MacOS/EyeRest"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
echo "Built: $APP"
