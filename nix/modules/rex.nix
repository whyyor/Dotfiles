{ home, ... }: {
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

  # Rex.app UI prefs; init.lua (keys/actions) is linked from home.nix
  # theme isn't here: darkThemeID points at a per-machine copy, import rex/monokai-whyyor once via "Import Theme File"
  system.defaults.CustomUserPreferences."com.superlogical.rex" = {
    "Workspace.toolbarBehavior" = "hidden";
    "Workspace.paneDensity" = "compact";
    "Workspace.paneHeaderVisibility" = "never";
    "Workspace.showsPaneHeaders" = false;
    "Workspace.interfaceStyle" = "useTheme";
    "Workspace.appearance" = "dark";
    "Workspace.showsSpecularHighlights" = false;
    "Workspace.tabIconTintMode" = "off";
    "Workspace.animationStyle" = "natural";
    "Workspace.inactivePaneFadeMode" = "both";
    "Workspace.appIcon" = "spook";
    "Workspace.cursorShadersEnabled" = true;
    "Workspace.cursorShader" = "frozen";
    "Workspace.terminalFontName" = "JetBrainsMono Nerd Font Mono";
    "Workspace.terminalFontPointSize" = 17;
    "Workspace.terminalCellHeightPercent" = 10;
    "Workspace.terminalAllowsLigatures" = true;
    "Workspace.terminalCursorStyle" = "underline";
    "Workspace.terminalCursorStyleForced" = true;
    "Workspace.terminalPaddingX" = 10;
    "Workspace.terminalPaddingY" = 8;
    "Workspace.terminalSelectionBackground" = "theme";
    "Workspace.terminalSelectionRoundedCorners" = true;
    "Workspace.terminalSmoothScrolling" = true;
    "Workspace.usesAdvancedCustomization" = true;
    "Workspace.usesStandardInactiveWindowPaneStyles" = true;
    "Workspace.windowBlurPercent" = 40;
    "Workspace.windowBrightnessPercent" = 0;
    "Workspace.windowSaturationPercent" = 100;
    "Workspace.windowTransparencyPercent" = 10;
    "Onboarding.firstRun" = "done";
    RexAppUpdateChannel = "snapshot";
  };
}
