#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
export CLANG_MODULE_CACHE_PATH="$PWD/.build/clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/swift-cache"
swift build -c release -debug-info-format none --disable-sandbox --cache-path .build/cache --config-path .build/config --security-path .build/security
APP="$PWD/dist/Fast Reminder.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/RemindMeFaster "$APP/Contents/MacOS/RemindMeFaster"
cp Resources/Info.plist "$APP/Contents/Info.plist"
xattr -d com.apple.FinderInfo "$APP" 2>/dev/null || true
# Stable local designated requirement preserves the app identity between local builds.
codesign --force --sign - --identifier local.jacob.remindmefaster \
  --requirements '=designated => identifier "local.jacob.remindmefaster"' "$APP"
codesign --verify --strict "$APP"
print "App prête : $APP"
