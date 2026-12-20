#!/bin/bash
# Repair only the original Scan to Desktop app. Do not touch ParrisScan,
# scanner settings, saved PDFs, or existing scan recovery folders.
set -euo pipefail
umask 077
# Prefer the standard installation location, but never silently choose
# between multiple copies. An explicit app path disambiguates.
if [[ "$#" -gt 1 ]]; then
  echo "Usage: $0 [/path/to/Scan to Desktop.app]" >&2; exit 1
fi
if [[ "$#" == 1 ]]; then
  app="$1"
else
  candidates=()
  for candidate in "/Applications/Scan to Desktop.app" "$HOME/Applications/Scan to Desktop.app" "$HOME/Desktop/Scan to Desktop.app"; do
    if [[ -d "$candidate" ]]; then candidates+=("$candidate"); fi
  done
  if [[ "${#candidates[@]}" != 1 ]]; then
    echo "Expected exactly one installed Scan to Desktop app; specify its full path. No changes made." >&2; exit 1
  fi
  app="${candidates[0]}"
fi
[[ "$app" == /* && "${app##*/}" == "Scan to Desktop.app" ]] || {
  echo "Expected an absolute path to Scan to Desktop.app; no changes made." >&2; exit 1;
}
echo "Repair target: $app"
exe="$app/Contents/MacOS/Scan"
expected_id="au.local.CanonDesktopScan"
plist="$app/Contents/Info.plist"
[[ -d "$app" && ! -L "$app" && -x "$exe" && -x "$app/Contents/MacOS/Capture" ]] || {
  echo "Expected original Scan to Desktop bundle or executable missing; no changes made." >&2; exit 1;
}
[[ -f "$plist" ]] && /usr/bin/plutil -lint "$plist" >/dev/null || {
  echo "Original Info.plist is missing or invalid; no changes made." >&2; exit 1;
}
restore_id=0
if id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist" 2>/dev/null); then
  [[ "$id" == "$expected_id" ]] || {
    echo "Unexpected bundle identifier: $id; no changes made." >&2; exit 1;
  }
else
  # Some legacy copies lack the plist key. Require the original code-signing
  # identity, not merely the filename, before repairing a staged copy.
  sig_id=$(/usr/bin/codesign -d --verbose=4 "$exe" 2>&1 | /usr/bin/sed -n 's/^Identifier=//p') || true
  [[ "$sig_id" == "$expected_id" ]] || {
    echo "Missing plist identifier and unrecognised executable signing identity: ${sig_id:-none}; no changes made." >&2; exit 1;
  }
  restore_id=1
  echo "Confirmed original executable identity; restoring missing identifier in staged copy only."
fi
if /usr/bin/pgrep -f '/Scan to Desktop\.app/Contents/MacOS/(Scan|Capture)( |$)' >/dev/null; then
  echo "Scan to Desktop is still running. Save any open document and quit before running this repair." >&2; exit 1
fi
[[ -w "$(dirname "$app")" ]] || { echo "Cannot replace the app in its current folder; no changes made. Do not run this GUI repair as root." >&2; exit 1; }
command -v python3 >/dev/null
xcrun --find swiftc >/dev/null
work=$(mktemp -d "$HOME/Desktop/.scan-window-repair.XXXXXX")
stage="$work/Scan to Desktop.app"
backup=""
installed=0
cleanup() {
  if [[ "$installed" == 0 && -n "$backup" && -d "$backup" && ! -e "$app" ]]; then
    mv "$backup" "$app" || echo "Restore the original bundle from $backup" >&2
  fi
  rm -rf "$work"
}
trap cleanup EXIT
src="$work/Studio.swift"
curl --fail --silent --show-error --location --retry 2 \
  "https://raw.githubusercontent.com/Parris-Tech-Services/ParrisScan/d171b2dbd9855cc472df64c45981816fe553336b/Studio.swift" -o "$src"
[[ "$(git hash-object "$src")" == "46dbaa42873be82e5ac8b38255361bcead7e1644" ]] || {
  echo "Imported legacy source failed integrity check." >&2; exit 1;
}
python3 - "$src" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
s = p.read_text()
changes = [
    (' window.delegate=self\n', ' window.isReleasedWhenClosed=false\n window.delegate=self\n'),
    (' window.isVisible && !canClear()', ' window?.isVisible == true && !canClear()'),
    (' window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)\n',
     ''' window.center();window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
 if CommandLine.arguments.contains("--repair-close-smoke") {
     DispatchQueue.main.asyncAfter(deadline:.now()+1) { self.window.performClose(nil) }
 } else if CommandLine.arguments.contains("--repair-quit-smoke") {
     DispatchQueue.main.asyncAfter(deadline:.now()+1) { NSApp.terminate(nil) }
 }
'''),
    (' func applicationWillTerminate(_ notification:Notification){try? FileManager.default.removeItem(at:temp)}',
     ''' func applicationWillTerminate(_ notification:Notification){
     try? FileManager.default.removeItem(at:temp)
     if CommandLine.arguments.contains("--repair-close-smoke") || CommandLine.arguments.contains("--repair-quit-smoke") {
         print("SCAN_WINDOW_SHUTDOWN_OK")
     }
 }'''),
]
for old, new in changes:
    if s.count(old) != 1:
        raise SystemExit("Unexpected source layout; original app unchanged.")
    s = s.replace(old, new, 1)
p.write_text(s)
PY
ditto "$app" "$stage"
if [[ "$restore_id" == 1 ]]; then
  /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string $expected_id" "$stage/Contents/Info.plist"
fi
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$stage/Contents/Info.plist")" == "$expected_id" ]]
xcrun swiftc -module-name Scan "$src" -o "$stage/Contents/MacOS/Scan"
cmp "$app/Contents/MacOS/Capture" "$stage/Contents/MacOS/Capture"
codesign --force --sign - --identifier "$expected_id" "$stage"
codesign --verify --deep --strict "$stage"
# Exercise the actual GUI last-window-close and Cmd-Q paths in the staged
# bundle. The test does not use the scanner or open any saved document.
python3 - "$stage/Contents/MacOS/Scan" <<'PY'
import subprocess, sys
for mode in ("--repair-close-smoke", "--repair-quit-smoke"):
    p = subprocess.run([sys.argv[1], mode], stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT, text=True, timeout=30)
    if p.returncode != 0 or "SCAN_WINDOW_SHUTDOWN_OK" not in p.stdout:
        print(p.stdout)
        raise SystemExit("GUI shutdown test failed; original app unchanged: " + mode)
    print("PASS " + mode)
PY
# Recheck that no one started the original while compiling.
if /usr/bin/pgrep -f '/Scan to Desktop\.app/Contents/MacOS/(Scan|Capture)( |$)' >/dev/null; then
  echo "Scan app running; original unchanged." >&2; exit 1
fi
backupdir="$HOME/Library/Application Support/Scan to Desktop/Backups"
mkdir -p "$backupdir"
backup="$backupdir/Scan to Desktop-$(date +%Y%m%d-%H%M%S)-$$.app"
mv "$app" "$backup"
mv "$stage" "$app"
if ! codesign --verify --deep --strict "$app"; then
  mv "$app" "$stage"
  mv "$backup" "$app"
  exit 1
fi
installed=1
echo "VERIFIED: repaired app installed; both shutdown smoke tests passed."
echo "Original app backup: $backup"
open "$app"
