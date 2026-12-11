# Helium

## whyyor-browser-utils extension

One unpacked extension for everything Surfingkeys can't do from inside a page. Lives at
`~/Configration/helium/extension/`, loaded straight from there.

| Part | What it does |
|---|---|
| `squarecorners/` | Square window corners: reports page edge colours to `tools/squarecorners` over native messaging. |
| `inject.js` | After install or reload, starts the page scripts in already-open tabs (no reloading tabs) |
| `newtabs.js` | Every new tab that starts on a web page (links, cmd+click, other apps) goes through `newtab.html?go=`, so the loading pill shows at once |
| `pill.js` | The loading pill on every page, from the very start of the page |
| `blocking.js`, `blocked.html` | Site blocking by Chrome itself (declarativeNetRequest): blocked sites go straight to the block page. Block page keys: `u` this visit, `U` unblock, `b` back, `o` new tab, `d` close. Surfingkeys' `:block` `:unblock` `:unblockonce` `:blocklist` reach it through `bridge.js` |

Its `key` in `manifest.json` fixes the ID at `adneeniefnenfdndajmmjmpobphafidl` (the old squarecorners
bridge's ID); the native host only accepts this ID.

### Load it (once per Mac)

1. Run `sudo darwin-rebuild switch --flake ~/Configration/nix#whyyor` (registers the native-messaging host).
2. Build squarecorners: `squarecorners-rebuild` (needs Xcode or the Command Line Tools).
3. In Helium, open `helium://extensions`:
   - turn on **Developer mode** (top right)
   - remove **squarecorners bridge** if it's still there (same ID)
   - **Load unpacked** → select `~/Configration/helium/extension`
   - check the ID is `adneeniefnenfdndajmmjmpobphafidl`
   - **Details → Allow access to file URLs** on (the new-tab loader opens `newtab.html`)
4. Open any page: square corners, no grey outline. Open a link in a new tab: the pill shows at once.

### After editing the extension

Unpacked extensions don't pick up file changes on their own: click reload ↻ on
**whyyor-browser-utils** in `helium://extensions`, then reload your tabs.

## Surfingkeys (patched)

Surfingkeys' URL bar (`t`/`o`) waits a hard-coded 200ms after each keystroke before matching history.
`surfingkeys-patched.sh` takes the latest Surfingkeys from the Chrome Web Store, sets that wait to 15ms and keeps
the store's extension ID. `darwin-rebuild` runs it (`home.nix`, `surfingkeysPatched`); it only does work when the
store has a new version, and refuses to patch if the code it changes has moved. Loaded unpacked from
`~/.local/share/surfingkeys-patched`.

Once per Mac: remove the store Surfingkeys, **Load unpacked** → `~/.local/share/surfingkeys-patched`, then in its
settings: **Load settings from** `/Users/whyyor/.surfingkeys.js`, **Allow User Scripts**, **Allow access to file URLs**.
After an update: reload Surfingkeys in `helium://extensions`.

## monokai-whyyor theme

`theme/manifest.json` is a Chrome theme in Rex's colours: `#0b0e13` frame, toolbar, tab strip and empty-tab
background, `#1c1a22` address bar, `#dedede` text. The empty-tab background is the point: before a page paints its
first frame (a new tab, `t`), Helium shows the theme's `ntp_background` instead of its default grey, so new tabs
blend straight into the pages and squarecorners' corners already match.

Chrome only accepts code-free themes, so this can't live inside whyyor-browser-utils; it's its own extension.

Once per Mac: `helium://extensions` → **Load unpacked** → `~/Configration/helium/theme`. To remove it:
**Settings → Appearance → Reset to default** (themes don't get a removable card). After editing a colour, load it
unpacked again.
