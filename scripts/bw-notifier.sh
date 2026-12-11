#!/bin/zsh
# Bitwarden.app: terminal-notifier under its own bundle id, name and icon, so bw-fill.sh notifications show the
# Bitwarden shield as their icon (macOS always uses the sender's icon; -appIcon no longer works)
# Usage: bw-notifier.sh <terminal-notifier.app> <icon.png>   (rebuilds only when either changed)
set -eu
src=$1 png=$2
dest=$HOME/.local/share/bw-fill/Bitwarden.app
stamp=${dest:h}/.built-from
want="$src $(shasum "$png" | cut -c1-12)"
[[ -d $dest && $(cat "$stamp" 2>/dev/null) == "$want" ]] && exit 0

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "${dest:h}"; rm -rf "$dest"
cp -R "$src" "$dest"; chmod -R u+w "$dest"

# icon: the png in every size iconutil wants
set=$tmp/bitwarden.iconset; mkdir "$set"
for s in 16 32 128 256 512; do
  sips -z $s $s "$png" --out "$set/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) "$png" --out "$set/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$set" -o "$dest/Contents/Resources/Bitwarden.icns"

plist=$dest/Contents/Info.plist
pb() { /usr/libexec/PlistBuddy -c "$1" "$plist" 2>/dev/null || /usr/libexec/PlistBuddy -c "${1/Set/Add}" "$plist"; }
pb "Set :CFBundleIdentifier com.whyyor.bw-fill"
pb "Set :CFBundleName Bitwarden"
/usr/libexec/PlistBuddy -c "Delete :CFBundleDisplayName" "$plist" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string Bitwarden" "$plist"
pb "Set :CFBundleIconFile Bitwarden"

# the copy was ad-hoc signed already; re-sign for the new bundle id, then tell LaunchServices
codesign --force --deep -s - "$dest" 2>/dev/null
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$dest"
print -r -- "$want" >"$stamp"
