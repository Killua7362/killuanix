{
  lib,
  hostName ? null,
  ...
}: {
  programs.dank-material-shell.settings = {
    # ---- Top-bar widgets: visibility/placement/per-widget options are in barConfigs below ----
    showCpuTemp = true;
    showGpuTemp = true;

    # ---- Bar behavior ----
    barElevationEnabled = false; # M3 elevation shadow under the bar
    appIdSubstitutions = [];
    centeringMode = "index";

    # ---- Music widget visuals ----
    scrollTitleEnabled = true;
    audioVisualizerEnabled = true;
    audioWheelScrollAmount = 5;

    # ---- Workspace switcher widget (rest of its options: barConfigs workspaceSwitcher entry) ----
    workspaceNameIcons = {};

    # ---- Bar instances (one bar per entry; per-bar layout/style/behavior) ----
    barConfigs = [
      {
        id = "default";
        name = "Main Bar";
        enabled = true;
        position = 0;
        screenPreferences = ["all"];
        showOnLastDisplay = true;
        # v52 schema: per-widget options live inside each widget object (the old
        # top-level show*/workspace*/launcherLogo*/clockCompactMode/... keys are gone).
        leftWidgets = [
          {
            id = "launcherButton";
            enabled = true;
            launcherLogoMode = "apps";
            launcherLogoCustomPath = "";
            launcherLogoColorOverride = "";
            launcherLogoBrightness = 0.5;
            launcherLogoContrast = 1;
            launcherLogoSizeOffset = 0;
          }
          {
            id = "workspaceSwitcher";
            enabled = true;
            showWorkspaceIndex = false;
            showWorkspaceName = false;
            showWorkspacePadding = false;
            showWorkspaceApps = true;
            workspaceDragReorder = true;
            maxWorkspaceIcons = 3;
            workspaceAppIconSizeOffset = 0;
            groupWorkspaceApps = true;
            workspaceFollowFocus = false;
            showOccupiedWorkspacesOnly = false;
            reverseScrolling = false;
            dwlShowAllTags = false;
            workspaceColorMode = "default";
            workspaceOccupiedColorMode = "none";
            workspaceUnfocusedColorMode = "default";
            workspaceUrgentColorMode = "default";
            workspaceFocusedBorderEnabled = false;
            workspaceFocusedBorderColor = "primary";
            workspaceFocusedBorderThickness = 2;
          }
          {
            id = "focusedWindow";
            enabled = true;
            focusedWindowShowAppName = true;
          }
        ];
        centerWidgets = [
          {
            id = "clock";
            enabled = true;
            clockCompactMode = false;
          }
        ];
        rightWidgets =
          [
            {
              id = "leaderHud";
              enabled = true;
            }
          ]
          # On-screen keyboard toggle (wvkbd) only on the handheld — chrollo has a
          # physical keyboard, so the button is just an empty pill there.
          ++ lib.optionals (hostName == "killua") [
            {
              id = "dankActions:variant_wvkbd";
              enabled = true;
            }
          ]
          # Colemak <-> QWERTY toggle — chrollo only (keyd Colemak on the
          # internal keyboard; `kbd-layout` lives in chrollo/configuration.nix).
          ++ lib.optionals (hostName == "chrollo") [
            {
              id = "dankActions:variant_kbdlayout";
              enabled = true;
            }
          ]
          # CPU / memory pills are "sysmon" widgets with a metrics list (v49+).
          ++ [
            "systemTray"
            {
              enabled = true;
              id = "sysmon";
              popout = "processes";
              metrics = [
                {
                  device = "cpu";
                  vals = ["usage"];
                }
              ];
            }
            {
              enabled = true;
              id = "sysmon";
              popout = "processes";
              metrics = [
                {
                  device = "memory";
                  vals = ["used"];
                }
              ];
            }
            "notificationButton"
            "battery"
            {
              id = "controlCenterButton";
              enabled = true;
              showNetworkIcon = true;
              showVpnIcon = true;
              showBluetoothIcon = true;
              showAudioIcon = true;
              showAudioPercent = false;
              showMicIcon = false;
              showMicPercent = true;
              showBrightnessIcon = false;
              showBrightnessPercent = false;
              showBatteryIcon = false;
              showPrinterIcon = false;
              showScreenSharingIcon = true;
            }
          ];
        # Flush (docked) on every workspace. Without this the bar floats (spacing gap +
        # rounded corners) and only flattens when maximizeDetection sees a maximized window.
        attachToScreenEdge = true;
        spacing = 4;
        innerPadding = 4;
        bottomGap = 0;
        transparency = 1;
        widgetTransparency = 1;
        squareCorners = false;
        noBackground = false;
        maximizeWidgetIcons = false;
        maximizeWidgetText = false;
        widgetPadding = 8;
        gothCornersEnabled = false;
        gothCornerRadiusOverride = false;
        gothCornerRadiusValue = 12;
        borderEnabled = false;
        borderColor = "surfaceText";
        borderOpacity = 1;
        borderThickness = 1;
        widgetOutlineEnabled = false;
        widgetOutlineColor = "primary";
        widgetOutlineOpacity = 1;
        widgetOutlineThickness = 1;
        fontScale = 1;
        iconScale = 1;
        autoHide = false;
        autoHideDelay = 250;
        showOnWindowsOpen = false;
        openOnOverview = false;
        visible = true;
        popupGapsAuto = true;
        popupGapsManual = 4;
        maximizeDetection = true;
        scrollEnabled = true;
        scrollXBehavior = "focusWindow"; # v52 name for the old "column" behavior
        scrollYBehavior = "workspace";
        shadowIntensity = 0;
        shadowOpacity = 60;
        shadowColorMode = "text";
        shadowCustomColor = "#000000";
        clickThrough = false;
        followInterfaceStyle = true; # bar style tracks the global interface style
        widgetFollowInterfaceStyle = true;
      }
    ];

    # dankBarFontScale = 1.0; # extra global font scale for bar widgets
  };
}
