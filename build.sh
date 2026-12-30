#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="$PWD/build/远眺.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp Resources/Horizon.icns "$app/Contents/Resources/"
swiftc -O -module-cache-path "$PWD/build/ModuleCache" Sources/Gaze.swift -o "$app/Contents/MacOS/Gaze"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "构建完成：$app"
