#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=build/ParrisScan.app
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
mkdir -p build/AppIcon.iconset
swift tools/Icon.swift build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
clang -fobjc-arc -framework Cocoa -framework ImageCaptureCore capture.m -o "$app/Contents/MacOS/Capture"
swiftc -whole-module-optimization -Onone *.swift -o "$app/Contents/MacOS/Scan"
codesign -f -s - "$app/Contents/MacOS/Capture"
codesign -f -s - "$app"
codesign --verify --deep --strict "$app"
