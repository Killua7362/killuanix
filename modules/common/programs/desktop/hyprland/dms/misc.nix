{
  programs.dank-material-shell.settings = {
    # ---- Time / date / weather units ----
    use24HourClock = false;
    showSeconds = false;
    padHours12Hour = false;
    useFahrenheit = false;
    windSpeedUnit = "kmh"; # kmh | mph | ms | knots
    weatherEnabled = true;
    useAutoLocation = false;
    weatherLocation = "Sirsi, 581401";
    weatherCoordinates = "14.6192362,74.8388611";
    clockDateFormat = ""; # "" = locale default
    lockDateFormat = "";

    # ---- Network preference ----
    networkPreference = "wifi"; # auto | wifi | wired

    # ---- Persisted user-launch prefix (e.g. firejail / box) ----
    launchPrefix = "uwsm-app -- ";

    # ---- Clipboard popup ----
    clipboardEnterToPaste = false;

    # ---- GPU monitor target ----
    selectedGpuIndex = 0;
    enabledGpuPciIds = [];

    # Pinned device rules (*DevicePins / wifiNetworkPins) moved to DMS's
    # session.json (machine state) — set via `session` in default.nix if needed.

    # ---- Plugins ----
    builtInPluginSettings = {};
    launcherPluginVisibility = {};
    launcherPluginOrder = [];

    # No `configVersion`: DMS treats an unversioned (nix-generated) file as
    # authored in the current schema and skips migration. This config targets
    # schema 52 (dms 2.2). Re-port when a DMS bump changes the schema.
  };
}
