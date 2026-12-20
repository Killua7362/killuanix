{
  programs.dank-material-shell.settings = {
    # ---- Display naming / per-monitor preferences ----
    displayNameMode = "system"; # system | model | port | custom
    screenPreferences = {};
    showOnLastDisplay = {};

    # ---- Saved display profiles (docked / undocked / etc.) ----
    displayProfiles = {};
    displayProfileAutoSelect = false;
    displayShowDisconnected = false;
    displaySnapToEdge = true;

    # ---- Desktop widgets (clock / system monitor / ... are desktopWidgetInstances
    # entries; the old desktopClock*/systemMonitor* keys are gone). Positions and
    # grid settings are machine state in DMS's session.json. ----
    desktopWidgetInstances = [];
    desktopWidgetGroups = [];
  };
}
