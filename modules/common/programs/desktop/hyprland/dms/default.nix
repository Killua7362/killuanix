{
  config,
  pkgs,
  lib,
  inputs,
  ...
}: {
  imports = [
    ./theme.nix
    ./bar.nix
    ./control-center.nix
    ./dock.nix
    ./launcher.nix
    ./greeter.nix
    ./notifications.nix
    ./lock-power.nix
    ./theming-templates.nix
    ./fonts-sounds.nix
    ./display.nix
    ./misc.nix
  ];

  programs.dank-material-shell = {
    enable = true;

    # dms flake's package output. The `dms` input follows our nixpkgs (see
    # flake.nix), so this builds dms-shell + its embedded dux-qt-runtime
    # (Quickshell fork, C++/Qt) against OUR Qt — required: a Qt version skew
    # vs the system's qt6ct/Kvantum plugins segfaults the shell at startup.
    package = inputs.dms.packages.${pkgs.stdenv.hostPlatform.system}.dms-shell;

    # ---- Module-level options (commented = upstream defaults; uncomment to override) ----
    # Source: ${dms}/distro/nix/options.nix and ${dms}/distro/nix/home.nix
    # Run DMS as a systemd user service (Restart= via the wayland target) instead
    # of an exec-once scope, so it self-heals after a Wayland object-registry
    # desync — the `wl_display: error 0: invalid object` death that HDMI hotplug
    # flaps trigger across every client (see hyprland/CLAUDE.md Monitors). An
    # exec-once scope stays dead; the service respawns in seconds. NOTE: the
    # matching `uwsm app -- dms run` in lua/execs.lua is removed so DMS launches
    # exactly once (service, not scope) — do not re-add it.
    systemd = {
      enable = true;
      restartIfChanged = true;
      # No `target` sub-option exists upstream (options.nix only defines
      # enable + restartIfChanged); home.nix wires the wanted-by target itself.
    };
    # dgop.package = pkgs.dgop;
    # quickshell.package = inputs.dms.packages.${pkgs.system}.quickshell; # default: built from DMS source
    # enableSystemMonitoring = true;
    # enableVPN = true;
    # enableDynamicTheming = true;
    # enableAudioWavelength = true;
    # enableCalendarEvents = true;
    # enableClipboardPaste = true;
    # managePluginSettings = true; # auto-true when any plugin sets `settings = { ... }`

    # ---- Clipboard daemon config (~/.config/dms/clsettings.json) ----
    # Source: ${dms}/core/internal/server/clipboard/types.go (Config + DefaultConfig)
    # Only written when non-empty; values shown are upstream defaults.
    # clipboardSettings = {
    #   maxHistory = 100;
    #   maxEntrySize = 5242880; # 5 MiB
    #   autoClearDays = 0; # 0 = never
    #   clearAtStartup = false;
    #   disabled = false;
    #   maxPinned = 25;
    # };

    # ---- Session state (~/.local/state/dms/session.json) ----
    # Source: ${dms}/quickshell/Common/SessionData.qml. Most fields are runtime UI
    # state and are rarely worth pinning; weather/night-mode/wallpaper paths are
    # the typical exceptions. Only set the keys you actually want managed.
    # session = {
    #   isLightMode = false;
    #   doNotDisturb = false;
    #
    #   # Wallpaper
    #   wallpaperPath = "";
    #   perMonitorWallpaper = false;
    #   monitorWallpapers = {};
    #   perModeWallpaper = false;
    #   wallpaperPathLight = "";
    #   wallpaperPathDark = "";
    #   monitorWallpapersLight = {};
    #   monitorWallpapersDark = {};
    #   monitorWallpaperFillModes = {};
    #   wallpaperTransition = "fade"; # none|fade|wipe|disc|stripes|"iris bloom"|pixelate|portal
    #   includedTransitions = ["fade" "wipe" "disc" "stripes" "iris bloom" "pixelate" "portal"];
    #   wallpaperCyclingEnabled = false;
    #   wallpaperCyclingMode = "interval";
    #   wallpaperCyclingInterval = 300;
    #   wallpaperCyclingTime = "06:00";
    #   monitorCyclingSettings = {};
    #
    #   # Night mode
    #   nightModeEnabled = false;
    #   nightModeTemperature = 4500;
    #   nightModeHighTemperature = 6500;
    #   nightModeAutoEnabled = false;
    #   nightModeAutoMode = "time"; # time|location
    #   nightModeStartHour = 18;
    #   nightModeStartMinute = 0;
    #   nightModeEndHour = 6;
    #   nightModeEndMinute = 0;
    #   latitude = 0.0;
    #   longitude = 0.0;
    #   nightModeUseIPLocation = false;
    #   nightModeLocationProvider = "";
    #
    #   # Auto theme mode (light/dark schedule)
    #   themeModeAutoEnabled = false;
    #   themeModeAutoMode = "time";
    #   themeModeStartHour = 18;
    #   themeModeStartMinute = 0;
    #   themeModeEndHour = 6;
    #   themeModeEndMinute = 0;
    #   themeModeShareGammaSettings = true;
    #
    #   # Misc state
    #   pinnedApps = [];
    #   barPinnedApps = [];
    #   dockLauncherPosition = 0;
    #   hiddenTrayIds = [];
    #   trayItemOrder = [];
    #   recentColors = [];
    #   showThirdPartyPlugins = false;
    #   launchPrefix = "";
    #
    #   # Brightness / GPU
    #   lastBrightnessDevice = "";
    #   brightnessExponentialDevices = {};
    #   brightnessUserSetValues = {};
    #   brightnessExponentValues = {};
    #   selectedGpuIndex = 0;
    #   nvidiaGpuTempEnabled = false;
    #   nonNvidiaGpuTempEnabled = false;
    #   enabledGpuPciIds = [];
    #
    #   # Network / weather
    #   wifiDeviceOverride = "";
    #   weatherHourlyDetailed = true;
    #   weatherLocation = "New York, NY";
    #   weatherCoordinates = "40.7128,-74.0060";
    #
    #   # Apps / launcher
    #   hiddenApps = [];
    #   appOverrides = {};
    #   searchAppActions = true;
    #   launcherLastMode = "all";
    #   appDrawerLastMode = "apps";
    #   niriOverviewLastMode = "apps";
    #
    #   # VPN / audio device pins
    #   vpnLastConnected = "";
    #   deviceMaxVolumes = {};
    #   hiddenOutputDeviceNames = [];
    #   hiddenInputDeviceNames = [];
    #
    #   configVersion = 3;
    # };
  };

  # Plugin schema:
  #   programs.dank-material-shell.plugins.<name> = {
  #     enable = true;            # default true
  #     src = <package or path>;  # required
  #     settings = { ... };       # optional; written when managePluginSettings is on
  #   };
  # Example (from upstream README):
  # programs.dank-material-shell.plugins.DockerManager = {
  #   src = pkgs.fetchFromGitHub {
  #     owner = "LuckShiba";
  #     repo = "DmsDockerManager";
  #     rev = "v1.2.0";
  #     sha256 = "sha256-VoJCaygWnKpv0s0pqTOmzZnPM922qPDMHk4EPcgVnaU=";
  #   };
  # };
  programs.dank-material-shell.plugins.leaderHud = {
    enable = true;
    src = ../../qml/leader-hud;
  };

  # Upstream community/first-party plugins now come from the dms-plugin-registry
  # homeModule (flake input `dms-plugin-registry`), which registers every plugin
  # in the registry disabled-by-default and supplies `src` (daily-updated pin in
  # our flake.lock). We just flip `.enable` and add `settings`. No manual
  # fetchFromGitHub rev/sha to bump anymore — `nix flake update dms-plugin-registry`
  # bumps all of them at once. (leaderHud above stays local — not in the registry.)
  programs.dank-material-shell.plugins.dankActions = {
    enable = true;
    settings = {
      # uwsm widget removed — its uuctl action now lives on the Super+U keybind
      # (hyprland/lua/keybinds.lua).
      variants = [
        {
          icon = "⌨️";
          displayText = "";
          displayCommand = "";
          clickCommand = "sh ${config.home.homeDirectory}/killuanix/DotFiles/scripts/v1/wvkbd-toggle.sh";
          middleClickCommand = "";
          rightClickCommand = "";
          updateInterval = 0;
          showIcon = true;
          showText = true;
          id = "variant_wvkbd";
          name = "On screen keyboard";
        }
        # Colemak <-> QWERTY toggle for chrollo's keyd-remapped internal keyboard.
        # `kbd-layout` is a NixOS package defined in chrollo/configuration.nix
        # (absent on other hosts — the pill is only placed on chrollo, bar.nix).
        # Text = current layout; click re-runs displayCommand after toggling.
        {
          icon = "";
          displayText = "";
          displayCommand = "/run/current-system/sw/bin/kbd-layout status";
          clickCommand = "/run/current-system/sw/bin/kbd-layout toggle";
          middleClickCommand = "";
          rightClickCommand = "";
          updateInterval = 5;
          showIcon = false;
          showText = true;
          id = "variant_kbdlayout";
          name = "Keyboard layout (Colemak/QWERTY)";
        }
      ];
    };
  };

  programs.dank-material-shell.plugins.dankHooks.enable = true;

  programs.dank-material-shell.plugins.dankPomodoroTimer.enable = true;

  # Remaining AvengeMedia/dms-plugins first-party plugins (dankBatteryAlerts gone upstream).
  # dankBatteryAlerts: dropped from dms-plugin-registry (no src → eval error).
  # programs.dank-material-shell.plugins.dankBatteryAlerts.enable = true;
  programs.dank-material-shell.plugins.dankClight.enable = true;
  programs.dank-material-shell.plugins.dankDesktopWeather.enable = true;
  programs.dank-material-shell.plugins.dankGifSearch.enable = true;
  programs.dank-material-shell.plugins.dankHyprlandWindows.enable = true;
  programs.dank-material-shell.plugins.dankKDEConnect.enable = true;
  programs.dank-material-shell.plugins.dankLauncherKeys.enable = true;
  programs.dank-material-shell.plugins.dankNotepadModule.enable = true;
  programs.dank-material-shell.plugins.dankStickerSearch.enable = true;

  # Both files are rewritten by DMS at runtime, so HM would otherwise refuse to
  # overwrite them on activation. plugin_settings.json is owned by the upstream
  # module (auto-active because dankActions ships `settings = { variants = … }`,
  # which flips `managePluginSettings` on); per-plugin `enabled` is derived from
  # each plugin's `enable` flag.
  #
  # Writable copies instead of read-only store symlinks, so the DMS Settings UI
  # can save. The nix-generated JSON is linked to ~/.config/dms/.nix/<file>
  # (reference = last applied nix version); the real ~/.config/dms/<file> is a
  # normal writable copy. Per file, on every activation:
  #   - nix declaration unchanged     -> live file left alone (UI edits kept)
  #   - nix changed, live == old nix  -> live replaced with new nix JSON
  #   - nix changed, live differs     -> live backed up to <file>.bak-<timestamp>
  #                                      (newest 5 kept), warning printed, then
  #                                      replaced with new nix JSON. Never blocks.
  # No hard "clobber" failure: DMS rewrites settings.json itself (schema
  # migration, dropping default-valued keys, runtime-seeded state), so "live
  # differs" can't distinguish Settings-UI edits from DMS's own writes.
  # Compared semantically (jq -S: key order / whitespace ignored).
  xdg.configFile."dms/settings.json" = {
    target = lib.mkForce "dms/.nix/settings.json";
    force = lib.mkForce true;
  };
  xdg.configFile."dms/plugin_settings.json" = {
    target = lib.mkForce "dms/.nix/plugin_settings.json";
    force = lib.mkForce true;
  };

  # Runs before HM writes anything, while ~/.config/dms/.nix/ still points at
  # the previously applied nix JSON. Decides which files to refresh (dmsRefresh,
  # consumed by dmsWritableSettings below — same activation script, so the
  # shell variable carries over) and backs up live files that would be lost.
  home.activation.dmsCheckClobber = let
    src = f: config.xdg.configFile."dms/${f}".source;
  in
    lib.hm.dag.entryBefore ["writeBoundary"] ''
      dmsDir="${config.xdg.configHome}/dms"
      jq=${pkgs.jq}/bin/jq
      dmsRefresh=""
      dmsTs=$(date +%Y%m%d-%H%M%S)
      for pair in "settings.json:${src "settings.json"}" "plugin_settings.json:${src "plugin_settings.json"}"; do
        f="''${pair%%:*}"; new="''${pair#*:}"
        live="$dmsDir/$f"; old="$dmsDir/.nix/$f"
        # No writable copy yet (missing, or still an old HM symlink): just install.
        if [ ! -f "$live" ] || [ -L "$live" ]; then dmsRefresh="$dmsRefresh $f"; continue; fi
        # Declaration unchanged since last switch: leave live (and UI edits) alone.
        if [ -e "$old" ] && [ "$($jq -S . "$old")" = "$($jq -S . "$new")" ]; then continue; fi
        livej=$($jq -S . "$live" 2>/dev/null || true)
        # Already equal to the new declaration: nothing to do.
        [ "$livej" = "$($jq -S . "$new")" ] && continue
        dmsRefresh="$dmsRefresh $f"
        # Live equals the previously applied nix JSON: plain refresh, nothing lost.
        if [ -e "$old" ] && [ "$livej" = "$($jq -S . "$old")" ]; then continue; fi
        bak="$live.bak-$dmsTs"
        run cp "$live" "$bak"
        warnEcho "DMS $f differs from the last applied nix version (Settings-UI edits and/or DMS's own rewrites)."
        warnEcho "  Replacing with the new nix version; previous file saved to $bak"
        warnEcho "  compare:  diff <(jq -S . $bak) <(jq -S . $live)"
        # Keep only the newest 5 backups of this file.
        if [ -z "''${DRY_RUN:-}" ]; then
          ls -1t "$live".bak-* 2>/dev/null | tail -n +6 | xargs -r rm -f
        fi
      done
    '';

  home.activation.dmsWritableSettings = lib.hm.dag.entryAfter ["linkGeneration"] ''
    for f in $dmsRefresh; do
      run rm -f "$dmsDir/$f"
      run install -m 644 "$dmsDir/.nix/$f" "$dmsDir/$f"
      verboseEcho "dms: $f updated from nix"
    done
  '';

  # Qt caches compiled QML by source path. Plugin paths are stable across
  # store generations (~/.config/dms/plugins/<id>/Foo.qml),
  # so a content change can be masked by a stale .qmlc. Bust on every
  # activation — cheap, idempotent.
  home.activation.dmsQmlcacheBust = lib.hm.dag.entryAfter ["writeBoundary"] ''
    rm -rf "$HOME/.cache/quickshell/qmlcache"
  '';
}
