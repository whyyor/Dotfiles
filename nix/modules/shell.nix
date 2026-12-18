{ pkgs, home, ... }:
let
  # REA 6.1 only accepts Ghidra 12.1.x (nixpkgs ships 12.2); the release zip has no Apple Silicon
  # decompiler, so build `decompile` (target ghidra_opt) from the C++ it bundles
  ghidraRea = pkgs.stdenv.mkDerivation {
    pname = "ghidra-rea";
    version = "12.1.4";
    src = pkgs.fetchzip {
      url = "https://github.com/NationalSecurityAgency/ghidra/releases/download/Ghidra_12.1.4_build/ghidra_12.1.4_PUBLIC_20260921.zip";
      hash = "sha256-ZD4Vs1i7BMvrneAbAiOc7F9iBj64Rbom+PaVO//TzK8=";
    };
    nativeBuildInputs = [ pkgs.bison pkgs.flex ];
    buildInputs = [ pkgs.zlib ];
    # the Makefile hardcodes g++ and -arch x86_64 on Darwin
    buildPhase = ''
      make -C Ghidra/Features/Decompiler/src/decompile/cpp -j$NIX_BUILD_CORES CXX=$CXX CC=$CC ARCH_TYPE="-arch arm64" ghidra_opt
    '';
    installPhase = ''
      d=Ghidra/Features/Decompiler
      mkdir -p $d/os/mac_arm_64
      cp $d/src/decompile/cpp/ghidra_opt $d/os/mac_arm_64/decompile
      rm -rf $d/src/decompile/cpp/ghi_opt $d/src/decompile/cpp/ghidra_opt
      cp -r . $out
    '';
  };
in {
  # nix-darwin defaults EDITOR to nano; yazi/git/crontab all follow $EDITOR
  environment.variables.EDITOR = "nvim";

  # REA: stable paths to its Ghidra + JDK 25 (REA 6.1 needs 25+); ~/.local/bin/rea (home.nix) points rea at them
  environment.etc."rea/ghidra".source = "${ghidraRea}";
  environment.etc."rea/jdk25".source = "${pkgs.jdk25.home}";

  # Android SDK from Android Studio; emulator binary isn't on PATH by default
  environment.variables.ANDROID_HOME = "${home}/Library/Android/sdk";

  # bun global installs land in ~/.bun/bin, absent from PATH by default
  environment.systemPath = pkgs.lib.mkOrder 1100 [ "$HOME/.bun/bin" "$HOME/Library/Android/sdk/emulator" ];

  # yt helpers + herdr rename hook + oc aliases land in /etc/zshrc; ~/.zshrc definitions would override these
  # (not environment.shellAliases: nix-darwin puts those in /etc/zprofile, so `exec zsh` would lose them)
  programs.zsh.enable = true;
  programs.zsh.interactiveShellInit =
    builtins.readFile ./zsh/yt.zsh + "\n" + builtins.readFile ./zsh/herdr.zsh + "\n" + builtins.readFile ./zsh/opencode.zsh;
}
