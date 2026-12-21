# Gaming stack — Steam, Gamescope, Game Mode, session management
#
# Session switching uses greetd + .next-session file:
#   - greetd auto-logs in and runs the dispatcher script
#   - On boot: launches `defaultSession` (configured below)
#   - "Switch to Desktop" in Steam: writes .next-session with `desktopSession`
#     value, stops gamescope, greetd reruns dispatcher → desktop launches
#   - .next-session is deleted after use, so reboots go back to defaultSession
#
# Configuration:
#   defaultSession  — what boots on startup: "gamescope", "plasma", or "hyprland"
#   desktopSession  — what "Switch to Desktop" switches to: "plasma" or "hyprland"
#
# Use `session-switch <plasma|hyprland|gaming>` to switch sessions at runtime.
#
# Script bodies live as plain `.sh` files under ./scripts/. The wrappers below
# pass nix-injected values (session names, store-path bin locations) via env
# vars set just before exec'ing the script.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}: let
  # ╔══════════════════════════════════════════════════════════════╗
  # ║  CONFIGURE THESE                                            ║
  # ╠══════════════════════════════════════════════════════════════╣
  # ║  defaultSession  — boot into this on startup/reboot         ║
  # ║  desktopSession  — "Switch to Desktop" in Steam goes here   ║
  # ║                                                              ║
  # ║  Options: "gamescope" | "plasma" | "hyprland"                ║
  # ╚══════════════════════════════════════════════════════════════╝
  defaultSession = "hyprland";
  desktopSession = "plasma";

  # ── Session Dispatcher ──
  # greetd runs this on every login.
  session-dispatch = pkgs.writeShellApplication {
    name = "session-dispatch-start";
    runtimeInputs = [pkgs.systemd pkgs.coreutils];
    text = ''
      export DEFAULT_SESSION="${defaultSession}"
      export GAMESCOPE_BIN=${pkgs.jovianPackages.gamescope-session}/bin/start-gamescope-session
      export PLASMA_BIN=${pkgs.kdePackages.plasma-workspace}/bin/startplasma-wayland
      export UWSM_BIN=${lib.getExe config.programs.uwsm.package}
      exec bash ${./scripts/session-dispatch.sh}
    '';
  };

  # ── steamos-session-select override ──
  # Steam calls this when user clicks "Switch to Desktop".
  steamos-session-select-override = pkgs.writeShellApplication {
    name = "steamos-session-select";
    runtimeInputs = [pkgs.systemd pkgs.coreutils];
    text = ''
      export DESKTOP_SESSION="${desktopSession}"
      exec bash ${./scripts/steamos-session-select.sh} "$@"
    '';
  };

  # ── Return to Gaming Mode ──
  return-to-gaming = let
    script =
      pkgs.writeShellScriptBin "return-to-gaming-mode"
      (builtins.readFile ./scripts/return-to-gaming.sh);
    desktopItem = pkgs.makeDesktopItem {
      name = "return-to-gaming-mode";
      desktopName = "Return to Gaming Mode";
      exec = "return-to-gaming-mode";
      icon = "steam";
      comment = "Switch back to Steam Game Mode (gamescope)";
      categories = ["Game"];
      terminal = false;
    };
  in
    pkgs.symlinkJoin {
      name = "return-to-gaming";
      paths = [script desktopItem];
    };

  # ── Session switch CLI tool ──
  session-switch = pkgs.writeShellApplication {
    name = "session-switch";
    runtimeInputs = [pkgs.systemd pkgs.coreutils];
    text = ''
      export DEFAULT_SESSION="${defaultSession}"
      export DESKTOP_SESSION="${desktopSession}"
      exec bash ${./scripts/session-switch.sh} "$@"
    '';
  };
in {
  imports = [./decky.nix];

  # ── Steam ──
  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true;
    # Extra Proton builds, selectable per game in Steam → Compatibility.
    # proton-cachyos comes from chaotic-nyx (x86_64-v3 build; Lunar Lake has
    # AVX2 but no AVX-512) and is substituted from nyx-cache.chaotic.cx.
    extraCompatPackages = [
      pkgs.proton-ge-bin
      inputs.chaotic.packages.${pkgs.stdenv.hostPlatform.system}.proton-cachyos-bin_x86_64_v3
    ];
  };

  # ── extest (Steam Input cursor/keyboard emulation on Wayland) ──
  # Steam Input's desktop/"mouse" emulation emits X11 XTest events, which do
  # nothing for native Wayland apps under Hyprland/Plasma. extest LD_PRELOADs
  # into Steam and turns them into uinput events (Arch: lib32-extest).
  # Not using `programs.steam.extest.enable`: it only preloads the 64-bit
  # build, while the Steam client binary is still 32-bit — preload both;
  # ld.so skips the wrong-ELF-class one with a harmless warning. Overrides
  # Jovian's package (it sets programs.steam.package without mkDefault).
  programs.steam.package = lib.mkForce (pkgs.jovianPackages.steam.override {
    extraEnv.LD_PRELOAD = "${pkgs.pkgsi686Linux.extest}/lib/libextest.so ${pkgs.extest}/lib/libextest.so";
  });

  # Jovian's SteamOS kernel cmdline is Steam Deck (AMD) specific —
  # amdgpu.lockup_timeout, amd_iommu=off — and duplicated audit=0 /
  # log_buf_len. Off; the generic parts live in ../handheld-tweaks.nix.
  jovian.steamos.enableDefaultCmdlineConfig = false;

  # ── InputPlumber (required by steamos-manager; enabled by Jovian) ──
  # Jovian pins its own older build (0.78.0 as of 2026-12). 0.85+ is needed
  # for the hid-msi Claw features (M-keys macro mode, Guide via WMI, rumble
  # gain, dinput). Bump `version` + both hashes together; rebuild with
  # lib.fakeHash to get the new cargoHash.
  services.inputplumber.package = lib.mkForce (pkgs.inputplumber.overrideAttrs (_: old: {
    version = "0.86.1";
    src = old.src.override {
      tag = "v0.86.1";
      hash = "sha256-zfNaKH9gv9J5ZRDt+aqELiLbiURq2xLqsVBUVVlQtqw=";
    };
    cargoHash = "sha256-fhh6h7t5WRG+J0bdW2fzw1GIIdHn3SwpL4bNlCZBHE0=";
  }));

  # ── Jovian Steam UI ──
  jovian.steam = {
    enable = true;
    autoStart = false;
    user = "killua";

    environment = {
      INTEL_DEBUG = "noccs";
      LIBVA_DRIVER_NAME = "iHD";
    };
  };

  # ── greetd ──
  services.greetd = {
    enable = true;
    settings = {
      default_session = {
        command = "${session-dispatch}/bin/session-dispatch-start";
        user = "killua";
      };
    };
  };

  # Auto-unlock gnome-keyring so NM's agent-owned wifi secrets don't re-prompt via
  # DMS. NOTE: greetd here is PASSWORDLESS autologin — pam_gnome_keyring gets an
  # empty password, so this only unlocks a keyring whose password is ALSO empty.
  # One-time: delete ~/.local/share/keyrings/* and set the login keyring password
  # to blank (seahorse, or the first secret dialog) so it auto-unlocks headless.
  security.pam.services.greetd.enableGnomeKeyring = true;

  # ── Replicate essential services from Jovian's autoStart ──
  systemd.user.services.gamescope-session = {
    overrideStrategy = "asDropin";
    environment.PATH = lib.mkForce null;
  };

  systemd.user.services.steamos-manager-session-cleanup = {
    overrideStrategy = "asDropin";
    wantedBy = ["graphical-session.target"];
  };

  xdg.portal.configPackages = lib.mkDefault [pkgs.jovianPackages.gamescope-session];

  # ── Override steamos-session-select ──
  # Jovian scopes its packages under `jovianPackages`, so override inside the
  # scope — its steam fhsenv picks jovian-stubs from there.
  nixpkgs.overlays = [
    (final: prev: {
      jovianPackages = prev.jovianPackages.overrideScope (jfinal: jprev: {
        jovian-stubs = jprev.jovian-stubs.overrideAttrs (old: {
          buildCommand =
            old.buildCommand
            + ''
              rm -f $out/bin/steamos-session-select
            '';
        });
      });
    })
  ];

  # ── GameMode ──
  programs.gamemode = {
    enable = true;
    settings = {
      general = {
        renice = 10;
        softrealtime = "auto";
        ioprio = 0;
      };
    };
  };

  # ── Environment ──
  # (DECKY_USER/DECKY_USER_HOME dropped — the Jovian decky-loader service in
  # ./decky.nix sets its own UNPRIVILEGED_USER/PATH.)
  environment.sessionVariables = {
    QT_QUICK_CONTROLS_STYLE = "org.kde.desktop";
  };

  # ── Lossless Scaling frame generation (lsfg-vk) ──
  # Implicit Vulkan layer, inert until configured (lsfg-vk-ui or
  # ~/.config/lsfg-vk/conf.toml). Needs Lossless Scaling owned + installed on
  # Steam (it reads Lossless.dll). Via hardware.graphics so it lands in
  # /run/opengl-driver, which Steam's pressure-vessel runtime imports.
  hardware.graphics.extraPackages = [pkgs.lsfg-vk];

  # ── Game streaming host (Sunshine) ──
  # Not autostarted (battery): `systemctl --user start sunshine`, web UI on
  # https://localhost:47990. capSysAdmin is needed for KMS capture under
  # gamescope/Hyprland.
  services.sunshine = {
    enable = true;
    autoStart = false;
    capSysAdmin = true;
    openFirewall = true;
  };

  # ── Packages ──
  environment.systemPackages = with pkgs; [
    mangohud
    protonup-qt
    lutris
    heroic
    umu-launcher # Proton outside Steam (`umu-run`)
    steam-rom-manager # add emulator ROMs (RetroDECK) to Steam with artwork
    lsfg-vk-ui
    session-switch
    steamos-session-select-override
    return-to-gaming
  ];
}
