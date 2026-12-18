{ home, user, dotfiles, ... }:
let
  # per-status agent notifications; Rex keeps these as one JSON blob stored as plist data, not separate keys
  activity = sound: {
    isEnabled = true;
    showsInTabs = true;
    showsNotification = true;
    playsSound = true;
    inherit sound;
    badgesDockIcon = true;
  };
  activityJson = builtins.toJSON {
    done = activity "success";
    blocked = activity "attention";
    error = activity "error";
  };
in {
  # CustomUserPreferences can only write strings, so the blob goes in as -data (hex) from home-manager
  home-manager.users.${user} = { lib, pkgs, ... }: {
    # LuaLS types for editing init.lua (rex/.luarc.json points at them); gitignored, so fetch once per machine
    home.activation.rexTypes = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [ ! -d "${dotfiles}/rex/rex-types" ]; then
        run ${pkgs.git}/bin/git clone -q --depth 1 https://github.com/jocades/rex-types.git "${dotfiles}/rex/rex-types" \
          || echo "rex-types clone failed (offline?)"
      fi
    '';

    home.activation.rexActivityNotifications = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run /usr/bin/defaults write com.superlogical.rex Workspace.programActivityStatusPreferences \
        -data "$(printf '%s' '${activityJson}' | /usr/bin/xxd -p | /usr/bin/tr -d '\n')"
    '';

    # flat chrome: windowBlurPercent=0 only affects the desktop behind the window, not the toolbar
    home.activation.rexMinimalChrome = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run /usr/bin/defaults write com.superlogical.rex Workspace.windowBlurPercent -int 0
    '';
  };

  # numbers + folder-names tabs ("1 wishtales"); event handlers only run in a long-lived `rex do --all`
  launchd.user.agents.rex-tab-labels.serviceConfig = {
    ProgramArguments = [
      "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
      "do" "${home}/.config/rex/tab-labels.lua" "--all"
    ];
    RunAtLoad = true;
    KeepAlive = true;
    StandardOutPath = "/tmp/rex-tab-labels.log";
    StandardErrorPath = "/tmp/rex-tab-labels.log";
  };

  # "<agent> finished" notifications; opencode goes working -> idle, which Rex's own done-notifications miss
  launchd.user.agents.rex-agent-notify.serviceConfig = {
    ProgramArguments = [
      "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
      "do" "${home}/.config/rex/agent-notify.lua" "--all"
    ];
    RunAtLoad = true;
    KeepAlive = true;
    StandardOutPath = "/tmp/rex-agent-notify.log";
    StandardErrorPath = "/tmp/rex-agent-notify.log";
  };

  # Rex.app UI prefs; init.lua (keys/actions) is linked from home.nix
  # theme isn't here: darkThemeID points at a per-machine copy, import rex/monokai-whyyor once via "Import Theme File"
  system.defaults.CustomUserPreferences."com.superlogical.rex" = {
    "Workspace.toolbarBehavior" = "hidden";
    "Workspace.paneDensity" = "compact";
    "Workspace.paneHeaderVisibility" = "never";
    "Workspace.showsPaneHeaders" = false;
    "Workspace.interfaceStyle" = "blendTheme"; # Classic + theme tint: weaker fade under the revealed toolbar (plain classic was grayer)
    "Workspace.appearance" = "dark";
    "Workspace.showsSpecularHighlights" = false;
    "Workspace.tabIconTintMode" = "off";
    # no which-key panel when ctrl+space arms the leader mode; the peeked tab bar is enough
    "Workspace.showsKeySequenceHints" = false;
    # View Activity (leader + a) lists idle agents too, like herdr's `ha`
    "Workspace.showsIdleProgramsInActivity" = true;
    # macOS notification when an agent is done/blocked/errors while Rex is in the background (per-status above)
    "Workspace.showsProgramActivityNotifications" = true;
    # let programs (opencode's attention.notifications) raise native notifications through Rex; default is off
    "Workspace.allowsTerminalNotifications" = true;
    "Workspace.animationStyle" = "snappy"; # natural's spring lingered after pane switches
    "Workspace.inactivePaneFadeMode" = "both";
    "Workspace.appIcon" = "default"; # Rexie (Dynamic): macOS picks default/dark/clear from its icon style
    "Workspace.cursorShadersEnabled" = true;
    "Workspace.cursorShader" = "frozen";
    "Workspace.terminalFontName" = "JetBrainsMono Nerd Font Mono";
    "Workspace.terminalFontPointSize" = 17;
    "Workspace.terminalFontStyle" = "ExtraLight";
    "Workspace.terminalFontSmoothing" = true; # slightly thicker Light strokes, less glow on dark bg
    "Workspace.terminalCellHeightPercent" = 10;
    "Workspace.terminalAllowsLigatures" = true;
    "Workspace.terminalCursorStyle" = "underline";
    "Workspace.terminalCursorStyleForced" = true;
    "Workspace.terminalPaddingX" = 10;
    "Workspace.terminalPaddingY" = 8;
    "Workspace.terminalSelectionBackground" = "theme";
    "Workspace.terminalSelectionRoundedCorners" = true;
    "Workspace.terminalSmoothScrolling" = true;
    # no window transparency/blur: it never showed, and blur kept WindowServer busy (nvim lag)
    "Workspace.usesAdvancedCustomization" = false;
    "Workspace.windowTransparencyPercent" = 0; # fully solid, no wallpaper bleed
    "Onboarding.firstRun" = "done";
    RexAppUpdateChannel = "snapshot";
  };
}
