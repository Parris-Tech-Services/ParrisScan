#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=build/ParrisScan.app
out="build/ParrisScan-$(uname -m).zip"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent --norsrc --noextattr "$app" "$out"
verify=$(mktemp -d)
trap 'rm -rf "$verify"' EXIT
ditto -x -k "$out" "$verify"
codesign --verify --deep --strict "$verify/ParrisScan.app"
"$verify/ParrisScan.app/Contents/MacOS/Scan" --verify
shasum -a 256 "$out"
