{
  lib,
  pkgs,
  ...
}: {
  # hyprshell — GTK4 Alt-Tab window switcher with thumbnails.
  # Only switch mode is enabled; omitting `windows.overview` also drops its
  # launcher (DMS already owns the launcher).
  #
  # The daemon registers its own Alt+Tab / Alt+Shift+Tab binds over Hyprland's
  # Lua IPC (needs Hyprland >= 0.57), replacing the `cycle_next` binds in
  # lua/keybinds.lua in place. Those stay as the fallback: if the daemon is
  # stopped, `hyprctl reload` brings plain cycle_next back.
  services.hyprshell = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    enable = true;
    settings = {
      version = 4;
      windows.switch = {
        modifier = "alt";
        # Matches the old cycle_next behaviour (same workspace only).
        filter_by = ["current_workspace"];
      };
    };
  };
}
