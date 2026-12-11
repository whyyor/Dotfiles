#!/bin/zsh
# Surfingkeys from the Chrome Web Store, patched: the URL bar (t/o) waits DELAY ms after each keystroke before
# matching history, instead of a hard-coded 200ms; tabs without a favicon get a monogram tile (b, tab list) instead
# of Chrome's generic default image. Run by darwin-rebuild (nix/modules/home.nix); only does work when
# the store has a new version. Loaded unpacked from DEST, with the store's key so the extension ID stays the same.
# After an update: reload Surfingkeys in helium://extensions (or restart Helium).
set -eu
ID=gfbliohnnapiefjpjlpjnehglfpaknnc
KEY=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAneIRqYRqG/0RoYzpWoyeeO8KxxvWZvIabABbeQyHQ2PFOf81j/O5J28HGAEQJ56AptKMTcTeG2qZga9B2u9k98OmRcGp8BDco6fh1vD6/x0fWfehPeub5IcEcQmCd1lBuVa8AtUqV3C+He5rS4g8dB8g8GRlSPPSiDSVNMv+iwKAk7TbM3TKz6DyFO8eCtWXr6wJCcYeJA+Mub7o8DKIHKgv8XH8+GbJGjeeIUBU7mlGlyS7ivdsG1V6D2/Ldx0O1e6sRn7f9jiC4Xy1N+zgZ7BshYbnlbwedomg1d5kuo5m4rS+8BgTchPPkhkvEs62MI4e+fmQd0oGgs7PtMSrTwIDAQAB
DELAY=15
PATCHES=2   # bump when a patch changes, so a rebuild re-applies even for the same Surfingkeys version
DEST=$HOME/.local/share/surfingkeys-patched
URL="https://clients2.google.com/service/update2/crx?response=redirect&prodversion=158.0.0.0&acceptformat=crx2,crx3&x=id%3D$ID%26installsource%3Dondemand%26uc"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
/usr/bin/curl -sfL --max-time 60 -o "$tmp/sk.crx" "$URL" || { echo "surfingkeys-patched: download failed (offline?), keeping $DEST"; exit 0; }

rc=0
/usr/bin/python3 - "$tmp/sk.crx" "$tmp/new" "$DEST" "$KEY" "$DELAY" "$PATCHES" <<'PY' || rc=$?
import json, os, re, shutil, sys, zipfile
crx, out, dest, key, delay, patches = sys.argv[1:]
z = zipfile.ZipFile(crx)   # a CRX is a zip behind a signed header; zipfile finds the zip part on its own
version = json.loads(z.read("manifest.json"))["version"]
stamp = os.path.join(dest, ".patched")
if os.path.exists(stamp) and open(stamp).read().strip() == f"{version} {delay} {patches}":
    print(f"surfingkeys-patched: {version} already patched")
    sys.exit(3)
z.extractall(out)
shutil.rmtree(os.path.join(out, "_metadata"), ignore_errors=True)   # Chrome refuses reserved _ folders unpacked
m = json.load(open(os.path.join(out, "manifest.json")))
m["key"] = key   # same extension ID as the store install
json.dump(m, open(os.path.join(out, "manifest.json"), "w"), indent=2)
fj = os.path.join(out, "pages", "frontend.js")
src = open(fj, encoding="utf-8").read()
spot = "debounce)(i,200)"
if src.count(spot) != 1:
    print(f"surfingkeys-patched: {version} changed its code ({spot!r} found {src.count(spot)}x); not patching, keeping the old copy")
    sys.exit(4)
src = src.replace(spot, f"debounce)(i,{delay})")
# tab icons: Surfingkeys asks Chrome's favicon service, which answers sites without a favicon with a generic image.
# A tab without favIconUrl has none: draw a monogram tile instead (found by shape, since minified names change)
icon = re.compile(r'(function \w+\((\w+),(\w+)\)\{)(const \w+=\w+\(\);"Chrome"===\w+\?\3\.src=chrome\.runtime\.getURL\(`/_favicon/)')
found = icon.findall(src)
if len(found) != 1:
    print(f"surfingkeys-patched: {version}: tab icon code found {len(found)}x; leaving tab icons as they are")
else:
    def tile(m):
        tab, img = m.group(2), m.group(3)
        js = (f"if(!{tab}.favIconUrl){{let h='';try{{h=new URL({tab}.url).hostname.replace(/^www\\./,'')}}catch(_){{}}"
              f"const c=(h[0]||'\u203a').toUpperCase();"
              f"{img}.src='data:image/svg+xml,'+encodeURIComponent('<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 16 16\">"
              f"<rect width=\"16\" height=\"16\" fill=\"#1c1a22\"/><text x=\"8\" y=\"12\" text-anchor=\"middle\" "
              f"font-family=\"JetBrains Mono,Menlo,monospace\" font-size=\"11\" font-weight=\"700\" fill=\"#a8a9eb\">'+c+'</text></svg>');return}}")
        return m.group(1) + js + m.group(4)
    src = icon.sub(tile, src, count=1)
open(fj, "w", encoding="utf-8").write(src)
open(os.path.join(out, ".patched"), "w").write(f"{version} {delay} {patches}\n")
print(f"surfingkeys-patched: {version} patched ({delay}ms); reload Surfingkeys in helium://extensions")
PY
(( rc == 0 )) || exit 0
mkdir -p "${DEST:h}"
rm -rf "$DEST.old"
[[ -d $DEST ]] && mv "$DEST" "$DEST.old"
mv "$tmp/new" "$DEST"
rm -rf "$DEST.old"
