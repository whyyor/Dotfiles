{ pkgs, config, user, dotfiles, ... }: {
  # pure eval can't see the clone, so check at activation; Home Manager links would dangle without it
  system.activationScripts.preActivation.text = ''
    if [ ! -d "${dotfiles}" ]; then
      printf '\n\033[1;33mwarning: dotfiles not found at ${dotfiles}\033[0m\n' >&2
      printf 'config symlinks will be broken. clone the repo there, or edit `dotfiles` in nix/flake.nix\n\n' >&2
    fi
  '';

  environment.customIcons = {
    enable = true;
    icons = [
      {
        path = "/Applications/Helium.app";
        icon = ../../icons + "/helium.icns";
      }
      {
        path = "/Applications/Rex.app";
        icon = ../../icons + "/rex.icns";
      }
      {
        path = "/Applications/IINA.app";
        icon = ../../icons + "/iina.icns";
      }
      {
        path = "/Applications/Xcode.app";
        icon = ../../icons + "/xcode.icns";
      }
    ];
  };

  system.activationScripts.applications.text = let
    env = pkgs.buildEnv {
      name = "system-applications";
      paths = config.environment.systemPackages;
      pathsToLink = [ "/Applications" ];
    };
  in
    pkgs.lib.mkForce ''
    # Set up applications.
    echo "setting up /Applications..." >&2
    rm -rf /Applications/Nix\ Apps
    mkdir -p /Applications/Nix\ Apps
    find ${env}/Applications -maxdepth 1 -type l -exec readlink '{}' + |
    while read -r src; do
      app_name=$(basename "$src")
      echo "copying $src" >&2
      ln -sf "$src" "/Applications/Nix Apps/$app_name"
    done
  '';

  system.defaults = {
    dock.autohide = true;
    # effectively never shows (the Dock process must keep running for Mission Control/Spaces)
    dock.autohide-delay = 1000.0;
    dock.autohide-time-modifier = 0.4;
    dock.persistent-apps = [
      "/Applications/Helium.app"
      "/Applications/Rex.app"
    ];
    dock.show-recents = false;
    dock.mru-spaces = false;
    finder.QuitMenuItem = true;
    finder.AppleShowAllFiles = true;
    universalaccess.reduceMotion = false;
    universalaccess.reduceTransparency = true; # no Liquid Glass see-through (showed up in Rex on macOS 27)
    loginwindow.GuestEnabled = false;
    WindowManager.StandardHideWidgets = true;      # no widgets on the desktop
    WindowManager.StageManagerHideWidgets = true;
    CustomUserPreferences."com.apple.AdLib".allowApplePersonalizedAdvertising = false;
    NSGlobalDomain = {
      AppleShowAllExtensions = true;
      ApplePressAndHoldEnabled = false;
      AppleInterfaceStyle = "Dark";

      KeyRepeat = 2;
      InitialKeyRepeat = 15;

      "com.apple.mouse.tapBehavior" = 1;
      "com.apple.sound.beep.volume" = 0.0;
      "com.apple.sound.beep.feedback" = 0;
    };
    trackpad = {
      Clicking = true;
      TrackpadThreeFingerDrag = true;
    };
    # square window corners (macOS 26.5+): 0 is ignored, apps read it at launch
    CustomUserPreferences.NSGlobalDomain = {
      NSConvolutionOverride1 = 0.01;  # windows, sheets, alerts
      NSConvolutionOverride2 = 0.01;  # panels
    };
    # Siri off; its "Siri AI" process (com.apple.campo) stays, on macOS 27 it also runs Spotlight (cmd+space)
    CustomUserPreferences."com.apple.assistant.support"."Assistant Enabled" = false;
    # Scoot (keyboard cursor): vi keys, hyper+Return element mode, hyper+Space grid mode
    CustomUserPreferences."com.mjrusso.Scoot" = {
      KeybindingMode = "vi";
      ElementViewOverallContrast = 0.4;
      "KeyboardShortcuts_useElementBasedNavigation" = ''{"carbonKeyCode":36,"carbonModifiers":6656}'';
      "KeyboardShortcuts_useGridBasedNavigation" = ''{"carbonKeyCode":49,"carbonModifiers":6656}'';
      "KeyboardShortcuts_useFreestyleNavigation" = false;
    };
    CustomUserPreferences."com.ameba.SwiftBar" = {
      PluginDirectory = "/Users/${user}/.config/swiftbar";
    };
    CustomUserPreferences."com.colliderli.iina" = {
      useLegacyFullScreen = true;
      currentInputConfigName = "mpv Default";
      enableAdvancedSettings = true;
      useMpvOsd = true;
      useUserDefinedConfDir = false;
      # as little window chrome as IINA allows (no setting hides the title bar for good)
      edgeToEdgeVideo = true;               # video fills the window; title bar only floats over it
      dockedControlBarAndTitlebar = false;  # never a separate bar strip
      controlBarAutoHideTimeout = 1;        # title bar + controls vanish 1s after the mouse stops
    };
  };

  # Minutes before the display sleeps (battery + AC)
  power.sleep.display = 15;

  # Necessary for using flakes on this system.
  nix.settings.experimental-features = "nix-command flakes";

  # weekly GC (Sun 2am) keeps 2 weeks of rollback; optimise hardlinks dupes (auto-optimise-store is unsafe on darwin)
  nix.gc = {
    automatic = true;
    interval = { Weekday = 0; Hour = 2; Minute = 0; };
    options = "--delete-older-than 14d";
  };
  nix.optimise.automatic = true;

  # Used for backwards compatibility, please read the changelog before changing.
  # $ darwin-rebuild changelog
  system.stateVersion = 5;

  # Set primary user for nix-darwin
  system.primaryUser = user;

  # The platform the configuration will be used on.
  nixpkgs.hostPlatform = "aarch64-darwin";
}
