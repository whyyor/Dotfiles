{ ... }: {
  homebrew = {
    enable = true;
    brews = [
      "oh-my-posh"
      "yt-dlp"
      "python@3.11"
      "pyenv"
      "n"
      "mas"
      "dart-sdk"
      "imagemagick"
      "openai-whisper"
      "jq"
      "md2pdf"
      "sst/tap/opencode-v2"
      "go"
      "yarn"
      "maven"
      "docker"
      "docker-compose"
      "pango"
      "pkgconf"
      "scipy"
      "py3cairo"
      "pandoc"
      "poppler"
      "bun"
      "redis"
      "resterm"
      "homebrew-ffmpeg/ffmpeg/ffmpeg"
      "tree-sitter-cli"
      "yazi"
      "mole"
      "tlrc"
      "noodle"
      "bluekeys"
      "sevenzip"
      "tuicr"
      "gh"
      "cloaky233/tap/siltop"
      "dungngminh/simutil/simutil"
      "whyyor/tap/tuimessenger"
      "kaushalvivek/tap/hn"
      "walavave/tap/trash-cli"
      "mobai-app/tap/simslim"
      "cameroncooke/axe/axe"
      "kopecmaciej/vi-mongo/vi-mongo"
    ];
    taps = [
      { name = "dart-lang/dart"; trusted = true; }
      { name = "sst/tap"; trusted = true; }
      { name = "nikitabobko/tap"; trusted = true; }
      { name = "oven-sh/bun"; trusted = true; }
      { name = "homebrew-ffmpeg/ffmpeg"; trusted = true; }
      { name = "wilfredinni/noodle"; trusted = true; }
      { name = "anirban12d/bluekeys"; trusted = true; }
      { name = "cloaky233/tap"; trusted = true; }
      { name = "dungngminh/simutil"; trusted = true; }
      { name = "whyyor/tap"; trusted = true; }
      { name = "walavave/tap"; trusted = true; }
      { name = "mobai-app/tap"; trusted = true; }
      { name = "cameroncooke/axe"; trusted = true; }
      { name = "kopecmaciej/vi-mongo"; trusted = true; }
      { name = "kaushalvivek/tap"; trusted = true; }
    ];
    casks = [
      "claude-code@latest"
      "aerospace"
      "android-platform-tools"
      "aldente"
      "ghostty"
      "iina"
      "android-studio"
      # greedy: brew updates these since their own updaters are disabled
      { name = "microsoft-teams"; greedy = true; }
      { name = "zoom"; greedy = true; }
      "mongodb-compass"
      "stremio"
      "karabiner-elements"
      "yt-music"
      "raspberry-pi-imager"
      "mactex-no-gui"
      "scoot"
      "helium-browser"
      "rex-app" # Rex self-updates (auto_updates), so not greedy
      "steam"
      "vorssaint"
      "whyyor/tap/hex-blood" # swap for the official cask once it exists
      "swiftbar"
      "hiddenbar" # menu bar hider, replaces Dozer (broken on macOS 27); not the App Store build, it can't hide there
    ];
    onActivation = {
      cleanup = "zap";
      autoUpdate = true;
      upgrade = true;
    };
  };
}
