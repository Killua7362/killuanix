{
  programs.dank-material-shell.settings = {
    # ---- Theme & matugen ----
    currentThemeName = "dynamic";
    currentThemeCategory = "dynamic";
    customThemeFile = "";
    registryThemeVariants = {};
    matugenScheme = "scheme-content";
    runUserMatugenTemplates = true;
    matugenTargetMonitor = "";

    # ---- Colors / transparency / shape ----
    popupTransparency = 1;
    widgetBackgroundColor = "sch";
    widgetColorMode = "default";
    controlCenterTileColorMode = "primary";
    buttonColorMode = "primary";

    # ---- Per-compositor layout overrides (-1 = use compositor default) ----
    niriLayoutGapsOverride = -1;
    niriLayoutRadiusOverride = -1;
    niriLayoutBorderSize = -1;
    hyprlandLayoutGapsOverride = -1;
    hyprlandLayoutRadiusOverride = -1;
    hyprlandLayoutBorderSize = -1;
    mangoLayoutGapsOverride = -1;
    mangoLayoutRadiusOverride = -1;
    mangoLayoutBorderSize = -1;

    # ---- Shape / borders ----
    radiusStrength = 38; # global corner rounding (v23+, replaced cornerRadius = 12)
    blurBorderEnabled = false;
    blurBorderSeeded = false;

    # ---- Animations ----
    motionDuration = 0; # 0 = default speed (replaced animationSpeed / *AnimationSpeed keys)
    enableRippleEffects = true;
    modalDarkenBackground = true;

    # ---- Wallpaper visuals ----
    wallpaperFillMode = "Fill";
    blurredWallpaperLayer = false;
    blurWallpaperOnOverview = false;

    # ---- Night mode (toggle only; schedule lives in `session`) ----
    nightModeEnabled = false;
  };
}
