#!/bin/zsh
# Surfingkeys from the Chrome Web Store, patched: the URL bar (t/o) waits DELAY ms after each keystroke before
# matching history, instead of a hard-coded 200ms; every web row in the t/o bar and the b tab list shows the site's
# real favicon (history and bookmarks too, not 🕜 ⭐ 🔥), and sites without one get a monogram tile instead of
# Chrome's generic default image. Run by darwin-rebuild (nix/modules/home.nix); only does work when
# the store has a new version. Loaded unpacked from DEST, with the store's key so the extension ID stays the same.
# After an update: reload Surfingkeys in helium://extensions (or restart Helium).
set -eu
ID=gfbliohnnapiefjpjlpjnehglfpaknnc
KEY=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAneIRqYRqG/0RoYzpWoyeeO8KxxvWZvIabABbeQyHQ2PFOf81j/O5J28HGAEQJ56AptKMTcTeG2qZga9B2u9k98OmRcGp8BDco6fh1vD6/x0fWfehPeub5IcEcQmCd1lBuVa8AtUqV3C+He5rS4g8dB8g8GRlSPPSiDSVNMv+iwKAk7TbM3TKz6DyFO8eCtWXr6wJCcYeJA+Mub7o8DKIHKgv8XH8+GbJGjeeIUBU7mlGlyS7ivdsG1V6D2/Ldx0O1e6sRn7f9jiC4Xy1N+zgZ7BshYbnlbwedomg1d5kuo5m4rS+8BgTchPPkhkvEs62MI4e+fmQd0oGgs7PtMSrTwIDAQAB
DELAY=15
PATCHES=4   # bump when a patch changes, so a rebuild re-applies even for the same Surfingkeys version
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
# icons. jt(item, img) sets a row's icon from Chrome's favicon service, which also knows history and bookmark
# favicons but answers unknown sites with a generic image. Patched jt: tabs without a favicon and rows whose
# favicon comes back identical to that generic image (fetched once for a made-up site) get a monogram tile.
# Found by shape, since minified names change between versions
icon = re.compile(r'(function \w+\((\w+),(\w+)\)\{)(const \w+=\w+\(\);"Chrome"===\w+\?\3\.src=chrome\.runtime\.getURL\(`/_favicon/)')
rows = re.compile(r'(\w+)\.hasOwnProperty\("favIconUrl"\)&&(\w+\(\1,\(\w+=\w+\("li",\x27<img class="icon"/>\x27\)\)\.querySelector\("img"\)\))')
if len(icon.findall(src)) != 1 or len(rows.findall(src)) != 1:
    print(f"surfingkeys-patched: {version}: icon code found {len(icon.findall(src))}x / row code {len(rows.findall(src))}x; leaving icons as they are")
else:
    def jt(m):
        it, img = m.group(2), m.group(3)
        mono = (f"const __m=()=>{{let h='';try{{h=new URL({it}.url).hostname.replace(/^www\\./,'')}}catch(_){{}}"
                f"const c=(h[0]||'\u203a').toUpperCase();"
                f"return 'data:image/svg+xml,'+encodeURIComponent('<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 16 16\">"
                f"<rect width=\"16\" height=\"16\" fill=\"#1c1a22\"/><text x=\"8\" y=\"12\" text-anchor=\"middle\" "
                f"font-family=\"JetBrains Mono,Menlo,monospace\" font-size=\"11\" font-weight=\"700\" fill=\"#a8a9eb\">'+c+'</text></svg>')}};")
        fav = "u=>chrome.runtime.getURL(`/_favicon/?pageUrl=${encodeURIComponent(u)}&size=32`)"
        sig = "i=>{const c=document.createElement('canvas');c.width=c.height=16;c.getContext('2d').drawImage(i,0,0,16,16);return c.toDataURL()}"
        js = (mono +
              f"if({it}.hasOwnProperty('favIconUrl')&&!{it}.favIconUrl){{{img}.src=__m();return}}"
              f"if(!{it}.hasOwnProperty('favIconUrl')){{const F={fav},S={sig};"
              f"window.__skDefaultIcon=window.__skDefaultIcon||new Promise(r=>{{const d=new Image();d.onload=()=>r(S(d));d.onerror=()=>r('');d.src=F('https://whyyor.invalid/')}});"
              f"{img}.onload=()=>{{{img}.onload=null;window.__skDefaultIcon.then(x=>{{if(x&&S({img})===x){img}.src=__m()}})}};"
              f"{img}.onerror=()=>{{{img}.onerror=null;{img}.src=__m()}};{img}.src=F({it}.url);return}}")
        return m.group(1) + js + m.group(4)
    src = icon.sub(jt, src, count=1)
    # every web row gets the icon treatment, not only open tabs
    src = rows.sub(lambda m: f'(/^https?:/.test({m.group(1)}.url||"")||{m.group(1)}.hasOwnProperty("favIconUrl"))&&{m.group(2)}', src, count=1)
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
