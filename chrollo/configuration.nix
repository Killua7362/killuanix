{
  inputs,
  lib,
  config,
  pkgs,
  ...
}: let
  session = {
    command = "${lib.getExe config.programs.uwsm.package} start hyprland-uwsm.desktop";
    user = "killua";
  };

  # Colemak on the internal keyboard (physical QWERTY position -> Colemak
  # output), applied by keyd below. Single source for keyd's [main] layer and
  # the `kbd-layout` toggle (identity-binds these keys at runtime for QWERTY).
  colemak = {
    e = "f";
    r = "p";
    t = "g";
    y = "j";
    u = "l";
    i = "u";
    o = "y";
    p = ";";
    s = "r";
    d = "s";
    f = "t";
    g = "d";
    j = "n";
    k = "e";
    l = "i";
    ";" = "o";
    n = "k";
  };

  # Runtime Colemak <-> QWERTY toggle for the keyd-remapped internal keyboard
  # (DMS bar pill: dankActions variant_kbdlayout). Talks to keyd over its IPC
  # socket (needs the `keyd` group below). QWERTY = identity-bind every Colemak
  # key; Colemak = `keyd bind reset` (back to the config). Temporary by design:
  # binds live only in the keyd process, so reboot / keyd restart = Colemak
  # again. State file stores boot_id + keyd MainPID so it reads back correctly.
  kbdLayout = pkgs.writeShellApplication {
    name = "kbd-layout";
    runtimeInputs = [pkgs.keyd pkgs.systemd];
    text = ''
      # Not $XDG_RUNTIME_DIR: that is wiped on logout while keyd keeps the binds.
      state="''${XDG_CACHE_HOME:-$HOME/.cache}/kbd-layout-qwerty"
      id="$(cat /proc/sys/kernel/random/boot_id) $(systemctl show -p MainPID --value keyd)"
      is_qwerty() { [ -f "$state" ] && [ "$(cat "$state")" = "$id" ]; }
      case "''${1:-status}" in
        status) if is_qwerty; then echo QWERTY; else echo Colemak; fi ;;
        qwerty) keyd bind ${lib.concatStringsSep " " (map (k: "'${k}=${k}'") (lib.attrNames colemak))} >/dev/null && mkdir -p "$(dirname "$state")" && echo "$id" > "$state" ;;
        colemak) keyd bind reset >/dev/null && rm -f "$state" ;;
        toggle) if is_qwerty; then "$0" colemak; else "$0" qwerty; fi ;;
        *) echo "usage: kbd-layout [status|toggle|qwerty|colemak]" >&2; exit 2 ;;
      esac
    '';
  };
in {
  imports = [
    ./hardware-configuration.nix
    ./power.nix
    inputs.sops-nix.nixosModules.sops
    ../modules/common/sops-system.nix
    ../modules/common/programs/boeingvpn-ui/nixos.nix
    ../modules/containers
    ../modules/vms/system.nix
    ../modules/nixos/claude-sudo.nix
    ../modules/nixos/droidcam.nix
  ];

  virtualisation.docker = {
    enable = true;
    daemon.settings = {
      dns = ["8.8.8.8" "8.8.4.4"];
    };
  };

  virtualisation.podman = {
    enable = true;
    dockerCompat = false; # docker is already enabled
    defaultNetwork.settings.dns_enabled = true;
  };

  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;

    settings = {
      General = {
        Enable = "Source,Sink,Media,Socket";
        Experimental = true;
        # Enables BlueZ Experimental ISO socket — required for LE Audio (BAP/LC3)
        KernelExperimental = "6fbaf188-05e0-496a-9885-d6ddfdb4e03e";
        FastConnectable = true;
      };
      Policy = {
        AutoEnable = true;
      };
    };
  };

  boot.kernel.sysctl = {
    "net.ipv4.ip_forward" = 1;
  };

  services.blueman.enable = true;
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Kernel UNPINNED (was `inputs.nixpkgs-kernel.legacyPackages.linuxPackages`,
  # 6.12.67, originally matched the since-removed cached virtualbox-modules
  # build). That kernel derivation predates attributes the current nixpkgs'
  # NixOS modules read unconditionally — `kernel.target` (top-level.nix's
  # `system.boot.loader.kernelFile` default) and `kernel.buildDTBs`
  # (device-tree.nix) — so after the nixpkgs bump it failed to even evaluate.
  # Tracking the main nixpkgs kernel fixes both and the pin had no remaining
  # purpose; the `nixpkgs-kernel` input has since been dropped from flake.nix.
  boot.kernelPackages = pkgs.linuxPackages;

  services.tailscale = {
    enable = false; # disabled for now; re-enable when tailnet needed again
    useRoutingFeatures = "client";
    extraUpFlags = ["--accept-dns=false"]; # Disable Tailscale DNS override
  };
  services.flatpak.enable = true;
  services.sunshine = {
    enable = true;
    autoStart = false;
    capSysAdmin = true;
    openFirewall = true;
  };
  programs.openvpn3.enable = true;

  hardware.graphics = {
    enable = true;
    extraPackages = with pkgs; [
      vpl-gpu-rt
      intel-media-driver
    ];
  };

  networking.firewall = {
    enable = true;
    trustedInterfaces = ["tailscale0" "docker0" "virbr0"];
    allowedUDPPorts = [41641 21116 1194];
    allowedTCPPorts = [443];
    allowedTCPPortRanges = [
      {
        from = 21114;
        to = 21119;
      }
    ];
  };

  # KDE Connect — phone integration. Installs kdePackages.kdeconnect-kde and
  # opens 1714-1764 TCP+UDP in the firewall automatically.
  programs.kdeconnect.enable = true;

  networking.hostName = "chrollo";
  networking.networkmanager = {
    enable = true;
    # dns = "systemd-resolved"; # Use resolved for DNS
    # Don't probe for internet + don't switch away from an active wifi net when a
    # "better"/connected-to-internet one appears. Once connected, stay connected —
    # even with no internet. connectivity.enabled=false kills the periodic probe
    # that would otherwise deprioritize a no-internet connection and roam off it.
    settings = {
      connectivity.enabled = false;
      main.no-auto-default = "*";
      # Let NM alone drive wifi connects. With the default (true) iwd
      # autoconnects on its own while NM also issues Connect/Disconnect; when
      # NM aborts an in-flight iwd autoconnect (NM start/restart, or right after
      # a drop like "AP appears to change mode ... disconnect") iwd 3.12 aborts
      # auth (DEAUTH_LEAVING) and wedges: every later Connect fails instantly
      # with "connect-failed, status: 1" / "Connected BSS not in scan results",
      # never reaching the driver, until iwd restarts (2026-12-21, two boots).
      device."wifi.iwd.autoconnect" = false;
    };
    # iwd backend DISABLED (2026-12-21): on chrollo NM+iwd failed every connect
    # ("secrets required but not provided" -> "profile is not compatible with the
    # device"), even with fresh nmcli profiles. Back to the default wpa_supplicant.
    # (iwd rescans more eagerly while associated — killua still runs it fine.)
    # wifi.backend = "iwd";
    # Container bridges/veths are owned by netavark (podman) and dockerd — keep
    # NM's hands off them. NM otherwise "assumes" them as external connections;
    # suspected cause of the 2026-12-20 boot where every podman/docker bridge came
    # up with no IPv4 (container ports timed out, container DNS dead).
    unmanaged = [
      "interface-name:podman*"
      "interface-name:docker*"
      "interface-name:br-*"
      "interface-name:veth*"
    ];
  };

  # networking.nameservers = [
  #   "1.1.1.1"
  #   "1.0.0.1"
  # ];

  # resolved was only here for Tailscale MagicDNS split-DNS + a cache. Tailscale
  # is disabled for now, so NM's default DNS is enough (matches killua). Left
  # commented for easy re-enable when the tailnet comes back.
  #
  # IMPORTANT if you re-enable: keep DNSSEC and DNSOverTLS = "false". With them on
  # (DoT was "opportunistic", DNSSEC "allow-downgrade") wifi took ~1 min to reach
  # the internet after associating — on every fresh link resolved probed TCP 853
  # against a router that doesn't do DoT and ran DNSSEC lookups before first
  # replies. opportunistic DoT gives ~zero privacy anyway (silent plaintext
  # fallback), so both stay off.
  # services.resolved = {
  #   enable = true;
  #   settings.Resolve = {
  #     DNSSEC = "false";
  #     Domains = ["~."];
  #     FallbackDNS = [
  #       "1.1.1.1"
  #       "1.0.0.1"
  #     ];
  #     DNSOverTLS = "false";
  #   };
  # };
  time.timeZone = "Asia/Kolkata";
  i18n.defaultLocale = "en_IN";
  # Re-enabled for boeingvpn (zsh function uses openconnect --protocol=gp).
  # Pulls in webkitgtk (long compile).
  networking.networkmanager.plugins = [pkgs.networkmanager-openconnect];

  # networking.resolvconf.dnsExtensionMechanism = false;
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_IN";
    LC_IDENTIFICATION = "en_IN";
    LC_MEASUREMENT = "en_IN";
    LC_MONETARY = "en_IN";
    LC_NAME = "en_IN";
    LC_NUMERIC = "en_IN";
    LC_PAPER = "en_IN";
    LC_TELEPHONE = "en_IN";
    LC_TIME = "en_IN";
  };

  services.xserver.enable = true;

  services.displayManager.sddm.enable = true;
  services.desktopManager.plasma6.enable = true;
  # Auto-unlock gnome-keyring at SDDM login so NM's agent-owned wifi secrets are
  # readable without a re-prompt (DMS is the NM secret agent under Hyprland).
  # Requires the keyring password == login password (see note in this dir's docs).
  security.pam.services.sddm.enableGnomeKeyring = true;

  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  # Per-device keyboard remapping at the evdev layer (works in TTY + Wayland,
  # before the compositor's xkb runs). Only the internal laptop keyboard is
  # grabbed (the i8042 AT/PS2 board, vendor:product 0001:0001 — verify on this
  # host with `sudo keyd monitor` and adjust the id if it differs). External
  # USB keyboards are NOT listed, so keyd passes them through untouched: they
  # stay plain QWERTY and the QMK board handles Colemak in firmware.
  #
  # On the internal keyboard:
  #   - QWERTY -> Colemak remap (the letter/punct lines below).
  #   - capslock: tap = Escape, hold = the `hyper` layer (Ctrl+Alt+Super).
  #   - the Escape key sends CapsLock (the swap partner).
  services.keyd = {
    enable = true;
    keyboards.internal = {
      ids = ["0001:0001"];
      settings = {
        main =
          {
            capslock = "overload(hyper, esc)";
            esc = "capslock";
          }
          // colemak;

        # Modifier layer activated while capslock is held: acts as
        # Control+Alt+Meta(Super). Empty body — the `:C-A-M` suffix is the
        # definition.
        "hyper:C-A-M" = {};
      };
    };
  };

  # keyd chgrps its IPC socket (/run/keyd.socket) to `keyd` when the group
  # exists, letting killua run `keyd bind` (the kbd-layout toggle) unprivileged.
  users.groups.keyd = {};

  # ...but keyd then calls setgid("keyd"), which the upstream NixOS unit's
  # hardening blocks (no CAP_SETGID in CapabilityBoundingSet, and
  # `~@privileged` filters the @setuid syscalls) -> "setgid: Operation not
  # permitted", crash loop, no remap at all (keyboard stays QWERTY).
  # Start the daemon with gid=keyd already, so the setgid is a no-op that
  # needs no capability, and re-allow @setuid after `~@privileged` (mkAfter:
  # systemd applies SystemCallFilter entries in order, later wins).
  systemd.services.keyd.serviceConfig = {
    Group = "keyd";
    SystemCallFilter = lib.mkAfter ["@setuid"];
  };

  services.printing.enable = true;

  services.pulseaudio.enable = false;

  security.rtkit.enable = true;

  services.pipewire = {
    enable = true;

    alsa = {
      enable = true;
      support32Bit = true;
    };
    pulse.enable = true;
    # jack.enable = true;  # deprecated (LD_LIBRARY_PATH impurity); use `pw-jack <app>` from pipewire.jack (in systemPackages)
    wireplumber.enable = true;
    extraConfig.pipewire-pulse."30-network-tcp" = {
      "pulse.cmd" = [
        {
          cmd = "load-module";
          args = "module-native-protocol-tcp port=4713 auth-anonymous=1 listen=0.0.0.0";
        }
      ];
    };
  };

  services.libinput.enable = true;

  users.users.killua = {
    isNormalUser = true;
    openssh.authorizedKeys.keys = inputs.self.commonModules.user.userConfig.sshKeys;
    description = "killua";
    extraGroups = ["networkmanager" "wheel" "openvpn" "docker" "audio" "libvirtd" "keyd"];
    shell = pkgs.zsh;
    linger = true;
    autoSubUidGidRange = true;
  };

  programs.java = {
    enable = true;
    package = pkgs.jdk25;
  };

  environment.systemPackages = with pkgs; [
    kbdLayout
    pipewire.jack # pw-jack wrapper — replaces deprecated services.pipewire.jack.enable
    bluez-tools
    git
    moonlight-qt
    jdk25
    distrobox
    docker-compose
    #globalprotect-openconnect
    #inputs.globalprotect-openconnect.packages.${pkgs.system}.default
    openconnect
    ocproxy
    hubstaff
    distrobox
    # iloader DISABLED: its build tool bun2nix (built via IFD) has a broken
    # Cargo.lock (git dep apple-codesign with no outputHashes) so it cannot
    # build from source; it only ever worked from a cached drv, which the
    # flake update invalidated. Re-enable once upstream bun2nix fixes the hash.
    # inputs.iloader.packages.${pkgs.system}.default
  ];

  # iOS sideloading daemon — was required by iloader (now disabled). Harmless
  # idle daemon; left enabled so re-enabling iloader needs no config change.
  services.usbmuxd.enable = true;

  system.stateVersion = "25.11";

  services.openssh = {
    enable = true;
    settings = {
      PubkeyAuthentication = true;
      AllowUsers = ["killua"];
    };
  };

  nixpkgs = {
    overlays = [
    ];
    config = {
      # pulseaudio = true;  # deprecated no-op in nixpkgs (warning); PipeWire handles pulse
      allowUnfree = true;
      permittedInsecurePackages = [
        "qtwebengine-5.15.19"
      ];
    };
  };

  # Determinate Nixd auto-GCs in 1 GB passes whenever disk is "low"; a pass
  # holds the GC lock and stalls nix builds/switches for many minutes. The
  # upstream NixOS module has no option for this (only nix-darwin does), so
  # write the config file directly. Re-check if `determinate.edgeCacheSubstituters`
  # is ever set — the module would then also claim this file.
  environment.etc."determinate/config.json".text = builtins.toJSON {
    garbageCollector.strategy = "disabled";
  };

  nix = let
    flakeInputs = lib.filterAttrs (n: v: lib.isType "flake" v && n != "self") inputs;
  in {
    settings = {
      # Determinate Nix's nixosModule (imported in flake.nix) layers on
      # `lazy-trees` + `parallel-marshal` itself when its daemon is active.
      # We do NOT add them to this list because the nix.conf derivation is
      # validated by the *build-time* nix (still upstream until the first
      # Determinate-enabled generation lands), which rejects unknown flags
      # and aborts the build.
      experimental-features = ["nix-command" "flakes"];
      flake-registry = "";
      nix-path = config.nix.nixPath;
      # Allow non-root users to use the substituters declared in flake.nix's
      # nixConfig (otherwise the daemon silently drops them and rebuilds from
      # source — e.g. yt-dlp pulling in deno from chaotic-nyx).
      trusted-users = ["root" "@wheel"];
      # Mirror flake.nix nixConfig at the daemon level so every user gets the
      # caches without --accept-flake-config and without trusted-user gating.
      substituters = [
        "https://cache.nixos.org/"
        "https://hyprland.cachix.org"
        "https://vicinae.cachix.org"
        "https://nix-community.cachix.org"
        "https://nyx-cache.chaotic.cx/"
        "https://yazi.cachix.org"
        "https://cache.lantian.pub/lantian"
        "https://nix-cache.duxlabs.dev" # DMS (dms-shell from the dms flake's own nixpkgs)
      ];
      trusted-public-keys = [
        "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
        "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "nyx-cache.chaotic.cx:dJxTrgMC3V3cFfyIiBQDQorG6k1LsqurH/srpMSq7qk="
        "yazi.cachix.org-1:Dcdz63NZKfvUCbDGngQDAZq6kOroIrFoyO064uvLh8k="
        "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ="
        "dux-1:lrBykuzHKu9F6WsCbK83C9/uOrfqUY1kflRZtrUcMF0="
      ];
      # Download/substitution parallelism. Large closures spend most of their
      # wall-clock fetching many small paths, not building — the defaults
      # (max-substitution-jobs=16, http-connections=25) under-use a fast link.
      # narinfo-cache-negative-ttl is cut from the 3600s default so a path that
      # was cached moments ago (e.g. just after a chaotic-nyx build finished
      # populating a cache) is re-checked within the same session instead of
      # being treated as a miss for a full hour.
      max-substitution-jobs = 32;
      http-connections = 50;
      connect-timeout = 10;
      narinfo-cache-negative-ttl = 60;
      # Default is a mere 1 MiB — large NARs (chromium, cuda, electron apps)
      # overflow it and stall the download thread ("download buffer is full").
      # 256 MiB lets big paths stream without back-pressure.
      download-buffer-size = 268435456;
      # Deliberately NOT enabling auto-optimise-store: on NixOS it runs the
      # hardlink-dedupe pass inside the activation critical path, slowing every
      # switch. Optimise out-of-band instead (`nix store optimise`, or a timer).
    };
    channel.enable = false;
    registry = lib.mapAttrs (_: flake: {inherit flake;}) flakeInputs;
    nixPath = lib.mapAttrsToList (n: _: "${n}=flake:${n}") flakeInputs;
  };

  programs.zsh.enable = true;

  # programs.fish.enable = true;
  # programs.bash = {
  #   interactiveShellInit = ''
  #     if [[ $(${pkgs.procps}/bin/ps --no-header --pid=$PPID --format=comm) != "fish" && -z ''${BASH_EXECUTION_STRING} ]]
  #     then
  #       shopt -q login_shell && LOGIN_OPTION='--login' || LOGIN_OPTION=""
  #       exec ${pkgs.fish}/bin/fish $LOGIN_OPTION
  #     fi
  #   '';
  # };

  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
    zlib
    zstd
    stdenv.cc.cc
    curl
    openssl
    attr
    libssh
    bzip2
    libxml2
    acl
    libsodium
    util-linux
    xz
    systemd
    glib
    libGL
    libx11
    libxext
    libxi
    libxrender
    libxtst
    freetype
    fontconfig
    alsa-lib
    cups
  ];

  fonts.packages = with pkgs; [
    nerd-fonts.fira-code
    nerd-fonts.jetbrains-mono
    nerd-fonts.hack
  ];

  services.dbus.packages = [pkgs.blueman pkgs.openvpn3];
  services.udev.packages = [pkgs.vial];

  # Stop the Logitech G502 HERO mouse from USB-autosuspending (kernel powers it
  # down after idle, forcing a button press to wake it). Pin power/control=on.
  # NOTE: this udev rule fires at boot but is later clobbered by powertop
  # --auto-tune (power.nix) which sets control=auto on all USB devices. The
  # actual fix that survives boot is the ExecStartPost re-pin on powertop.service
  # in power.nix — this rule alone is not enough.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="046d", ATTR{idProduct}=="c08b", ATTR{power/control}="on"
  '';

  # Removable media auto-mount + Nemo device sidebar
  services.udisks2.enable = true;
  services.gvfs.enable = true;
  programs.hyprland = {
    enable = true;
    package = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland;
    portalPackage = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.xdg-desktop-portal-hyprland;
    withUWSM = true;
  };

  xdg.portal = {
    extraPortals = with pkgs; [
      xdg-desktop-portal-gtk
      # xdg-desktop-portal-kde    # Uncomment if KDE Plasma doesn't provide its own
    ];

    config = {
      common = {
        default = ["gtk"];
      };
      hyprland = {
        default = ["gtk" "hyprland"];
        "org.freedesktop.impl.portal.ScreenCast" = ["hyprland"];
        "org.freedesktop.impl.portal.Screenshot" = ["hyprland"];
        "org.freedesktop.impl.portal.FileChooser" = ["gtk"];
      };
      kde = {
        default = ["kde" "gtk"];
      };
    };
  };

  #    services.greetd = {
  #    enable = true;
  #    settings = {
  #      terminal.vt = 1;
  #      default_session = session;
  #      initial_session = session;
  #    };
  #  };
  #  programs.regreet.enable = true;

  # Compressed RAM swap — safety net vs OOM (no disk swap on this host).
  # memoryPercent is the uncompressed cap; zstd ~2-3:1 so real RAM cost is a
  # fraction of it, allocated lazily only when pages are actually swapped.
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
  };
}
