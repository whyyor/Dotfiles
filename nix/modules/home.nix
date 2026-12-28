{ config, lib, pkgs, dotfiles, ... }:
let
  # live symlink into the repo (not a read-only store copy), so apps can write and edits apply without rebuild
  link = path: config.lib.file.mkOutOfStoreSymlink "${dotfiles}/${path}";
  homeDir = config.home.homeDirectory;

  # daemon-only flags live here, so manual `aria2c URL` runs stay plain
  aria2Daemon = pkgs.writeShellScript "aria2-daemon" ''
    cfg="${homeDir}/.config/aria2"
    state="${homeDir}/.local/state/aria2"
    /bin/mkdir -p "$cfg" "$state"
    # secret is generated once, never enters git or the nix store
    if [ ! -s "$cfg/secret" ]; then
      (umask 077; /usr/bin/openssl rand -hex 24 > "$cfg/secret")
    fi
    /usr/bin/touch "$state/session"
    exec ${pkgs.aria2}/bin/aria2c \
      --conf-path="$cfg/aria2.conf" \
      --enable-rpc --rpc-listen-port=6800 --rpc-allow-origin-all \
      --rpc-secret="$(/bin/cat "$cfg/secret")" \
      --input-file="$state/session" --save-session="$state/session" \
      --save-session-interval=60
  '';

  # rbw-agent is a background process, so macOS opens pinentry-mac behind the frontmost app: raise it once its window exists.
  # exec keeps the PID ($$); the raiser's fds go to /dev/null so they never touch the Assuan pipe to rbw
  pinentryFront = pkgs.writeShellScriptBin "pinentry-front" ''
    pid=$$
    (
      for _ in $(/usr/bin/seq 100); do
        /usr/bin/osascript -e "tell application \"System Events\" to tell (first process whose unix id is $pid)
          if (count windows) > 0 then
            set frontmost to true
          else
            error \"no window yet\"
          end if
        end tell" && exit 0
        /bin/sleep 0.1
      done
    ) </dev/null >/dev/null 2>&1 &
    exec ${lib.getExe pkgs.pinentry_mac} "$@"
  '';
in {
  home.stateVersion = "25.11";

  xdg.configFile = {
    "aerospace".source = link "aerospace";
    # whole folder, not karabiner.json: Karabiner rewrites the file by replacing it, which breaks a file symlink
    "karabiner".source = link "karabiner";
    "alacritty".source = link "alacritty";
    "sioyek".source = link "sioyek";
    "scripts".source = link "scripts";
    "nvim".source = link "nvim";
    "ghostty".source = link "ghostty";
    "opencode".source = link "opencode";
    "nix".source = link "nix";
    "yazi".source = link "yazi";
    "tuicr".source = link "tuicr";
    # only themes; siltop rewrites config.toml at runtime
    "siltop/themes".source = link "siltop/themes";
    "herdr/config.toml".source = link "herdr/config.toml";
    "herdr-automatic-rename/config.sh".source = link "herdr/automatic-rename.sh";
    # init.lua (keys/actions) + theme file; app prefs live in modules/rex.nix
    "rex".source = link "rex";
    # plugin folder; SwiftBar's PluginDirectory points here (system.nix)
    "swiftbar".source = link "swiftbar";
    # break reminder settings (tools/blink); `blink reload` applies edits
    "blink".source = link "blink";
  };

  home.file = {
    ".tmux.conf".source = link "tmux/tmux.conf";
    # Surfingkeys (Helium) reads this path on every page load
    ".surfingkeys.js".source = link "helium/surfingkeys.js";
    "poshthemes".source = link "poshthemes";
    # lazygit on macOS reads Application Support; only the file, so state.yml stays out of the repo
    "Library/Application Support/lazygit/config.yml".source = link "lazygit/config.yml";
    # only my theme; vi-mongo regenerates its built-in styles here
    "Library/Application Support/vi-mongo/styles/monokai-remastered.yaml".source = link "vi-mongo/styles/monokai-remastered.yaml";
    # rea (Homebrew) with its Ghidra 12.1.4 + JDK 25 (shell.nix); only rea sees this JAVA_HOME, Android/Maven keep JDK 17
    ".local/bin/rea" = {
      executable = true;
      text = ''
        #!/bin/sh
        export GHIDRA_INSTALL_DIR=/etc/rea/ghidra JAVA_HOME=/etc/rea/jdk25
        exec /opt/homebrew/bin/rea "$@"
      '';
    };
    # not brew: the formula pulls in brew's node, which would shadow the one from n
    ".local/bin/lazyhub".source = link "scripts/lazyhub";
    ".local/bin/t".source = link "scripts/t";
    ".local/bin/h".source = link "scripts/h";
    ".local/bin/hw".source = link "scripts/hw";
    ".local/bin/ha".source = link "scripts/ha";
    ".local/bin/hgo".source = link "scripts/hgo";
    ".local/bin/hnew".source = link "scripts/hnew";
    ".local/bin/rapp".source = link "scripts/rapp";
    ".local/bin/msg".source = link "scripts/msg";
    ".local/bin/fdev".source = link "scripts/fdev";
  };

  # imperative steps; each is guarded so repeat rebuilds are no-ops
  home.activation = {
    # compiled binary, so build instead of symlink; only when the source changed
    fileclip = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      src="${dotfiles}/scripts/fileclip.swift"
      bin="$HOME/.local/bin/fileclip"
      if [ -f "$src" ] && [ -x /usr/bin/swiftc ] && [ "$src" -nt "$bin" -o ! -e "$bin" ]; then
        run mkdir -p "$HOME/.local/bin"
        run /usr/bin/swiftc -O "$src" -o "$bin"
      fi
    '';

    # pick: the monokai keyboard picker helium/bw-fill.sh uses; same build-when-changed as fileclip
    pick = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      src="${dotfiles}/scripts/pick.swift"
      bin="$HOME/.local/bin/pick"
      if [ -f "$src" ] && [ -x /usr/bin/swiftc ] && [ "$src" -nt "$bin" -o ! -e "$bin" ]; then
        run mkdir -p "$HOME/.local/bin"
        run /usr/bin/swiftc -O "$src" -o "$bin"
      fi
    '';

    # volosd: native volume HUD for scripts/ddc (BenQ DDC speakers); same build-when-changed as fileclip
    volosd = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      src="${dotfiles}/scripts/volosd.swift"
      bin="$HOME/.local/bin/volosd"
      if [ -f "$src" ] && [ -x /usr/bin/swiftc ] && [ "$src" -nt "$bin" -o ! -e "$bin" ]; then
        run mkdir -p "$HOME/.local/bin"
        run /usr/bin/swiftc -O "$src" -o "$bin"
      fi
    '';

    # Surfingkeys with a 15ms URL-bar delay instead of a hard-coded 200ms: latest from the Chrome Web Store, patched,
    # loaded unpacked from ~/.local/share/surfingkeys-patched; a no-op unless the store has a new version
    surfingkeysPatched = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      run env PATH=/usr/bin:/bin /bin/zsh "${dotfiles}/helium/surfingkeys-patched.sh" || true
    '';

    # Bitwarden.app: terminal-notifier with the Bitwarden icon for bw-fill.sh notifications (rebuilt when either changes)
    bwNotifier = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      run /bin/zsh "${dotfiles}/scripts/bw-notifier.sh" \
        "${pkgs.terminal-notifier}/Applications/terminal-notifier.app" "${dotfiles}/icons/bitwarden.png"
    '';

    # edgecover: hides macOS's window outline at the screen edges (services.nix starts it)
    edgecover = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      src="${dotfiles}/scripts/edgecover.swift"
      bin="$HOME/.local/bin/edgecover"
      if [ -f "$src" ] && [ -x /usr/bin/swiftc ] && [ "$src" -nt "$bin" -o ! -e "$bin" ]; then
        run mkdir -p "$HOME/.local/bin"
        run /usr/bin/swiftc -O "$src" -o "$bin"
        run /bin/launchctl kickstart -k "gui/$(/usr/bin/id -u)/org.nixos.edgecover" || true
      fi
    '';

    # pop: app launcher (github.com/whyyor/pop) cloned into tools/pop (gitignored here); services.nix starts it
    pop = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      dir="${dotfiles}/tools/pop"
      bin="$HOME/.local/bin/pop"
      if [ ! -d "$dir/.git" ]; then
        run ${pkgs.git}/bin/git clone -q https://github.com/whyyor/pop.git "$dir" || echo "pop clone failed (offline?)"
      fi
      if [ -f "$dir/pop.swift" ] && [ -x /usr/bin/swiftc ] && { [ ! -e "$bin" ] || [ "$dir/pop.swift" -nt "$bin" ]; }; then
        run mkdir -p "$HOME/.local/bin"
        run /usr/bin/swiftc -O "$dir/pop.swift" -o "$bin"
        run /bin/launchctl kickstart -k "gui/$(/usr/bin/id -u)/org.nixos.pop" || true
      fi
    '';

    # cmd+space belongs to pop: turn off Spotlight's shortcut (64); -dict-add keeps the other shortcuts
    spotlightShortcut = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run /usr/bin/defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 64 \
        '<dict><key>enabled</key><false/><key>value</key><dict><key>parameters</key><array><integer>32</integer><integer>49</integer><integer>1048576</integer></array><key>type</key><string>standard</string></dict></dict>'
      run /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u || true
    '';

    # LookAway's sounds for blink (licensed, personal use): copied out of the app, never committed (public repo)
    blinkSounds = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      src=/Applications/LookAway.app/Contents/Resources
      dst="$HOME/.local/share/blink/sounds"
      if [ -d "$src" ] && [ ! -e "$dst/original-start.mp3" ]; then
        run mkdir -p "$dst"
        run cp "$src"/*.mp3 "$src"/*.wav "$dst"/
      fi
    '';

    # blink: private repo (github.com/whyyor/blink) cloned into tools/blink (gitignored here), built on first
    # install or when a source changed, then the agent (services.nix) is restarted
    blink = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      dir="${dotfiles}/tools/blink"
      bin="$dir/.build/release/blink"
      if [ ! -d "$dir/.git" ]; then
        GIT_SSH_COMMAND=/usr/bin/ssh run ${pkgs.git}/bin/git clone -q git@github.com:whyyor/blink.git "$dir" \
          || echo "blink clone failed (ssh key / offline?)"
      fi
      if [ -x /usr/bin/swift ] && { [ ! -e "$bin" ] || [ -n "$(/usr/bin/find "$dir/Sources" "$dir/Package.swift" "$dir/Info.plist" -newer "$bin" -print -quit)" ]; }; then
        run /usr/bin/env -C "$dir" /usr/bin/swift build -c release
        run /bin/launchctl kickstart -k "gui/$(/usr/bin/id -u)/org.nixos.blink" || true
      fi
      # wallpaper copy for the break screen, so blink never reads ~/Documents (TCC prompt)
      [ -x "$bin" ] && run "$bin" wallpaper || true
    '';

    # noodle rewrites its config at runtime, so seed once instead of linking
    noodleConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      if [ ! -f "$HOME/.config/noodle/config.yml" ]; then
        run mkdir -p "$HOME/.config/noodle"
        run cp "${dotfiles}/noodle/config.yml" "$HOME/.config/noodle/config.yml"
      fi
    '';

    # lazyhub rewrites its config and keeps logs/sockets beside it, so seed once instead of linking
    lazyhubConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      if [ ! -f "$HOME/.config/lazyhub/lazyhub.toml" ]; then
        run mkdir -p "$HOME/.config/lazyhub"
        run install -m 600 "${dotfiles}/lazyhub/lazyhub.toml" "$HOME/.config/lazyhub/lazyhub.toml"
      fi
    '';

    # vi-mongo stores connection creds here, so seed once and only force start page + theme
    viMongoConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      cfg="$HOME/Library/Application Support/vi-mongo/config.yaml"
      if [ ! -f "$cfg" ]; then
        run mkdir -p "$(dirname "$cfg")"
        run install -m 600 "${dotfiles}/vi-mongo/config.yaml" "$cfg"
      else
        run /usr/bin/sed -i "" \
          -e 's/^showWelcomePage: .*/showWelcomePage: false/' \
          -e 's/^    currentStyle: .*/    currentStyle: monokai-remastered.yaml/' \
          "$cfg"
      fi
    '';

    # restore flavors/plugins from yazi/package.toml; ya comes from brew, may be absent on first run
    yaziPackages = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      if [ -x /opt/homebrew/bin/ya ]; then
        # activation runs with a minimal PATH; ya shells out to git
        run env PATH="${lib.makeBinPath [ pkgs.git ]}:$PATH" /opt/homebrew/bin/ya pkg install
      fi
    '';

    # pinned rename plugin; github install (not link) so zsh/herdr.zsh's hook glob still finds it
    herdrRenamePlugin = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      if ! ${pkgs.herdr}/bin/herdr plugin list 2>/dev/null | grep -q '^- herdr-automatic-rename '; then
        run env PATH="${lib.makeBinPath [ pkgs.git ]}:$PATH" ${pkgs.herdr}/bin/herdr plugin install \
          qu8n/herdr-automatic-rename --ref 31406e377d3c0b5b29ad3e4ff031bdcffe08d12d --yes \
          || echo "herdr-automatic-rename install failed (offline?)"
      fi
    '';
  };

  # Bitwarden/Vaultwarden CLI with a background agent: the vault stays unlocked in memory until lock_timeout,
  # lookups take milliseconds. Used by helium/bw-fill.sh (hyper+; / hyper+' / hyper+\); replaces bitwarden-cli
  programs.rbw = {
    enable = true;
    settings = {
      email = "whyyor@gmail.com";
      base_url = "https://whyyor.tail859a87.ts.net";
      lock_timeout = 28800; # 8h
      pinentry = pinentryFront;
    };
  };

  # shared by manual runs and the daemon
  programs.aria2 = {
    enable = true;
    settings = {
      dir = "${homeDir}/Downloads";
      continue = true;
      max-connection-per-server = 16;
      split = 16;
      min-split-size = "1M";
      max-concurrent-downloads = 5;
      file-allocation = "none"; # APFS doesn't need preallocation
    };
  };

  launchd.agents.aria2 = {
    enable = true;
    config = {
      ProgramArguments = [ "${aria2Daemon}" ];
      RunAtLoad = true;
      KeepAlive = true;
      ProcessType = "Background";
      StandardOutPath = "/tmp/aria2.log";
      StandardErrorPath = "/tmp/aria2.log";
    };
  };

  # on-demand light VM; mutableSettings lets colima write state, rebuild re-forces these values
  services.colima = {
    enable = true;
    profiles.default = {
      isActive = true;
      isService = false;
      mutableSettings = true;
      settings = { cpu = 2; memory = 2; disk = 20; arch = "aarch64"; runtime = "docker"; vmType = "vz"; mountType = "virtiofs"; };
    };
  };
}
