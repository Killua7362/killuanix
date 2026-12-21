# CachyOS Handheld Settings ported to NixOS
# Sources:
#   - CachyOS-Handheld-main/usr/lib/sysctl.d/20-steamos-customizations.conf
#   - CachyOS-Handheld-main/usr/lib/modprobe.d/blacklist-handheld.conf
#   - CachyOS-Handheld-main/usr/lib/modules-load.d/hid-preload.conf
#   - CachyOS-Handheld-main/etc/security/limits.d/memlock.conf
#   - CachyOS-Handheld-main/etc/systemd/logind.conf.d/steam-deckify.conf
#   - CachyOS-Handheld-main/usr/share/pipewire/pipewire.conf.d/10-min-quant.conf
#   - CachyOS-Handheld-main/usr/share/cachyos-handheld/msi-claw/wireplumber/alsa-card0.conf
#   - CachyOS-Handheld-main/usr/share/cachyos-handheld/common/wireplumber/alsa-card1.conf
#   - CachyOS-Handheld-main/usr/lib/udev/rules.d/70-led-control.rules
#   - CachyOS-Handheld-main/etc/xdg/*
#   - CachyOS chwd profiles/pci/handhelds/profiles.toml (MSI Claw Intel)
{
  config,
  lib,
  pkgs,
  ...
}: {
  # ══════════════════════════════════════════════════════════════
  # Sysctl tuning
  # ══════════════════════════════════════════════════════════════
  # vm.max_map_count / net.ipv4.tcp_fin_timeout / split_lock_mitigate come
  # from Jovian (jovian.steamos.enableSysctlConfig) — not repeated here.
  boot.kernel.sysctl = {
    "vm.swappiness" = 100; # Optimized for ZRAM swap
    "vm.vfs_cache_pressure" = 50;
    "vm.dirty_bytes" = 268435456;
    "vm.compaction_proactiveness" = 0; # Reduce latency spikes during gaming
    # NMI watchdog disabled. On MSI Claw the perf-PMU counter it consumes was
    # the *source* of escalating `perf: interrupt took too long` warnings that
    # preceded every hard freeze. Soft/hard lockup panic paths also never
    # fired (pstore empty after 4 freezes), proving they can't catch this
    # hang class. Free the PMU counter instead.
    "kernel.nmi_watchdog" = 0;
    "kernel.panic_on_oops" = 1; # Promote oops to panic — cheap, may help
    "kernel.panic" = 10; # Auto-reboot 10s after panic (so freezes self-recover)
    # io_uring re-enabled (2026-12-20): disabling it was a freeze guess from
    # 6.15-era reports and breaks io_uring users (QEMU, newer Postgres, some
    # Proton/wine builds). If hard freezes return on 7.3 + BIOS .114,
    # re-enable this line BEFORE re-adding the C-state params below.
    # "kernel.io_uring_disabled" = 2;
    "fs.file-max" = 2097152;
    "dev.i915.perf_stream_paranoid" = 0; # GPU perf counter access
  };

  # ══════════════════════════════════════════════════════════════
  # Kernel parameters
  # ══════════════════════════════════════════════════════════════
  # Jovian's SteamOS cmdline (amdgpu.*, amd_iommu=off — Steam Deck only) is
  # turned off via jovian.steamos.enableDefaultCmdlineConfig = false in
  # gaming/default.nix; the generic bits of it are kept here instead.
  boot.kernelParams = [
    "audit=0"
    "log_buf_len=4M"
    # TTM minimum page pool = 8 GiB (from Jovian's SteamOS cmdline; xe uses TTM too).
    "ttm.pages_min=2097152"
    "transparent_hugepage=always" # Gaming performance
    "mem_sleep_default=s2idle" # Lunar Lake is S0ix-only (no S3)
    "usbcore.autosuspend=-1" # Disable USB autosuspend — prevents mice/keyboards from disconnecting when idle
    "split_lock_detect=warn" # Warn instead of panicking on kernel-space split locks
    # Lunar Lake hard-freeze mitigation — DISABLED 2026-12-20 (kernel 7.3.9 +
    # BIOS E1T52IMS.114). Was: known PMC firmware bug on Core Ultra 200V
    # (BERT records traced to pmc_fw; X1 Carbon Gen 13, Zenbook S14, Claw 8
    # AI+). `intel_idle.max_cstate=0` forced acpi_idle — big battery/heat cost.
    # If silent hard freezes return: first re-enable kernel.io_uring_disabled
    # above, then these two. `intel_idle.max_cstate=2` is a middle ground but
    # drains noticeably in s2idle.
    # "intel_idle.max_cstate=0"
    # "processor.max_cstate=1"
    # Apply panic policy at boot, before sysctl runs — covers early-boot oops too.
    "oops=panic"
    "panic=10"
    # NMI watchdog off at boot — PMU pressure preceded every hard freeze.
    "nmi_watchdog=0"
  ];

  # ══════════════════════════════════════════════════════════════
  # Crash capture — archive EFI/pstore panic records on next boot
  # so hard-freeze debugging has a trail in /var/lib/systemd/pstore
  # ══════════════════════════════════════════════════════════════
  systemd.services.systemd-pstore.wantedBy = ["sysinit.target"];

  # ══════════════════════════════════════════════════════════════
  # Kernel modules
  # ══════════════════════════════════════════════════════════════
  # Blacklist watchdog timer (from blacklist-handheld.conf)
  # wdat_wdt no longer blacklisted — hardware watchdog can auto-reboot on hard lockups
  # boot.blacklistedKernelModules = ["wdat_wdt"];

  # Preload HID drivers to prevent Steam evdev fallback race (from hid-preload.conf)
  # Load msi-wmi-platform for MSI Claw (from CachyOS chwd MSI Claw profile)
  # iTCO_wdt removed — tested live, module loads but never binds on MSI Claw
  # (BIOS NoReboot lock or PCH doesn't expose TCO). systemd.watchdog.* settings
  # therefore had no /dev/watchdog to tick; also removed.
  # hid-msi (Claw mode switch / M-keys / RGB, kernel 7.3+) autoloads by HID
  # alias. xpad stays: the Claw's xinput mode binds to it.
  boot.kernelModules = [
    "hid_nintendo"
    "hid_playstation"
    "xpad" # MSI Claw controller in xinput mode
    "msi-wmi-platform" # MSI Claw platform driver (fan RPM only in mainline)
  ];

  # ZRAM swap: provided by Jovian (jovian.steamos.enableZram) with the same
  # values CachyOS uses (zstd, 50%, priority 100) — not repeated here.

  # ══════════════════════════════════════════════════════════════
  # Security limits — memlock for gaming/audio (from memlock.conf)
  # ══════════════════════════════════════════════════════════════
  security.pam.loginLimits = [
    {
      domain = "*";
      type = "hard";
      item = "memlock";
      value = "2147484";
    }
    {
      domain = "*";
      type = "soft";
      item = "memlock";
      value = "2147484";
    }
  ];

  # ══════════════════════════════════════════════════════════════
  # Logind — power button (from steam-deckify.conf)
  # ══════════════════════════════════════════════════════════════
  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    KillUserProcesses = true;
  };

  # ══════════════════════════════════════════════════════════════
  # PipeWire quantum (nix-gaming pipewireLowLatency module)
  # ══════════════════════════════════════════════════════════════
  # Replaces CachyOS's 10-min-quant.conf (min-quantum 256). Quantum stays at
  # 256, NOT nix-gaming's default 64: the Claw's HDA codec cuts out at small
  # periods (see the headroom fix below). The module also applies the matching
  # pipewire-pulse min.req/quantum. alsa.enable stays off (it forces S32LE,
  # which HDMI/BT sinks may not support).
  services.pipewire.lowLatency = {
    enable = true;
    quantum = 256;
  };

  # ══════════════════════════════════════════════════════════════
  # MSI Claw audio fix — increased ALSA headroom (from msi-claw/wireplumber/alsa-card0.conf)
  # Fixes audio cutting out issue
  # ══════════════════════════════════════════════════════════════
  environment.etc."wireplumber/wireplumber.conf.d/50-msiclaw-alsa.conf".text = ''
    monitor.alsa.rules = [
      {
        matches = [
          {
            node.name = "~alsa_output.pci-0000_00_1f.3*"
          }
        ]
        actions = {
          update-props = {
            api.alsa.headroom = 1024
          }
        }
      }
    ]
  '';

  # Common handheld audio config (from common/wireplumber/alsa-card1.conf)
  environment.etc."wireplumber/wireplumber.conf.d/50-handheld-common-alsa.conf".text = ''
    monitor.alsa.rules = [
      {
        matches = [
          {
            node.name = "~alsa_input.*"
            alsa.card_name = "sof-nau8821-max"
          }
          {
            node.name = "~alsa_output.*"
            alsa.card_name = "sof-nau8821-max"
          }
        ]
        actions = {
          update-props = {
            session.suspend-timeout-seconds = 0
            api.alsa.headroom = 1024
          }
        }
      }
    ]
  '';

  # ══════════════════════════════════════════════════════════════
  # LED control udev rules (from 70-led-control.rules)
  # ══════════════════════════════════════════════════════════════
  services.udev.extraRules = ''
    # LED color/brightness write access for user. Attribute set matches the
    # hid-msi `msi_claw:rgb:joystick_rings` LED (no `mode`/`profile` there —
    # chown-ing those failed every boot).
    SUBSYSTEM=="leds", RUN+="${pkgs.coreutils}/bin/chown 1000:1000 '/sys/class/leds/%k/brightness'"
    SUBSYSTEM=="leds", RUN+="${pkgs.coreutils}/bin/chown 1000:1000 '/sys/class/leds/%k/effect'"
    SUBSYSTEM=="leds", RUN+="${pkgs.coreutils}/bin/chown 1000:1000 '/sys/class/leds/%k/enabled'"
    SUBSYSTEM=="leds", RUN+="${pkgs.coreutils}/bin/chown 1000:1000 '/sys/class/leds/%k/multi_intensity'"
    SUBSYSTEM=="leds", RUN+="${pkgs.coreutils}/bin/chown 1000:1000 '/sys/class/leds/%k/speed'"

    # Controller support — uinput access for InputPlumber controller emulation
    KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"

    # MSI Claw HID device access (vendor ID 0db0)
    SUBSYSTEM=="usb", ATTRS{idVendor}=="0db0", MODE="0660", TAG+="uaccess"
    KERNEL=="hidraw*", ATTRS{idVendor}=="0db0", MODE="0660", TAG+="uaccess"
  '';

  # ══════════════════════════════════════════════════════════════
  # KDE / Plasma handheld configs (from CachyOS etc/xdg/*)
  # ══════════════════════════════════════════════════════════════

  # Flat pointer acceleration (from kcminputrc)
  environment.etc."xdg/kcminputrc".text = ''
    [Libinput][Defaults]
    PointerAccelerationProfile=1
  '';

  # Virtual keyboard + Xwayland EIS (from kwinrc)
  environment.etc."xdg/kwinrc".text = ''
    [Wayland]
    InputMethod[$e]=/usr/share/applications/org.kde.plasma.keyboard.desktop
    VirtualKeyboardEnabled=true
    [Xwayland]
    XwaylandEisNoPrompt=true
  '';

  # Power management for handheld (from powerdevilrc)
  environment.etc."xdg/powerdevilrc".text = ''
    [AC][Display]
    LockBeforeTurnOffDisplay=true

    [AC][SuspendAndShutdown]
    AutoSuspendAction=0
    PowerButtonAction=1

    [Battery][Display]
    DimDisplayIdleTimeoutSec=60
    LockBeforeTurnOffDisplay=true
    TurnOffDisplayIdleTimeoutSec=60

    [Battery][SuspendAndShutdown]
    AutoSuspendIdleTimeoutSec=300
    PowerButtonAction=1

    [LowBattery][Display]
    LockBeforeTurnOffDisplay=true
    TurnOffDisplayIdleTimeoutSec=60

    [LowBattery][SuspendAndShutdown]
    PowerButtonAction=1
  '';

  # Vapor theme, disable single-click (from kdeglobals)
  environment.etc."xdg/kdeglobals".text = ''
    [KDE]
    LookAndFeelPackage=com.valve.vapor.desktop
    SingleClick=false

    [KDE Action Restrictions][$i]
    action/switch_user=false
    action/start_new_session=false
    action/lock_screen=false

    [KDE Control Module Restrictions][$i]
    kcm_plasmalogin=false

    [Desktop Entry]
    DefaultProfile=Vapor.profile
  '';
}
