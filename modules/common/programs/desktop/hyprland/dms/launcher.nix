{
  programs.dank-material-shell.settings = {
    # Launcher button logo: options of the launcherButton entry in bar.nix
    # barConfigs (v52). Usage histories live in DMS cache.json, not here.

    # ---- DankLauncher v2 ----
    dankLauncherV2Size = "compact"; # compact | normal | large
    dankLauncherV2BorderEnabled = false;
    dankLauncherV2BorderThickness = 2;
    dankLauncherV2BorderColor = "primary";
    dankLauncherV2ShowFooter = true;
    dankLauncherV2UnloadOnClose = false;

    # ---- View modes for launcher / spotlight / pickers ----
    browserPickerViewMode = "grid";
    appPickerViewMode = "grid";
    sortAppsAlphabetically = false;
    appLauncherGridColumns = 4;

    # ---- Per-section view-mode overrides (keyed by section id) ----
    spotlightSectionViewModes = {};
    appDrawerSectionViewModes = {};

    # ---- Overview ----
    closeOverviewOnWindowFocus = true; # any overview-capable compositor (was spotlightCloseNiriOverview)
    niriOverviewOverlayEnabled = true;
    # overviewRows = 2;
    # overviewColumns = 5;
    # overviewScale = 0.16;
  };
}
