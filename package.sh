#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bash build.sh
zip=build/Yuantiao-macos.zip
ditto -c -k --norsrc --keepParent build/远眺.app "$zip"
swiftc -module-cache-path "$PWD/build/ModuleCache" Sources/Release.swift Tools/Sign.swift -o build/sign
build/sign "$zip"
echo "请将 $zip 和 $zip.sig 一同发布到 v$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
