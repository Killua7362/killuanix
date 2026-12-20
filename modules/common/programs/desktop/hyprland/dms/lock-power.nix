{
  hostName ? null,
  ...
}: {
  programs.dank-material-shell.settings = {
    # ---- Lock screen layout / widgets ----
    lockScreenShowPowerActions = true;
    lockScreenShowProfileImage = true;
    lockScreenPowerOffMonitorsOnLock = false;
    lockScreenActiveMonitor = "all"; # "all" | monitor name
    lockScreenInactiveColor = "#000000";
    # Lock-screen widgets (v52: replaced lockScreenShow{Time,Date,PasswordField,
    # SystemIcons,MediaPlayer} / lockScreenNotificationMode). Per-widget config inside.
    lockScreenWidgetInstances = [
      {
        id = "lock_clock";
        widgetType = "desktopClock";
        enabled = true;
        config = {
          displayPreferences = ["all"];
          syncPositionAcrossScreens = true;
          style = "expressive";
          transparency = 0;
          weight = 0;
          twoTone = true;
          showDate = false;
          showDigitalSeconds = false;
          showAnalogNumbers = false;
          showAnalogSeconds = true;
          autoPosition = true;
          colorMode = "default";
          customColor = "#ffffff";
        };
      }
      {
        id = "lock_date";
        widgetType = "lockDate";
        enabled = true;
        config = {
          displayPreferences = ["all"];
          syncPositionAcrossScreens = true;
          format = "short";
          colorMode = "default";
          customColor = "#ffffff";
        };
      }
      {
        id = "lock_auth";
        widgetType = "lockAuth";
        enabled = true;
        config = {
          displayPreferences = ["all"];
          syncPositionAcrossScreens = true;
          style = "expressive";
          profileVisibility = "always";
          passwordVisibility = "always";
        };
      }
      {
        id = "lock_notifications";
        widgetType = "lockNotifications";
        enabled = false;
        config = {
          displayPreferences = ["all"];
          syncPositionAcrossScreens = true;
          mode = 2;
        };
      }
      {
        id = "lock_status";
        widgetType = "lockStatus";
        enabled = true;
        config = {
          displayPreferences = ["all"];
          syncPositionAcrossScreens = true;
          showMediaPlayer = true;
          showWeather = true;
          background = false;
        };
      }
      {
        id = "lock_power";
        widgetType = "lockPower";
        enabled = true;
        config = {
          displayPreferences = ["all"];
          syncPositionAcrossScreens = true;
          shape = "round";
        };
      }
    ];
    lockAtStartup = false;

    # ---- Auth methods on lock screen ----
    enableFprint = false;
    maxFprintTries = 15;
    enableU2f = false;
    u2fMode = "or"; # "or" = u2f OR password, "and" = both required

    # ---- Idle / fade-to-lock ----
    # Lock (via DMS, gated by loginctlLockIntegration below) before the system
    # suspends, so any suspend sleeps locked — including chrollo's power-button
    # short press (HandlePowerKey=suspend, chrollo/power.nix). SessionService
    # registers this with the DMS backend as a delay inhibitor on PrepareForSleep.
    lockBeforeSuspend = true;
    loginctlLockIntegration = true;
    fadeToLockEnabled = true;
    fadeToLockGracePeriod = 5;
    fadeToDpmsEnabled = true;
    fadeToDpmsGracePeriod = 5;

    # ---- Power profile timeouts (seconds; 0 = disabled) ----
    acMonitorTimeout = 0;
    acLockTimeout = 0;
    acSuspendTimeout = 0;
    acSuspendBehavior = 0; # SettingsData.SuspendBehavior enum
    # Auto-switch profile on charger plug/unplug (DMS BatteryService
    # onIsPluggedInChanged). Enum: ""=don't change, "0"=power-saver,
    # "1"=balanced, "2"=performance. Only fires on the AC-state *event*, so a
    # manual pick in the battery popout persists until the next plug/unplug.
    # chrollo only (laptop); killua keeps "" so its handheld power tooling
    # (hhd/TDP) stays the sole profile authority.
    acProfileName =
      if hostName == "chrollo"
      then "2" # performance on AC
      else "";
    batteryMonitorTimeout = 0;
    batteryLockTimeout = 0;
    batterySuspendTimeout = 0;
    batterySuspendBehavior = 0;
    batteryProfileName =
      if hostName == "chrollo"
      then "1" # balanced on battery
      else "";
    batteryChargeLimit = 100;

    # ---- Power menu ----
    powerActionConfirm = true;
    powerActionHoldDuration = 0.5;
    powerMenuActions = [
      "reboot"
      "logout"
      "poweroff"
      "lock"
      "suspend"
      "restart"
    ];
    powerMenuDefaultAction = "logout";
    powerMenuGridLayout = false;
    customPowerActionLock = "";
    customPowerActionLogout = "";
    customPowerActionSuspend = "";
    customPowerActionHibernate = "";
    customPowerActionReboot = "";
    customPowerActionPowerOff = "";

    # ---- System updater widget ----
    updaterUseCustomCommand = false;
    updaterCustomCommand = "";
    updaterTerminalAdditionalParams = "";
  };
}
