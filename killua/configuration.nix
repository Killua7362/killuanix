# MSI Claw Handheld NixOS Configuration
# CachyOS Handheld settings + Intel Arc GPU + Handheld Daemon
{
  inputs,
  lib,
  config,
  pkgs,
  ...
}: {
  imports = [
    ./hardware-configuration.nix
    ./intel-gpu.nix
    ./handheld-tweaks.nix
    ./hhd.nix
    ./gaming
    ./wifi-fix.nix
    ./power.nix
    ./boot.nix
    # ./bluez5-ldac-pin.nix  # disabled — main nixpkgs now ships pipewire 1.6.3 via `nix flake update`; re-enable if LDAC/mSBC regress on a future bump
    inputs.sops-nix.nixosModules.sops
    ../modules/common/sops-system.nix
    ../modules/common/programs/boeingvpn-ui/nixos.nix
    ../modules/containers
    ../modules/vms/system.nix
    ../modules/nixos/claude-sudo.nix
    ../modules/nixos/droidcam.nix
  ];

  # ── CachyOS "deckify" kernel ──
  # MSI Claw 8 AI+ is Intel Lunar Lake (Core Ultra Series 2 / Xe2). Lunar Lake
  # supports x86_64-v3 baseline (AVX2/BMI/FMA) but NOT AVX512, so -v4/-zen4
  # variants are out.
  # CachyOS "deckify" edition (Steam Deck / handheld tuned: full PREEMPT,
  # HZ=1000, low-latency). 7.3+ ships `hid-msi` (Claw gamepad mode / M-keys /
  # RGB, used by InputPlumber). Re-adopted 2026-08-10 after the nix-cachyos-kernel
  # bump to d3fe12a: the current upstream deckify config (CachyOS 972d31fe) has
  # `# CONFIG_CMDLINE_BOOL is not set` — i.e. NO baked-in kernel command line,
  # unlike the older rev that embedded amd_iommu=off / amdgpu.* and froze this
  # Intel Claw. It also builds DRM_XE + DRM_I915 (Intel GPU) and
  # X86_INTEL_PSTATE, so it's Intel-compatible; amdgpu is just an unused module.
  # Using the NON-LTO variant on purpose — `deckify-lto` has no binary cache
  # (would compile locally), while plain `deckify` is on the Lantian attic.
  # If freezes recur, roll back to `linuxPackages-cachyos-bore-lto-x86_64-v3`.
  boot.kernelPackages = pkgs.cachyosKernels.linuxPackages-cachyos-deckify;

  # CachyOS kernel derivation lacks the `buildDTBs` attribute that newer nixpkgs'
  # hardware/device-tree.nix reads for `hardware.deviceTree.enable`'s default
  # (`config.boot.kernelPackages.kernel.buildDTBs`), so eval crashes with
  # "attribute 'buildDTBs' missing". x86 handheld has no device tree — force off
  # to short-circuit the default.
  hardware.deviceTree.enable = false;

  # ── Virtualisation: Docker (rootful), Podman/Quadlet, libvirtd (no VirtualBox) ──
  # VirtualBox removed entirely — Oracle DB 19c image runs under QEMU/KVM instead.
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

  boot.kernel.sysctl = {
    "net.ipv4.ip_forward" = 1;
  };

  # ── Networking ──
  networking.hostName = "killua";
  networking.networkmanager.enable = true;
  # Re-enabled for boeingvpn.
  networking.networkmanager.plugins = [pkgs.networkmanager-openconnect];
  # Don't probe for internet + don't switch away from an active wifi net when a
  # "better"/connected-to-internet one appears. Once connected, stay connected —
  # even with no internet. connectivity.enabled=false kills the periodic probe
  # that would otherwise deprioritize a no-internet connection and roam off it.
  networking.networkmanager.settings = {
    connectivity.enabled = false;
    main.no-auto-default = "*";
  };
  # iwd instead of wpa_supplicant: rescans far more eagerly while associated,
  # so nm-applet's network list doesn't go stale once connected. The NixOS
  # module auto-enables networking.wireless.iwd; saved NM profiles carry over.
  networking.networkmanager.wifi.backend = "iwd";
  # Container bridges/veths are owned by netavark (podman) and dockerd — keep
  # NM's hands off them. NM otherwise "assumes" them as external connections;
  # suspected cause of the 2026-12-20 boot where every podman/docker bridge came
  # up with no IPv4 (container ports timed out, container DNS dead).
  networking.networkmanager.unmanaged = [
    "interface-name:podman*"
    "interface-name:docker*"
    "interface-name:br-*"
    "interface-name:veth*"
  ];

  # ── Locale / Timezone ──
  time.timeZone = "Asia/Kolkata";
  i18n.defaultLocale = "en_IN";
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

  # ── Desktop: Plasma 6 + Hyprland ──
  # NOTE: SDDM is NOT enabled here — Jovian's autoStart handles SDDM + auto-login
  # Both Plasma and Hyprland are available as desktop sessions.
  # Change `defaultDesktop` in gaming.nix to set which one "Return to Desktop" goes to.
  services.xserver.enable = true;
  services.desktopManager.plasma6.enable = true;
  programs.hyprland = {
    enable = true;
    package = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland;
    portalPackage = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.xdg-desktop-portal-hyprland;
    withUWSM = true;
  };

  xdg.portal = {
    enable = true;
    extraPortals = [pkgs.xdg-desktop-portal-gtk];
    config = {
      common.default = ["gtk"];
      hyprland = {
        default = ["hyprland" "gtk"];
        "org.freedesktop.impl.portal.ScreenCast" = ["hyprland"];
        "org.freedesktop.impl.portal.Screenshot" = ["hyprland"];
        "org.freedesktop.impl.portal.FileChooser" = ["gtk"];
      };
    };
  };

  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  # ── Audio: PipeWire ──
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

  # ── Bluetooth ──
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings = {
      General = {
        Enable = "Source,Sink,Media,Socket";
        Experimental = true;
        # Enables BlueZ Experimental ISO socket (LE Audio / BAP / LC3)
        # plus Jovian/SteamOS's own UUID — KernelExperimental accepts a
        # comma-separated list, mkForce to override Jovian's single value.
        KernelExperimental = lib.mkForce "6fbaf188-05e0-496a-9885-d6ddfdb4e03e,15c0a148-c273-11ea-b3de-0242ac130004";
        FastConnectable = true;
      };
      Policy = {
        AutoEnable = true;
      };
    };
  };
  services.blueman.enable = true;
  services.udev.packages = [pkgs.vial];

  # Stop the Logitech G502 HERO mouse from USB-autosuspending when docked/plugged
  # into the handheld. Pin power/control=on. Unlike chrollo this needs NO
  # powertop ExecStartPost re-pin — killua removed powertop entirely
  # (see the NOTE by services.thermald above), so nothing clobbers this rule.
  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="046d", ATTR{idProduct}=="c08b", ATTR{power/control}="on"
  '';

  # Removable media auto-mount + Nemo device sidebar
  services.udisks2.enable = true;
  services.gvfs.enable = true;

  # Intel Lunar Lake BT controller drops the ACL link when HFP/SCO initializes,
  # symptom: "Unable to get Hands-Free Voice gateway SDP record: Host is down"
  # in bluetoothd logs + the bluez_card vanishing from pactl. Disabling USB
  # autosuspend on the BT adapter is the most commonly reported workaround.
  # If this doesn't help, revert this block and drop HFP from WP's roles list.
  boot.extraModprobeConfig = ''
    options btusb enable_autosuspend=N
  '';

  # ── User ──
  users.users.killua = {
    isNormalUser = true;
    openssh.authorizedKeys.keys = inputs.self.commonModules.user.userConfig.sshKeys;
    description = "killua";
    extraGroups = ["networkmanager" "wheel" "audio" "input" "video" "docker" "libvirtd"];
    shell = pkgs.zsh;
    linger = true;
    autoSubUidGidRange = true;
  };
  programs.zsh.enable = true;

  # System default Java is JDK 25. Legacy Java-8 projects (Boeing
  # bdsi-commerce-code) override JAVA_HOME per-project via direnv; see
  # modules/common/programs/shells/zsh.nix.
  programs.java = {
    enable = true;
    package = pkgs.jdk25;
  };

  # ── Scheduler: scx_lavd (latency-aware, optimized for handhelds) ──
  # services.scx was removed upstream; scx-loader is the replacement (D-Bus
  # daemon, switch at runtime with `scxctl`).
  services.scx-loader = {
    enable = true;
    config.default_sched = "scx_lavd";
  };
  # Jovian's steam module ships its own `scx.service` (scx_lavd with SteamOS
  # flags). Two sched_ext loaders race for the single BPF scheduler slot —
  # keep scx-loader (runs in every session, not just gamescope).
  systemd.services.scx.enable = lib.mkForce false;

  # ── Flatpak ──
  services.flatpak.enable = true;

  # ── Thermal / Power management ──
  # See ./power.nix (thermald off, RAPL TDP tool, charge limit).
  # NOTE: powertop removed — it aggressively enables USB autosuspend which
  # kills mice/keyboards when idle.
  # earlyoom comes from Jovian (jovian.steamos.enableEarlyOOM, SteamOS args).

  # ── SSH ──
  services.openssh = {
    enable = true;
    settings = {
      PubkeyAuthentication = true;
      AllowUsers = ["killua"];
    };
  };

  # ── Tailscale ──
  services.tailscale = {
    enable = false; # disabled for now; re-enable when tailnet needed again
    useRoutingFeatures = "client";
  };

  # ── Firewall ──
  networking.firewall = {
    enable = true;
    trustedInterfaces = ["tailscale0" "docker0" "virbr0"];
    allowedUDPPorts = [41641];
  };

  # KDE Connect — phone integration. Installs kdePackages.kdeconnect-kde and
  # opens 1714-1764 TCP+UDP in the firewall automatically.
  programs.kdeconnect.enable = true;

  # ── Packages ──
  environment.systemPackages = with pkgs; [
    pipewire.jack # pw-jack wrapper — replaces deprecated services.pipewire.jack.enable
    git
    bluez-tools
    moonlight-qt
    ocproxy
    hubstaff
    distrobox
    docker-compose
    # iloader DISABLED: its build tool bun2nix (built via IFD) has a broken
    # Cargo.lock (git dep apple-codesign with no outputHashes) so it cannot
    # build from source; it only ever worked from a cached drv, which the
    # flake update invalidated. Re-enable once upstream bun2nix fixes the hash.
    # inputs.iloader.packages.${pkgs.system}.default
  ];

  # iOS sideloading daemon — was required by iloader (now disabled). Harmless
  # idle daemon; left enabled so re-enabling iloader needs no config change.
  services.usbmuxd.enable = true;

  # ── Fonts ──
  fonts.packages = with pkgs; [
    nerd-fonts.fira-code
    nerd-fonts.jetbrains-mono
    nerd-fonts.hack
  ];

  # ── nix-ld ──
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

  # ── Nix settings ──
  nixpkgs.config.allowUnfree = true;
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
      # (nix-gaming cache not added: only its pipewireLowLatency module is
      # used, which builds nothing.)
      trusted-users = ["root" "@wheel"];
      # Mirror flake.nix nixConfig at the daemon level so every user gets the
      # caches without --accept-flake-config and without trusted-user gating.
      substituters = [
        "https://cache.nixos.org/"
        "https://hyprland.cachix.org"
        "https://vicinae.cachix.org"
        "https://nix-community.cachix.org"
        "https://nyx-cache.chaotic.cx/" # chaotic-nyx (moved off cachix after the 2025-12 archive/revival)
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

  system.stateVersion = "25.11";
}
