{ lib, pkgs, home, user, ... }:
let
  # manual trigger: asks launchd to run the worker, so it's safe to call from inside Ghostty
  ghosttyRefresh = pkgs.writeShellScriptBin "ghostty-refresh" ''
    # marks the run as manual so the worker skips its busy-agent guard
    /bin/mkdir -p "$HOME/.local/state/ghostty-refresh"
    /usr/bin/touch "$HOME/.local/state/ghostty-refresh/manual"
    exec /bin/launchctl kickstart -k "gui/$(/usr/bin/id -u)/org.nixos.ghostty-refresh"
  '';

  # same pattern for Rex: launchd runs the worker so it survives the app it restarts
  rexRefresh = pkgs.writeShellScriptBin "rex-refresh" ''
    # marks the run as manual so the worker skips its busy-agent guard
    /bin/mkdir -p "$HOME/.local/state/rex-refresh"
    /usr/bin/touch "$HOME/.local/state/rex-refresh/manual"
    # --server: also restart the Rex server (launchctl can't pass args, so it's a flag file)
    [ "''${1:-}" = --server ] && /usr/bin/touch "$HOME/.local/state/rex-refresh/server"
    exec /bin/launchctl kickstart -k "gui/$(/usr/bin/id -u)/org.nixos.rex-refresh"
  '';

  # blink CLI (`blink`, `blink pause 30m` ...): the same binary the agent runs; built by home.nix
  blinkBin = "${home}/Configration/tools/blink/.build/release/blink";
  blink = pkgs.writeShellScriptBin "blink" ''exec "${blinkBin}" "$@"'';
  blinkRebuild = pkgs.writeShellScriptBin "blink-rebuild" ''
    set -e
    cd ${home}/Configration/tools/blink
    /usr/bin/swift build -c release
    exec /bin/launchctl kickstart -k "gui/$(/usr/bin/id -u)/org.nixos.blink"
  '';

  # Redis + Postgres on demand instead of at login
  devdb = pkgs.writeShellScriptBin "devdb" ''
    pg="gui/$(/usr/bin/id -u)/org.nixos.postgresql"
    port() { /usr/bin/nc -z 127.0.0.1 "$1" 2>/dev/null && echo up || echo down; }
    case "''${1:-status}" in
      up)
        /bin/launchctl kickstart "$pg"
        [ "$(port 6379)" = up ] || /opt/homebrew/bin/brew services run redis
        for _ in 1 2 3 4 5 6 7 8 9 10; do
          [ "$(port 5432)$(port 6379)" = upup ] && break
          /bin/sleep 0.5
        done ;;
      down)
        /bin/launchctl kill INT "$pg" 2>/dev/null   # INT: Postgres disconnects clients and shuts down cleanly
        [ "$(port 6379)" = down ] || /opt/homebrew/bin/brew services stop redis
        /bin/sleep 1 ;;
      status) ;;
      *) echo "usage: devdb [up|down|status]"; exit 1 ;;
    esac
    echo "postgres $(port 5432) · redis $(port 6379)"
  '';
in {
  environment.systemPackages = [ ghosttyRefresh rexRefresh blink blinkRebuild devdb ];

  # started by `devdb up`, not at login
  launchd.user.agents.postgresql.serviceConfig = {
    RunAtLoad = lib.mkForce false;
    KeepAlive = lib.mkForce false;
  };

  # worker lives in the repo (scripts/ghostty-refresh-worker); runs under launchd so it survives Ghostty dying
  launchd.user.agents.ghostty-refresh.serviceConfig = {
    ProgramArguments = [ "${pkgs.bash}/bin/bash" "${home}/.config/scripts/ghostty-refresh-worker" ];
    StartCalendarInterval = [ { Hour = 6; Minute = 0; } ];
    StandardOutPath = "/tmp/ghostty-refresh.log";
    StandardErrorPath = "/tmp/ghostty-refresh.log";
  };

  # worker in the repo (scripts/rex-refresh-worker); 6:05 so it never overlaps ghostty-refresh
  launchd.user.agents.rex-refresh.serviceConfig = {
    ProgramArguments = [ "${pkgs.bash}/bin/bash" "${home}/.config/scripts/rex-refresh-worker" ];
    StartCalendarInterval = [ { Hour = 6; Minute = 5; } ];
    StandardOutPath = "/tmp/rex-refresh.log";
    StandardErrorPath = "/tmp/rex-refresh.log";
  };

  # 20-20-20 break reminder (tools/blink, replaces LookAway); "Quit blink" exits 0 and stays quit until next login
  launchd.user.agents.blink.serviceConfig = {
    ProgramArguments = [ blinkBin "daemon" ];
    RunAtLoad = true;
    KeepAlive = { SuccessfulExit = false; };
    ProcessType = "Interactive";
    StandardOutPath = "/tmp/blink.log";
    StandardErrorPath = "/tmp/blink.log";
  };

  # lines over the screen edges a window touches, hiding macOS's window outline (scripts/edgecover.swift, built by home.nix)
  launchd.user.agents.edgecover.serviceConfig = {
    ProgramArguments = [ "${home}/.local/bin/edgecover" ];
    RunAtLoad = true;
    KeepAlive = true;
    ProcessType = "Interactive";
    StandardOutPath = "/tmp/edgecover.log";
    StandardErrorPath = "/tmp/edgecover.log";
  };

  # app launcher on cmd+space (tools/pop, built by home.nix)
  launchd.user.agents.pop.serviceConfig = {
    ProgramArguments = [ "${home}/.local/bin/pop" "daemon" ];
    EnvironmentVariables.POP_CONFIG = "${home}/Configration/pop/config.json";
    EnvironmentVariables.POP_ICONS = "${home}/Configration/icons";  # same icons as icons.nix
    RunAtLoad = true;
    KeepAlive = true;
    ProcessType = "Interactive";
    StandardOutPath = "/tmp/pop.log";
    StandardErrorPath = "/tmp/pop.log";
  };

  services = {
    tailscale.enable = true;

    postgresql = {
      enable = true;
      package = pkgs.postgresql_16;  # Stable version
      dataDir = "${home}/.postgresql/data";
      authentication = pkgs.lib.mkOverride 10 ''
        local all all trust
        host all all 127.0.0.1/32 trust
        host all all ::1/128 trust
      '';
      extraPlugins = with pkgs.postgresql_16.pkgs; [
        pgvector
      ];
    };
  };

  launchd.daemons.tailscaled.serviceConfig.KeepAlive = true;

  # updaters nix doesn't own; launchd remembers "disabled" even when the app rewrites its plists
  system.activationScripts.postActivation.text = ''
    launchctl bootout system/us.zoom.ZoomDaemon 2>/dev/null || true
    launchctl disable system/us.zoom.ZoomDaemon
    uid=$(id -u ${user})
    for label in us.zoom.updater us.zoom.updater.login.check com.microsoft.teams2.agent; do
      launchctl bootout "gui/$uid/$label" 2>/dev/null || true
      launchctl disable "gui/$uid/$label"
    done

    # Siri AI off from the next restart; macOS runs the smaller old Spotlight instead (undo: remove these lines, delete the plist, restart)
    flags=/Library/Preferences/FeatureFlags/Domain
    mkdir -p "$flags"
    /usr/bin/defaults write "$flags/IntelligenceFlow.plist" Campo -dict Enabled -bool false
    chmod 644 "$flags/IntelligenceFlow.plist"
  '';
}
