{
  programs.dank-material-shell.settings = {
    # Status icons on the bar's control-center button: options of the
    # controlCenterButton entry in bar.nix barConfigs (v52).
    # Privacy indicator: privacyIndicator widget, not configured.

    # ---- Tiles / sliders inside the control center popup ----
    # Grid layout: `controlCenterColumns` columns; each tile spans w x h cells
    # (`small` = compact icon tile). Header row = user card + settings/lock/power.
    controlCenterColumns = 8;
    controlCenterWidgets = [
      {
        id = "user";
        enabled = true;
        w = 5;
        h = 1;
      }
      {
        id = "settings";
        enabled = true;
        w = 1;
        h = 1;
        small = true;
      }
      {
        id = "lock";
        enabled = true;
        w = 1;
        h = 1;
        small = true;
      }
      {
        id = "power";
        enabled = true;
        w = 1;
        h = 1;
        small = true;
      }
      {
        enabled = true;
        id = "volumeSlider";
        w = 4;
        h = 1;
      }
      {
        enabled = true;
        id = "brightnessSlider";
        w = 4;
        h = 1;
      }
      {
        enabled = true;
        id = "wifi";
        w = 4;
        h = 1;
      }
      {
        enabled = true;
        id = "bluetooth";
        w = 4;
        h = 1;
      }
      {
        enabled = true;
        id = "audioOutput";
        w = 4;
        h = 1;
      }
      {
        enabled = true;
        id = "audioInput";
        w = 4;
        h = 1;
      }
      {
        enabled = true;
        id = "nightMode";
        w = 4;
        h = 1;
      }
      {
        enabled = true;
        id = "darkMode";
        w = 4;
        h = 1;
      }
      {
        id = "edit";
        enabled = true;
        w = 1;
        h = 1;
        small = true;
      }
      {
        id = "runningApps";
        enabled = true;
        w = 4;
        h = 1;
        small = true;
        col = 0;
        row = 6;
      }
    ];
  };
}
