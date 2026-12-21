# Decky Loader (Steam QAM plugin loader) — Jovian module + declarative plugins
#
# `jovian.decky-loader.plugins` comes from the anna-oake/decky-plugins flake
# (standalone extraction of Jovian PR #500, imported in flake.nix). The whole
# plugin dir (/var/lib/decky-loader/plugins) becomes a Nix store symlink:
# install plugins HERE, not from Decky's in-QAM store. Plugin settings live in
# /var/lib/decky-loader/settings and are not managed. Restart Steam (or
# `systemctl restart decky-loader`) after changing the list.
#
# Steam must expose CEF remote debugging for Decky to inject — the flag file
# is created by killua/home.nix (~/.steam/steam/.cef-enable-remote-debugging).
{pkgs, ...}: let
  # SimpleDeckyTDP is distributed via GitHub releases, not the Decky store
  # catalogue, so it's packaged here with the same builder. Experimental Intel
  # support (intel_pstate + RAPL) — writes the same intel-rapl limits as
  # `claw-tdp` (../power.nix); last writer wins. Steam's own TDP slider
  # (steamos-manager) does nothing on the Claw 8 AI+ — leave it off.
  simpledeckytdp = pkgs.decky-plugins.css_loader.override {
    name = "SimpleDeckyTDP";
    version = "1.0.8";
    url = "https://github.com/aarron-lee/SimpleDeckyTDP/releases/download/v1.0.8/SimpleDeckyTDP.zip";
    download_hash = "0ny7pflm13nwhcsc815x67mc578dl7wmprkbry93ps8s19c7r62l";
    meta = {
      description = "TDP / GPU / EPP control for PC handhelds";
      homepage = "https://github.com/aarron-lee/SimpleDeckyTDP";
    };
  };
in {
  jovian.decky-loader = {
    enable = true;
    user = "killua";
    # PATH for root plugins (SimpleDeckyTDP shells out to these).
    extraPackages = with pkgs; [
      coreutils
      pciutils
      power-profiles-daemon
      util-linux
    ];
    plugins = with pkgs.decky-plugins; [
      simpledeckytdp
      css_loader
      protondb_badges
      steamgriddb
      hltb_for_deck
      battery_tracker
    ];
  };
}
