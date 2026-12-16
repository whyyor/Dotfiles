{ pkgs, home, user, ... }:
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

  # builds with Xcode's swift and restarts the agent; re-grant Screen Recording after rebuilds (ad-hoc signature changes)
  squarecornersRebuild = pkgs.writeShellScriptBin "squarecorners-rebuild" ''
    set -e
    cd ${home}/Configration/tools/squarecorners
    /usr/bin/swift build -c release
    exec /bin/launchctl kickstart -k "gui/$(/usr/bin/id -u)/org.nixos.squarecorners"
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
in {
  environment.systemPackages = [ ghosttyRefresh rexRefresh squarecornersRebuild blink blinkRebuild ];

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

  # square-corner overlays for Helium/Rex (tools/squarecorners); binary built in-repo via squarecorners-rebuild
  launchd.user.agents.squarecorners.serviceConfig = {
    ProgramArguments = [ "${home}/Configration/tools/squarecorners/.build/release/squarecorners" ];
    RunAtLoad = true;
    KeepAlive = true;
    ProcessType = "Interactive";
    StandardOutPath = "/tmp/squarecorners.log";
    StandardErrorPath = "/tmp/squarecorners.log";
  };

  # ring over the screen edge on the switch to workspace 1 or 2 (scripts/wsring.swift, built by home.nix)
  launchd.user.agents.wsring.serviceConfig = {
    ProgramArguments = [ "${home}/.local/bin/wsring" ];
    RunAtLoad = true;
    KeepAlive = true;
    ProcessType = "Interactive";
    StandardOutPath = "/tmp/wsring.log";
    StandardErrorPath = "/tmp/wsring.log";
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
  '';
}
