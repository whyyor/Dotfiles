{ pkgs, inputs, ... }: {
  nixpkgs.config.allowUnfree = true;

  # List packages installed in system profile. To search by name, run:
  # $ nix-env -qaP | grep wget
  environment.systemPackages = [
    pkgs.git
    pkgs.neovim
    pkgs.lazygit
    pkgs.delta
    pkgs.mkalias
    pkgs.tmux
    pkgs.localsend
    pkgs.fzf
    pkgs.less # newer than macOS's 581: gomuks' Ctrl+L wrap-around search
    pkgs.ripgrep
    pkgs.pngpaste
    pkgs.cocoapods
    pkgs.openjdk17
    pkgs.wget
    pkgs.jellyfin-tui
    pkgs.btop
    pkgs.herdr
    pkgs.ghidra
    pkgs.matcha
    pkgs.choose-gui # fuzzy picker for helium/bw-fill.sh
    pkgs.terminal-notifier # its notifications (osascript ones from Karabiner never show)
    pkgs.m1ddc # DDC/CI brightness+volume for external displays (scripts/ddc)
    pkgs.switchaudio-osx # SwitchAudioSource: current output device, used by scripts/ddc
    pkgs.bitwarden-cli # bw: saves/edits for bw-fill.sh (rbw can't write to Vaultwarden ≥1.37.1, doy/rbw#385)
    inputs.opengh.packages.${pkgs.stdenv.hostPlatform.system}.opengh
    (pkgs.callPackage ../pkgs/opencode-native.nix { }) # swap for brew once a formula exists
  ];

  fonts.packages = [
    pkgs.nerd-fonts.jetbrains-mono
  ];
}
