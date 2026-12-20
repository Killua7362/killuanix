{
  programs.dank-material-shell.settings = {
    # ---- Docks (one entry per dock; v52 replaced the old top-level dock*/showDock keys) ----
    # Disabled (`enabled = false`); flip it to bring the bottom dock back.
    dockConfigs = [
      {
        id = "dock";
        name = "Dock";
        enabled = false;
        screenPreferences = ["all"];
        showOnLastDisplay = true;
        position = 1;
        mode = "compact";
        middleClickAction = "close";
        taskbarAlign = "center";
        widgetExpansion = "popout";
        iconSize = 40;
        spacing = 4;
        itemSpacing = 4;
        margin = 0;
        notch = false;
        bottomGap = 0;
        transparency = 1;
        followInterfaceStyle = true;
        autoHide = false;
        smartAutoHide = false;
        useOverlayLayer = false;
        editOnRightClick = false;
        showEditWidgetsInContextMenu = true;
        showOnFullscreen = false;
        openOnOverview = false;
        groupByApp = false;
        separatePinnedAndRunningApps = false;
        showRunningApps = true;
        restoreSpecialWorkspaceOnClick = false;
        isolateDisplays = false;
        indicatorStyle = "circle";
        borderEnabled = false;
        borderColor = "surfaceText";
        borderOpacity = 1;
        borderThickness = 1;
        launcherEnabled = false;
        launcherLogoMode = "apps";
        launcherLogoCustomPath = "";
        launcherLogoColorOverride = "";
        launcherLogoSizeOffset = 0;
        launcherLogoBrightness = 0.5;
        launcherLogoContrast = 1;
        maxVisibleApps = 0;
        maxVisibleRunningApps = 0;
        showOverflowBadge = true;
        showTrash = false;
        trashFileManager = "default";
        trashCustomCommand = "";
        magnification = false;
        magnificationScale = 130;
        magnificationProfile = "parabolic";
        magnificationExpand = false;
        order = [];
        widgets = [
          {
            id = "dock_launcher";
            widgetId = "dockLauncher";
            enabled = true;
          }
          {
            id = "dock_apps";
            widgetId = "appsDock";
            enabled = true;
          }
          {
            id = "dock_trash";
            widgetId = "dockTrash";
            enabled = true;
          }
        ];
      }
    ];
  };
}
