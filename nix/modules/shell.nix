{ pkgs, home, ... }: {
  # nix-darwin defaults EDITOR to nano; yazi/git/crontab all follow $EDITOR
  environment.variables.EDITOR = "nvim";

  # REA MCP: stable paths to Ghidra + JDK21, independent of shell env
  environment.etc."rea/ghidra".source = "${pkgs.ghidra}/lib/ghidra";
  environment.etc."rea/jdk21".source = "${pkgs.openjdk21.home}";

  # Android SDK from Android Studio; emulator binary isn't on PATH by default
  environment.variables.ANDROID_HOME = "${home}/Library/Android/sdk";

  # bun global installs land in ~/.bun/bin, absent from PATH by default
  environment.systemPath = pkgs.lib.mkOrder 1100 [ "$HOME/.bun/bin" "$HOME/Library/Android/sdk/emulator" ];

  # yt helpers + herdr rename hook + oc aliases land in /etc/zshrc; ~/.zshrc definitions would override these
  # (not environment.shellAliases: nix-darwin puts those in /etc/zprofile, so `exec zsh` would lose them)
  programs.zsh.enable = true;
  programs.zsh.interactiveShellInit =
    builtins.readFile ./zsh/yt.zsh + "\n" + builtins.readFile ./zsh/herdr.zsh + "\n" + builtins.readFile ./zsh/opencode.zsh
    + "\n" + builtins.readFile ./zsh/hn.zsh;
}
