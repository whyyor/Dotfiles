{ lib, pkgs, ... }:
let
  # app in /Applications = file in icons/ (pop reads the same folder)
  icons = {
    Helium = ../../icons/helium.icns;
    Rex = ../../icons/rex.icns;
    IINA = ../../icons/iina.icns;
    Xcode = ../../icons/xcode.icns;
  };

  # sets only missing or changed icons, checks each one landed, exits 1 if any didn't
  applyIcons = pkgs.writeShellScriptBin "apply-icons" ''
    apps="''${ICON_APPS:-/Applications}" state="''${ICON_STATE:-/var/db/custom-icons}"
    failed="" changed=""
    /bin/mkdir -p "$state"

    apply() {
      app="$apps/$1.app" file="$apps/$1.app/"$'Icon\r'
      [ -d "$app" ] || return 0
      # already ours: leave it alone (no record yet = set before this script existed)
      if [ -e "$file" ]; then
        [ -e "$state/$1" ] || echo "$2" > "$state/$1"
        [ "$(/bin/cat "$state/$1")" = "$2" ] && return 0
      fi
      # macOS lets only some apps change other apps; try a harmless file first, a blocked attempt leaves a folder icon
      probe="$app/.icon-probe"
      if ! ( : > "$probe" ) 2>/dev/null; then failed="$failed $1"; return 0; fi
      /bin/rm -f "$probe"
      /usr/bin/osascript -l JavaScript - "$2" "$app" >/dev/null 2>&1 <<'JS'
    ObjC.import("AppKit")
    function run(a) { return $.NSWorkspace.sharedWorkspace.setIconForFileOptions($.NSImage.alloc.initWithContentsOfFile(a[0]), a[1], 2) }
    JS
      if [ -e "$file" ]; then
        echo "$2" > "$state/$1"
        changed="$changed $1"
        /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app" || true
      else
        failed="$failed $1"
      fi
    }

    ${lib.concatStringsSep "\n    " (lib.mapAttrsToList (app: icon: ''apply "${app}" "${icon}"'') icons)}

    [ -n "$changed" ] && echo "custom icons set:$changed"
    if [ -n "$failed" ]; then
      printf '\n\033[1;33mwarning: custom icons not set:%s\033[0m\nmacOS blocked this terminal from changing them. run: fix-icons\n\n' "$failed" >&2
      exit 1
    fi
    exit 0
  '';

  # runs inside Terminal, which can hold the App Management permission (Rex tabs run under Rex Server and can't)
  fixInTerminal = pkgs.writeShellScript "fix-icons-in-terminal" ''
    echo "Setting custom icons (needs your password)"
    if /usr/bin/sudo ${applyIcons}/bin/apply-icons; then
      /bin/rm -f "$(/usr/bin/getconf DARWIN_USER_CACHE_DIR)/com.apple.dock.iconcache"
      /usr/bin/killall Dock
      echo "All icons are in place. Reopen an app if Cmd-Tab still shows its old icon."
    else
      /usr/bin/open "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles"
      echo "Turn on Terminal in the settings page that just opened, quit Terminal, then run fix-icons again."
    fi
  '';
  fixIcons = pkgs.writeShellScriptBin "fix-icons" "exec /usr/bin/open -a Terminal ${fixInTerminal}";
in {
  environment.systemPackages = [ applyIcons fixIcons ];

  # a blocked icon warns but never stops the rebuild
  system.activationScripts.postActivation.text = lib.mkAfter ''
    ${applyIcons}/bin/apply-icons || true
  '';
}
