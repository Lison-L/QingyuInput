#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
RIME_ICE_DIR="${1:-${RIME_ICE_DIR:-}}"
BUILD="$ROOT/build"
BREW_PREFIX="${HOMEBREW_PREFIX:-/opt/homebrew}"
RIME_PREFIX="$BREW_PREFIX/opt/librime"
APP="$BUILD/QingyuInput.app"

mkdir -p "$BUILD/module-cache" "$BUILD/tmp"
clang -O2 -fPIC -I"$RIME_PREFIX/include" -I"$ROOT/Sources" \
  -c "$ROOT/Sources/RimeBridge.c" -o "$BUILD/RimeBridge.o"

TMPDIR="$BUILD/tmp" swiftc -O -whole-module-optimization -swift-version 5 \
  -module-cache-path "$BUILD/module-cache" -module-name QingyuInput \
  -import-objc-header "$ROOT/Sources/Bridging.h" -Xcc -I"$ROOT/Sources" \
  "$ROOT/Sources/main.swift" "$ROOT/Sources/QingyuCore.swift" "$ROOT/Sources/Reranker.swift" \
  "$ROOT/Sources/CandidatePanel.swift" "$ROOT/Sources/InputController.swift" "$BUILD/RimeBridge.o" \
  -L"$RIME_PREFIX/lib" -lrime -Xlinker -rpath -Xlinker "$RIME_PREFIX/lib" \
  -framework AppKit -framework InputMethodKit -framework Carbon -o "$BUILD/QingyuInput"

# The source repository keeps the icon reproducible as generator code instead
# of committing a binary blob. The generated TIFF carries 1024 DPI metadata.
ICON="$BUILD/QingyuInk.tiff"
swiftc -O -module-cache-path "$BUILD/module-cache" "$ROOT/Tools/make_icon.swift" \
  -framework AppKit -o "$BUILD/make_icon"
"$BUILD/make_icon" "$ICON"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/rime" "$APP/Contents/Resources/zh-Hans.lproj" "$APP/Contents/Resources/en.lproj"
cp "$BUILD/QingyuInput" "$APP/Contents/MacOS/QingyuInput"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ICON" "$APP/Contents/Resources/QingyuInk.tiff"
cp "$ROOT/Resources/zh-Hans.lproj/InfoPlist.strings" "$APP/Contents/Resources/zh-Hans.lproj/InfoPlist.strings"
cp "$ROOT/Resources/en.lproj/InfoPlist.strings" "$APP/Contents/Resources/en.lproj/InfoPlist.strings"
cp "$ROOT/LICENSE" "$APP/Contents/Resources/LICENSE"
printf 'APPL????' > "$APP/Contents/PkgInfo"

if [[ -n "$RIME_ICE_DIR" && -d "$RIME_ICE_DIR" ]]; then
  rsync -a --exclude '.git' --exclude '.gitignore' --exclude '.github' --exclude 'others' --exclude 'build' \
    --exclude 'README.md' --exclude 'AGENTS.md' --exclude 'recipe.*' --exclude 'squirrel.yaml' --exclude 'weasel.yaml' \
    --exclude 'radical_pinyin.schema.yaml' --exclude 'double_pinyin*.yaml' --exclude 'double_pinyin*.dict.yaml' \
    "$RIME_ICE_DIR/" "$APP/Contents/Resources/rime/"
else
  echo "note: RIME_ICE_DIR was not supplied; app built without the rime-ice Resources payload" >&2
fi

codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
echo "Built $APP"

