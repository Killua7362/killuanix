# Boeing VPN browser-UI — Home Manager half.
#
# Packages a tiny Python HTTP daemon (daemon.py) that fronts `openconnect`
# + `ocproxy` (the same pair driven by the `boeingvpn` zsh function), and
# serves a static frontend simulating a Windows window. Runs as a systemd
# *user* service on http://127.0.0.1:7777, started on login.
#
# The Chrome ManagedBookmarks policy that drops a bookmark to this URL is
# system-scoped — see ./nixos.nix, which chrollo/killua import directly.
{
  config,
  pkgs,
  lib,
  ...
}: let
  staticAssets = pkgs.runCommand "boeingvpn-ui-static" {} ''
    mkdir -p $out
    cp ${./static}/* $out/
  '';

  # azure-cli with the ssh + bastion extensions — same build the azure-bastion
  # module uses; the Bastion window's `bastion all` needs `az network bastion`.
  azCli = pkgs.azure-cli.withExtensions [
    pkgs.azure-cli.extensions.ssh
    pkgs.azure-cli.extensions.bastion
  ];

  # PATH the daemon injects when it spawns `bastion all` (systemd user services
  # don't inherit the login shell's PATH). Covers every bare-name tool the
  # bastion.d scripts call.
  bastionTools = lib.makeBinPath [
    azCli
    pkgs.openssh
    pkgs.sshpass
    pkgs.proxychains-ng
    pkgs.coreutils
    pkgs.bash
    pkgs.gnugrep
    pkgs.gnused
  ];

  daemon = pkgs.replaceVars ./daemon.py {
    python3 = pkgs.python3;
    openconnect = pkgs.openconnect;
    ocproxy = pkgs.ocproxy;
    static = staticAssets;
    # Default userid is read at runtime from this sops-decrypted path; the UI
    # field is prefilled from it and can be overridden per-connect.
    useridfile = config.sops.secrets."boeing/vpn_userid".path;
    bastiontools = bastionTools;
  };

  boeingvpnUi =
    pkgs.runCommand "boeingvpn-ui" {
      nativeBuildInputs = [pkgs.makeWrapper];
    } ''
      install -Dm755 ${daemon} $out/bin/boeingvpn-ui
      patchShebangs $out/bin/boeingvpn-ui
    '';
in {
  home.packages = lib.optionals pkgs.stdenv.hostPlatform.isLinux [boeingvpnUi];

  systemd.user.services.boeingvpn-ui = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    Unit = {
      Description = "Boeing VPN browser UI daemon";
      After = ["graphical-session.target"];
    };
    Service = {
      ExecStart = "${boeingvpnUi}/bin/boeingvpn-ui";
      Restart = "on-failure";
      RestartSec = 3;
      # Daemon spawns openconnect; ensure SIGTERM cascades to the whole group.
      KillMode = "control-group";
      # If the daemon's own shutdown ever hangs, don't let systemctl restart
      # block the terminal — escalate to SIGKILL after 5s.
      TimeoutStopSec = 5;
    };
    Install.WantedBy = ["default.target"];
  };
}
