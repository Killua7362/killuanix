# Home Manager configuration for the killua host (MSI Claw handheld).
# Reuses cross-platform modules (neovim, kitty, git, firefox, audio, shells, etc.)
{
  inputs,
  lib,
  config,
  pkgs,
  ...
}: let
  # Axidev OSK (on-screen keyboard), see ./axidev-osk/CLAUDE.md.
  axidev-osk = pkgs.callPackage ./axidev-osk/package.nix {};
in {
  imports = [
    ../modules/cross-platform
    ../modules/common/programs/notes
    ../modules/common/programs/chat
    ../modules/common/programs/cloud/azure-bastion
    ../modules/vms
    inputs.sops-nix.homeManagerModules.sops
    inputs.nix-flatpak.homeManagerModules.nix-flatpak
    inputs.dms.homeModules.dank-material-shell
    inputs.dms-plugin-registry.homeModules.default
    inputs.chaotic.homeManagerModules.default
    inputs.vicinae.homeManagerModules.default
    inputs.nixCats.homeModule
    inputs.nix-index-database.homeModules.default
    inputs.spicetify-nix.homeManagerModules.default
    inputs.steam-config-nix.homeModules.default
  ];

  # ── Steam: declarative per-game config (steam-config-nix) ──
  # Changes are written when Steam is next closed ("wait"). Options touching a
  # game take over its launch-options field — move any hand-written launch
  # strings into `rawLaunchOptions` first. Docs:
  # https://different-name.github.io/steam-config-nix/docs/
  programs.steam.config = {
    enable = true;
    onSteamRunning = "wait";
    # apps."<appid>" = {
    #   env.MANGOHUD = "1";
    #   compatTool = pkgs.proton-ge-bin;
    # };
  };

  # Decky Loader (killua/gaming/decky.nix) injects into Steam's CEF UI, which
  # Steam only exposes when this flag file exists.
  home.file.".steam/steam/.cef-enable-remote-debugging".text = "";

  # RetroDECK — all-in-one emulation frontend (EmuDeck-style). Add its ROMs to
  # Steam with steam-rom-manager (system package, killua/gaming).
  services.flatpak.packages = ["net.retrodeck.retrodeck"];

  # Standalone Home Manager needs an explicit nix package (under the NixOS
  # module it was inherited from the system). Use the same Determinate Nix the
  # system runs: plain pkgs.nix warns "unknown setting 'eval-cores' /
  # 'lazy-trees'" during activation because /etc/nix/nix.conf is Determinate's.
  nix.package = inputs.determinate.inputs.nix.packages.${pkgs.stdenv.hostPlatform.system}.default;

  # Re-enabled after diagnosing the real root cause of the prior
  # "failed to get HFP codec 2" — not a Lunar Lake firmware bug, but a
  # pipewire 1.4 → 1.6 regression. pipewire 1.6's `device_supports_codec`
  # hardcodes SBC/CVSD/LC3 as always-on but gates everything else
  # (including mSBC) behind the `bluez5.codecs` config dict. The shared
  # `audio/shared.nix` codec list previously omitted `msbc`; it's now
  # listed there, so `enable-msbc=true` actually takes effect. If HFP
  # regresses (codec 2 error in `journalctl --user -u wireplumber`),
  # flip back to false — CVSD narrowband still works as the fallback.
  audio.bluetooth.enableMsbc = true;

  # NixOS-specific overlays (matching chrollo home.nix)
  nixpkgs.overlays = [
    inputs.neovim-nightly-overlay.overlays.default
    inputs.nur.overlays.default
    inputs.yazi.overlays.default
    inputs.nix-yazi-flavors.overlays.default
    inputs.claude-code.overlays.default
    inputs.nixpille-obsidian-community-plugins.overlays.default
  ];

  # Handheld-specific packages (most gaming packages are at system level)
  home.packages = with pkgs; [
    intellij-idea
    webstorm
    antimicrox
    # Ships org.kde.ksshaskpass.desktop into XDG_DATA_DIRS so xdg-desktop-portal
    # can resolve the app id when SSH_ASKPASS=ksshaskpass is invoked under Qt.
    kdePackages.ksshaskpass
    # Axidev OSK — on-screen keyboard (replaced wvkbd 2026-12-21). Built from
    # ./axidev-osk/package.nix (+ touch-input.patch: multi-touch, space-bar
    # trackpad); config in ./axidev-osk/config.lua; show/hide/toggle/status via
    # axidev-osk-ctl (DMS bar pill `oskToggle`). See ./axidev-osk/CLAUDE.md.
    axidev-osk
    (writeShellApplication {
      name = "axidev-osk-ctl";
      runtimeInputs = [axidev-osk coreutils procps util-linux];
      text = builtins.readFile ./axidev-osk/axidev-osk-ctl.sh;
    })
    # wvkbd — DISABLED 2026-12-21 (replaced by Axidev OSK above). Kept for
    # rollback with ./wvkbd-column.py and DotFiles/scripts/v1/wvkbd-toggle.sh.
    # # On-screen keyboard for the handheld — provides wvkbd-mobintl, toggled by the
    # # DMS bar's wvkbd button (killua-only) via DotFiles/scripts/v1/wvkbd-toggle.sh.
    # # Patched: new `Hide` key type (SIGUSR1 to self, same hide path as
    # # `kill -USR1`) + a narrow action column prepended to every layout by
    # # ./wvkbd-column.py (✕ Hide on top, Pad below; add buttons via its
    # # COLUMN_KEYS) — so the keyboard can be dismissed when the bar is hidden.
    # # Re-show with the bar button (SIGRTMIN toggle) or `pkill -USR2 wvkbd-mobintl`.
    # (wvkbd.overrideAttrs (old: {
    #   postPatch =
    #     (old.postPatch or "")
    #     + ''
    #       substituteInPlace keyboard.h \
    #         --replace-fail "EndRow,    //" "Hide, EndRow,    //"
    #       substituteInPlace keyboard.c \
    #         --replace-fail "#include <time.h>" $'#include <time.h>\n#include <signal.h>\n#include <unistd.h>' \
    #         --replace-fail "    case NextLayer: //" $'    case Hide:\n        kill(getpid(), SIGUSR1);\n        break;\n    case NextLayer: //'
    #       ${pkgs.python3}/bin/python3 -I ${./wvkbd-column.py} layout.mobintl.h
    #       grep -q 'Hide, .scheme' layout.mobintl.h
    #     '';
    # }))
  ];

  # antimicrox desktop controller profile
  # xdg.configFile."antimicrox/desktopcontroller.amgp".source = ../DotFiles/archnix/antimicrox.desktopcontroller.amgp;
  #
  # # Autostart antimicrox in Hyprland with desktop controller profile
  # wayland.windowManager.hyprland.settings.exec-once = [
  #   "uwsm app -- antimicrox --tray --hidden --profile desktopcontroller"
  # ];

  # Axidev OSK config — live-edit symlink: edit killua/axidev-osk/config.lua,
  # then `axidev-osk-ctl quit; axidev-osk-ctl show` (check: `axidev-osk check`).
  xdg.configFile."axidev-osk/config.lua".source =
    config.lib.file.mkOutOfStoreSymlink
    "${config.home.homeDirectory}/killuanix/killua/axidev-osk/config.lua";

  programs.zed-editor.package = inputs.zed-editor-flake.packages.${pkgs.stdenv.hostPlatform.system}.zed-editor-bin;

  wayland.windowManager.hyprland = {
    package = null;
    portalPackage = null;
  };

  # Per-host monitor layout (replaces services.kanshi). Live-edit symlink like
  # hyprland.lua — Hyprland sources it via try_require("device-monitors").
  # Handheld panel stays on when docked; an external extends the desktop.
  xdg.configFile."hypr/device-monitors.lua".source =
    config.lib.file.mkOutOfStoreSymlink
    "${config.home.homeDirectory}/killuanix/killua/device-monitors.lua";

  # NixOS-specific systemd configuration
  systemd.user.startServices = "sd-switch";

  home.stateVersion = "25.11";
}
