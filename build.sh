#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="$PWD/build/远眺.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp Resources/Horizon.icns "$app/Contents/Resources/"
for arch in arm64 x86_64; do
    swiftc -O -target "$arch-apple-macosx14.0" -module-cache-path "$PWD/build/ModuleCache" Sources/*.swift -o "build/Gaze-$arch"
done
lipo -create build/Gaze-arm64 build/Gaze-x86_64 -output "$app/Contents/MacOS/Gaze"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "构建完成：$app"
