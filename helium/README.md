# Helium

## squarecorners bridge extension

Makes Helium's window corners square (part of `tools/squarecorners`). The extension lives in this
repo at `~/Configration/tools/squarecorners/extension/` and is loaded unpacked, straight from there.

### Load it (once per Mac)

1. Run `sudo darwin-rebuild switch --flake ~/Configration/nix#whyyor`. This registers the native-messaging
   host Helium uses to talk to squarecorners.
2. Build the binary: `squarecorners-rebuild` (needs Xcode or the Command Line Tools).
3. In Helium, open `helium://extensions`:
   - turn on **Developer mode** (top right)
   - **Load unpacked** → select `~/Configration/tools/squarecorners/extension`
   - check that the ID is `adneeniefnenfdndajmmjmpobphafidl` (fixed by the `key` in `manifest.json`;
     the native host only accepts this ID)
4. Open any page: the corners should be square, with no grey outline.

### After editing the extension

Unpacked extensions don't pick up file changes on their own: click reload ↻ on
**squarecorners bridge** in `helium://extensions`, then reload your tabs.
