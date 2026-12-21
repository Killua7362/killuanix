# service-bridge — tiny FastAPI daemon that gives Glance widgets a tri-state
# view (up/down/error) of the quadlet container fleet (plus docker-compose
# services, matched by compose labels), start/stop/restart
# control buttons, and a Home-page feeds iframe backed by the FreshRSS
# Greader API (categories → tabs). See ./services.nix for the unit allowlist
# and ./bridge.py for the HTTP surface.
#
# Runs as root because the controlled units are root-owned system .service
# units; loopback-only bind on 127.0.0.1:8770 is the security boundary. CORS
# is allow-listed to the glance origin so its custom-api widget can POST from
# the browser tab.
#
# FreshRSS API password is sourced from sops (`freshrss_admin_api_password`)
# via the service-bridge-env oneshot — same pattern as glance-env. Empty
# password tolerated: feeds endpoints return [] and the widget shows "Error".
{
  pkgs,
  lib,
  config,
  ...
}: let
  sopsPath = name: config.sops.secrets.${name}.path;
  # A systemd entry is shown as "disabled" when nothing in the config defines
  # its unit — i.e. its module import is commented out. Checked against quadlet
  # containers, systemd services and sockets (cockpit is socket-activated), so
  # re-enabling a module brings the tile back to live status automatically.
  # An explicit `disabled` in services.nix still wins.
  unitDefined = unit: let
    n = lib.removeSuffix ".service" unit;
  in
    config.virtualisation.quadlet.containers ? ${n}
    || config.systemd.services ? ${n}
    || config.systemd.sockets ? ${n};
  rawCatalogue = import ./services.nix;
  catalogue =
    rawCatalogue
    // {
      services =
        map (
          s:
            if s ? unit && !(s ? disabled)
            then s // {disabled = !(unitDefined s.unit);}
            else s
        )
        rawCatalogue.services;
    };

  servicesJson = pkgs.writeText "service-bridge-services.json" (builtins.toJSON catalogue);

  pythonEnv = pkgs.python3.withPackages (ps:
    with ps; [
      fastapi
      uvicorn
      httpx
    ]);

  # Stage bridge.py into a directory by itself so uvicorn's --app-dir lookup
  # works. Referencing ./bridge.py directly gives a single-file /nix/store
  # path whose dirname is /nix/store — not importable as a module.
  bridgeDir = pkgs.runCommand "service-bridge-src" {} ''
    mkdir -p $out
    cp ${./bridge.py} $out/bridge.py
  '';
in {
  environment.etc."service-bridge/services.json".source = servicesJson;

  # Build /run/service-bridge/env from sops-decrypted secrets before the
  # bridge starts. Mirrors the glance-env pattern.
  systemd.services.service-bridge-env = {
    description = "Assemble service-bridge env file from sops secrets";
    wantedBy = ["multi-user.target"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      RuntimeDirectory = "service-bridge";
      RuntimeDirectoryMode = "0700";
    };
    script = ''
      read_secret() {
        local path="$1"
        [ -f "$path" ] && cat "$path" || echo ""
      }
      umask 077
      {
        printf 'FRESHRSS_BASE=%s\n' 'http://localhost:8083'
        printf 'FRESHRSS_USER=%s\n' 'killua'
        printf 'FRESHRSS_API_PASSWORD=%s\n' "$(read_secret ${sopsPath "freshrss_admin_api_password"})"
      } > /run/service-bridge/env
    '';
  };

  systemd.services.service-bridge = {
    description = "service-bridge — tri-state status + systemctl control for quadlet containers";
    wantedBy = ["multi-user.target"];
    after = [
      "network.target"
      "service-bridge-env.service"
    ];
    requires = ["service-bridge-env.service"];
    # `docker` CLI for compose-backed entries (`docker = {...}` in
    # services.nix, e.g. the Boeing `just up` stack). Absent if docker is off;
    # those entries then just read "down" and refuse actions.
    path = lib.optional config.virtualisation.docker.enable config.virtualisation.docker.package;

    environment = {
      SERVICE_BRIDGE_CONFIG = "/etc/service-bridge/services.json";
      SERVICE_BRIDGE_CORS_ORIGIN = "http://localhost:8880";
      # ProtectHome hides /root; point the docker CLI at a (missing, fine)
      # config dir so it doesn't warn about ~/.docker on every call.
      DOCKER_CONFIG = "/run/service-bridge/docker";
    };

    serviceConfig = {
      Type = "simple";
      EnvironmentFile = "/run/service-bridge/env";
      ExecStart = "${pythonEnv}/bin/uvicorn --host 127.0.0.1 --port 8770 --app-dir ${bridgeDir} bridge:app";
      Restart = "on-failure";
      RestartSec = 3;

      # Run as root: needs systemctl to control root-owned system units.
      ProtectHome = true;
      PrivateTmp = true;
      NoNewPrivileges = false;
      ReadWritePaths = [];
    };
  };
}
