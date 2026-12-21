#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="build/HexLeaf.app"
mkdir -p "$app/Contents/MacOS" build/cache
cp Info.plist "$app/Contents/"
export CLANG_MODULE_CACHE_PATH="$PWD/build/cache"
for arch in arm64 x86_64; do
  xcrun swiftc -swift-version 5 -Osize -target "$arch-apple-macos13.0" Sources/*.swift -o "build/$arch"
done
lipo -create build/arm64 build/x86_64 -output "$app/Contents/MacOS/HexLeaf"
mkdir -p build/App.iconset "$app/Contents/Resources"
xcrun swift Tools/icon.swift
iconutil -c icns build/App.iconset -o "$app/Contents/Resources/App.icns"
codesign --force --options runtime --entitlements HexLeaf.entitlements --sign - "$app"
codesign --verify --strict "$app"
pkgbuild --component "$app" --install-location /Applications --identifier org.hexleaf.localeditor --version 0.8.0 build/HexLeaf.pkg
ditto -c -k --keepParent "$app" build/HexLeaf.zip
