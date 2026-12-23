# DankMaterialShell (`dms/`) — modular config

This folder configures `programs.dank-material-shell` (HM module from flake input
`dms = github:AvengeMedia/DankMaterialShell/stable`). It replaces the old single
`hyprland/dms.nix` file. Each topic file contributes a slice of
`programs.dank-material-shell.settings` (the JSON written to
`~/.config/dms/settings.json`); the Nix module system merges them
attribute-wise.

**Path change (2026-12):** upstream renamed the app (Dux Modular Shell) and moved config/state from `DankMaterialShell/` to `dms/` (`~/.config/dms`, `~/.local/state/dms`); the old `~/.config/DankMaterialShell` dir is no longer read or written by HM.

**Qt must match the system (2026-12-19):** `default.nix` sets `package = inputs.dms.packages.<sys>.dms-shell`, and the `dms` flake input **must** `follows = "nixpkgs"`. dms 2.x embeds `dux-qt-runtime` (the Quickshell fork that replaced the separate `quickshell` package upstream; `quickshell.package` option was removed). Without the follow, dms links the dms flake's own Qt (6.12.0) while `QT_QPA_PLATFORMTHEME_QT6=qt6ct` loads qt6ct/Kvantum built on our Qt (6.12.1) — two qtbase copies in one process → `QProxyStyle::standardPalette` infinite recursion → SIGSEGV crash loop, no bar. The wrapper's own `QT_PLUGIN_PATH` does **not** prevent this. Trade-off: the upstream binary cache `nix-cache.duxlabs.dev` (still in `nixConfig` + hosts' `nix.settings`, harmless) no longer hits — dms-shell + dux-qt-runtime build locally on each bump. Debug recipe: `coredumpctl info <pid>` for the stack, `/proc/<qs pid>/maps` to spot two `qtbase-*` paths.

`default.nix` owns everything outside the settings attrset: `enable`,
`systemd.enable = true` (DMS runs as a **systemd user service** — the wanted-by
target is wired by upstream `home.nix`; the only sub-options are `enable` +
`restartIfChanged`, there is no `target`), not a Hyprland exec-once scope — so it
auto-restarts after a Wayland object-registry desync; a monitor-hotplug flap
kills every client with `wl_display: invalid object` and an exec-once scope
would stay dead), the still-commented module-level option reference
(`enable*`, `quickshell.package`, `dgop.package`, `clipboardSettings`,
`session`), the plugin schema example, the `leaderHud` plugin wiring, and the
writable-settings wiring (see "Writable settings.json" below). DMS is **not** launched
from `lua/execs.lua` — removing the `uwsm app -- dms run` line there is what
keeps it single-launch.

**DMS is the polkit auth agent** (built-in `Services/PolkitService.qml`) on
chrollo + killua — `hyprpolkitagent` was removed 2026-12-22 (only one agent can
register per session; the two raced). Don't set `DMS_DISABLE_POLKIT=1` on the
`dms` unit unless another agent is brought back.

## Plugins

Two sources:

- **`dms-plugin-registry`** (flake input `dms-plugin-registry =
  github:AvengeMedia/dms-plugin-registry`) — its homeModule
  (`inputs.dms-plugin-registry.homeModules.default`, imported alongside the dms
  module in `flake.nix` archnix + `chrollo/home-manager/home.nix` +
  `killua/home.nix`) registers **all 238 registry plugins** with
  `enable = mkDefault false` and a prefetched `src`. To use one, just set
  `programs.dank-material-shell.plugins.<id>.enable = true;` (+ optional
  `settings`); do **not** set `src` (that conflicts with the registry's own
  `src` def). The `<id>` is the registry id (e.g. `dankActions`,
  `dankClight`) — last path segment of the install URL on
  https://danklinux.com/plugins. Currently enabled: 11 first-party
  `AvengeMedia/dms-plugins` (`dankActions` — with `settings.variants` —
  `dankClight`, `dankDesktopWeather`, `dankGifSearch`,
  `dankHooks`, `dankHyprlandWindows`, `dankKDEConnect`, `dankLauncherKeys`,
  `dankNotepadModule`, `dankPomodoroTimer`, `dankStickerSearch`; `dankBatteryAlerts` is commented out — dropped from the registry, its `src` became undefined). **Bumping** all
  registry plugins = `nix flake update dms-plugin-registry` (daily-updated
  upstream pin in `flake.lock`); no per-plugin rev/sha to maintain.
- **Local / out-of-registry** — set `src` manually (package or path). Only
  `leaderHud` (`src = ../../qml/leader-hud`) uses this; it's an in-repo QML
  plugin not in the registry.

## Writable settings.json (UI can save)

`settings.json` and `plugin_settings.json` are **real writable files**, not HM
store symlinks, so the DMS Settings UI can save. Mechanism (`default.nix`):
the upstream `xdg.configFile."dms/<f>"` entries are retargeted to
`~/.config/dms/.nix/<f>` (read-only reference copy of the nix-generated JSON),
and `home.activation.dmsWritableSettings` (after `linkGeneration`) copies it to
`~/.config/dms/<f>` with mode 644.

Per file, on every activation (`nix_switch`) — decided by
`home.activation.dmsCheckClobber` (`entryBefore ["writeBoundary"]`, nothing
written yet; `~/.config/dms/.nix/<f>` still = *previously applied* nix JSON,
new nix JSON = the store path embedded from `xdg.configFile.<f>.source`):

| nix declaration | live file | result |
|---|---|---|
| unchanged | anything | live left alone — UI edits kept |
| changed | == new nix | left alone |
| changed | == last-applied nix | replaced with new nix JSON |
| changed | differs from both | **backed up** to `<f>.bak-<timestamp>` (newest 5 kept), warning + `diff` command printed, then replaced |
| — | missing / still an HM symlink | installed from nix |

Never blocks the switch. Comparison is semantic (`jq -S`). The refresh list is
passed in shell var `dmsRefresh` to `home.activation.dmsWritableSettings`
(after `linkGeneration`; same activation script), which `install -m 644`s them.

**Why no hard "clobber" failure:** an earlier version failed the switch when
live ≠ last-applied nix, but DMS rewrites `settings.json` by itself (schema
migration, dropping keys equal to defaults, runtime-seeded state like
`dmsWindowsFloatingSeeded`), so that fired with zero Settings-UI edits. A
Settings-UI edit and a DMS self-rewrite are indistinguishable from outside.
To keep a UI tweak, port it into the topic `.nix` file — recover it from the
`.bak-*` file if a switch already replaced it.

## Schema version (configVersion)

The nix config is authored in DMS's **current** settings schema (52 as of
dms 2.2) and carries **no `configVersion`**: DMS's `migrateToVersion` skips
unversioned files ("nix-generated files … are authored against the current
format"). Before 2026-12-19 `misc.nix` pinned `configVersion = 5`, so DMS
migrated the old v5 layout on every load (top-level `show*` / `workspace*` /
`dock*` / `launcherLogo*` / `lockScreenShow*` / `controlCenterShow*` /
`desktopClock*` / `systemMonitor*` keys → per-widget objects in `barConfigs`,
`dockConfigs`, `lockScreenWidgetInstances`, `controlCenterWidgets`,
`desktopWidgetInstances`; `cornerRadius` → `radiusStrength`, `*AnimationSpeed`
→ `motionDuration`; pins / output settings / usage histories → `session.json` /
`cache.json`). The port was generated by running DMS's own migrator
(`Common/settings/SettingsStore.js` `migrateToVersion`, under node with
`Util.stripDefaults` disabled so explicit values survive) on the old JSON and
verified key-for-key against it.

**After a DMS bump that raises `settingsConfigVersion`** (`Common/SettingsData.qml`):
DMS would treat our unversioned file as current and silently ignore renamed
keys. Re-port: add `configVersion = <old>` temporarily, let DMS migrate (or run
its migrator), diff, update the topic files, drop `configVersion` again.

## Bar placement (floating vs flush)

`barConfigs[0].attachToScreenEdge = true` (Settings → Bar → Appearance →
Placement "Flush") keeps the bar docked on every workspace. With it `false` the
bar floats (`spacing` gap + rounded corners) and only flattens on workspaces
where `maximizeDetection` sees a maximized/fullscreen window — which looks like
"bar floats on ws1 but not ws2".

## Per-host bar widgets (`hostName` specialArg)

`bar.nix` is a **function** `{ lib, hostName ? null, ... }:` — the HM `hostName`
comes from `flake.nix` `extraSpecialArgs` (`"chrollo"` / `"killua"`; unset →
`null` for archnix). `barConfigs` must stay in this one file (lists concat), so
per-host widget differences are done by building `rightWidgets` with
`lib.optionals (hostName == "…") [ … ]` rather than a second `barConfigs`.

Per-host widgets: the **on-screen-keyboard toggle** (`oskToggle`, custom
plugin in `../../qml/osk-toggle/`), included on **killua only** (handheld, no
physical keyboard). It drives **Axidev OSK** through `axidev-osk-ctl`
(`toggle` on click, `status` polled for the icon colour); package, config and
ctl script live in `killua/axidev-osk/` (replaced wvkbd on 2026-12-21). It's a
custom plugin rather than a dankActions variant because dankActions hardcodes
its icon colour (`Theme.surfaceText`) and its `icon` must be a Material
Symbols name — emoji render blank.

**chrollo only: Colemak ↔ QWERTY pill** (`dankActions:variant_kbdlayout`).
Colemak on chrollo is **not** an xkb layout — it's a `keyd` remap of the
internal keyboard only (`chrollo/configuration.nix`, `colemak` attrset in the
`let`; external QMK boards do Colemak in firmware and stay xkb `us`). So DMS's
built-in `keyboard_layout_name` widget (cycles xkb layouts via `hyprctl
switchxkblayout`) can't toggle it. Instead the pill runs `kbd-layout`
(`writeShellApplication` in the same file, on the system PATH):
`toggle` identity-binds every Colemak key over keyd IPC (`keyd bind 'e=e' …`)
for QWERTY, or `keyd bind reset` back to the config's Colemak; `status` prints
the text shown on the pill (polled every 5s + after each click). Socket access:
`users.groups.keyd` + killua in it (keyd chgrps `/run/keyd.socket` to `keyd`
when the group exists). QWERTY is **temporary**: runtime binds die with the keyd process, so a reboot or
keyd restart returns to Colemak. The state file (`~/.cache/kbd-layout-qwerty`,
not `$XDG_RUNTIME_DIR` — that's wiped on logout while keyd keeps the binds)
stores `boot_id` + keyd MainPID, so the pill reads back correctly after either.
The capslock/esc/hyper keyd remap is untouched by the toggle.

Note: power-profile switching does **not** need a custom widget — the native
`battery` bar widget's popout (`quickshell/Modules/DankBar/Popouts/BatteryPopout.qml`,
also control-center `BatteryDetail.qml`) has a Power Saver / Balanced /
Performance button group that sets `PowerProfiles.profile` over ppd's D-Bus.

**AC-based auto-switch** is also native: `acProfileName`/`batteryProfileName`
in `lock-power.nix` (enum `""`=off, `"0"`=saver, `"1"`=balanced, `"2"`=perf) are
read by DMS `BatteryService.qml` `onIsPluggedInChanged` — on the plug/unplug
*event* it sets the matching profile. Currently `"2"` on AC / `"1"` on battery.
Because it only fires on the event (not continuously), a manual pick in the
popout holds until the next plug/unplug. The event handler is chrollo-relevant
only (laptop); killua has a battery too but its keys default to `""` unless set.
`chrollo/power.nix` seeds the same rule at boot (`power-profile-boot` reads
`/sys/class/power_supply/*/type=Mains online`), since DMS doesn't run its
handler at startup — the two share one rule so they never disagree.

## When you want to change X, open Y

| Topic | File | Owns |
|---|---|---|
| Module-level toggles, plugins, `clipboardSettings`, `session`, writable-settings wiring | `default.nix` | `enable`, `systemd.*`, `dgop.package`, `enableSystemMonitoring`, `enableVPN`, `enableDynamicTheming`, `enableAudioWavelength`, `enableCalendarEvents`, `enableClipboardPaste`, `managePluginSettings`, `clipboardSettings`, `session`, `plugins.<name>`, `dmsCheckClobber` / `dmsWritableSettings` activation |
| Theme / matugen / shape / motion / wallpaper visuals | `theme.nix` | `currentTheme*`, `matugen*` (scheme/runUser/targetMonitor only — templates live in `theming-templates.nix`), `popupTransparency`, `widgetBackgroundColor`, `widgetColorMode`, `controlCenterTileColorMode`, `buttonColorMode`, `radiusStrength`, `blurBorder*`, `*LayoutGapsOverride` / `*LayoutRadiusOverride` / `*LayoutBorderSize` (niri/hyprland/mango), `motionDuration`, `enableRippleEffects`, `modalDarkenBackground`, `wallpaperFillMode`, `blurredWallpaperLayer`, `blurWallpaperOnOverview`, `nightModeEnabled` |
| Top bar (`barConfigs` incl. **per-widget options**, music visualizer) | `bar.nix` | `barConfigs` (per-bar style + `left/center/rightWidgets`; widget objects carry their own options — `launcherButton` logo, `workspaceSwitcher` show*/workspace*/colors, `focusedWindow`, `clock` compact, `sysmon` metrics (CPU/mem pills), `controlCenterButton` status icons), `barElevationEnabled`, `showCpuTemp`, `showGpuTemp`, `appIdSubstitutions`, `centeringMode`, `scrollTitleEnabled`, `audioVisualizerEnabled`, `audioWheelScrollAmount`, `workspaceNameIcons` |
| Control-center popup (tile grid) | `control-center.nix` | `controlCenterColumns`, `controlCenterWidgets` (grid tiles with `w`/`h`/`small`/`col`/`row`) |
| Docks | `dock.nix` | `dockConfigs` (per-dock object: enabled, position, autoHide, iconSize, indicator, border, launcher logo, widgets…; currently one dock, **disabled**) |
| Spotlight / app launcher / overview | `launcher.nix` | `dankLauncherV2*`, `browserPickerViewMode`, `appPickerViewMode`, `sortAppsAlphabetically`, `appLauncherGridColumns`, `spotlightSectionViewModes`, `appDrawerSectionViewModes`, `closeOverviewOnWindowFocus`, `niriOverviewOverlayEnabled`, commented `overviewRows`/`Columns`/`Scale` |
| Greeter (login screen) | `greeter.nix` | `greeterRememberLast*`, `greeterEnableFprint`/`U2f`, `greeterUse24HourClock`, `greeterShowSeconds`, `greeterPadHours12Hour` |
| Notifications & OSD overlay | `notifications.nix` | `notification*` (popup, history, rules, timeouts), `osd*` |
| Lock screen + idle + power profile + power menu + updater | `lock-power.nix` | `lockScreenWidgetInstances` (clock/date/auth/notifications/status/power widgets), `lockScreenShowPowerActions`, `lockScreenShowProfileImage`, `lockScreenPowerOffMonitorsOnLock`, `lockScreenActiveMonitor`, `lockScreenInactiveColor`, `enableFprint`, `maxFprintTries`, `enableU2f`, `u2fMode`, `lockBeforeSuspend`, `loginctlLockIntegration`, `fadeToLock*`, `fadeToDpms*`, `lockAtStartup`, `ac*`/`battery*` profile timeouts + `batteryChargeLimit`, `powerActionConfirm`, `powerActionHoldDuration`, `powerMenuActions`/`DefaultAction`/`GridLayout`, `customPowerAction*`, `updater*` |
| GTK/Qt theming + per-app matugen template toggles | `theming-templates.nix` | `gtkThemingEnabled`, `qtThemingEnabled`, `syncModeWithPortal`, `terminalsAlwaysDark`, `runDmsMatugenTemplates`, `matugenTemplate*` (Gtk, Niri, Hyprland, Mangowc, Qt5ct, Qt6ct, Firefox, Pywalfox, ZenBrowser, Vesktop, Equibop, Ghostty, Kitty, Foot, Alacritty, Neovim, Wezterm, Dgop, Kcolorscheme, Vscode, Emacs, Zed) |
**matugen templates disabled on purpose:** `matugenTemplateKitty`, `matugenTemplateGtk`, `matugenTemplateQt5ct`, `matugenTemplateQt6ct` are `false` (plus `matugenTemplateNeovim`). Kitty/GTK/Qt configs are owned by nix as **read-only symlinks** to `/nix/store` (static `theming/palette.nix` + `theming/gtk.nix` + `theming/qt.nix`). DMS can't inject its `include`/`@import`/`color_scheme_path` lines into a read-only file, so with these on it just wrote orphaned sidecars (`~/.config/kitty/dank-theme.conf`, `gtk-{3,4}.0/colors.css`, `qt{5,6}ct/colors/matugen.conf`) that nothing references — the static palette wins at runtime regardless. Disabled to stop generating dead files. To make DMS actually win for one of these, drop the nix symlink for that app's config so DMS can own it.
| Fonts, notepad, sounds, icons, cursor | `fonts-sounds.nix` | `fontFamily`, `monoFontFamily`, `fontWeight`, `fontScale`, `notepad*`, `soundsEnabled`, `useSystemSoundTheme`, `sound{NewNotification,VolumeChanged,PluggedIn}`, `iconTheme`, `cursorSettings` (theme + size + per-compositor hide knobs) |
| Multi-monitor profiles, desktop widgets | `display.nix` | `displayNameMode`, `screenPreferences`, `showOnLastDisplay`, `displayProfiles`, `displayProfileAutoSelect`, `displayShowDisconnected`, `displaySnapToEdge`, `desktopWidgetInstances` (desktop clock / system monitor / … are entries here), `desktopWidgetGroups` |
| Time / weather units, network, GPU pick, plugin settings | `misc.nix` | `use24HourClock`, `showSeconds`, `padHours12Hour`, `useFahrenheit`, `windSpeedUnit`, `weatherEnabled`, `useAutoLocation`, `weatherLocation`/`Coordinates`, `clockDateFormat`, `lockDateFormat`, `networkPreference`, `launchPrefix`, `clipboardEnterToPaste`, `selectedGpuIndex`, `enabledGpuPciIds`, `builtInPluginSettings`, `launcherPluginVisibility`, `launcherPluginOrder` (no `configVersion` — see "Schema version") |

Not in `settings.json` any more (DMS moved them to `~/.local/state/dms/session.json` / `~/.cache/…/cache.json` as machine state): `*DevicePins`, `wifiNetworkPins`, `hyprlandOutputSettings`, `niriOutputSettings`, `activeDisplayProfile`, `desktopWidgetGridSettings`/`Positions`, `browserUsageHistory`, `filePickerUsageHistory`. Set them via `programs.dank-material-shell.session` if ever needed.

## How merging works

Each file does:

```nix
{
  programs.dank-material-shell.settings = {
    fontFamily = "Inter Variable";
    # ...
  };
}
```

The HM option `settings` is `pkgs.formats.json {}` typed — recursive `attrsOf`,
which the module system merges attribute-wise across files. This is why a key
must live in **exactly one** file (Nix raises a duplicate-definition error
otherwise) and why list values like `barConfigs` and `controlCenterWidgets` are
each in a single file (lists concatenate, which would produce nonsense).

## Adding a new key

1. Find the topic file from the table above. If you're not sure, `grep -rn
   <prefix>` inside this folder — every key currently in `settings.json` lives
   somewhere here.
2. Add the line. If the upstream default already matches the desired value,
   leave it as a comment so a future reader knows it exists.
3. After editing, run the verification block from the parent
   `hyprland/CLAUDE.md` ("DMS settings drift check") to confirm the built
   `settings.json` still matches your live one.

## Where the upstream truth lives

When you need to verify a key name, type, or default, browse the DMS source via
the flake input's store path. Resolve once per session with:

```bash
nix flake archive --json | python3 -c \
  "import json,sys; print(json.load(sys.stdin)['inputs']['dms']['path'])"
```

Then read:

- `quickshell/Common/SettingsData.qml` — every `settings.json` key (look for
  `property <type> <name>: <default>`).
- `quickshell/Common/SessionData.qml` — every `session.json` key.
- `core/internal/server/clipboard/types.go` — `clipboardSettings` (clsettings.json)
  schema.
- `distro/nix/options.nix` and `distro/nix/home.nix` — module-level options
  exposed to Nix.

## Things intentionally not configured here

- Readonly / probe-only QML state (`fprintdAvailable`, `gtkAvailable`,
  `qt5ctAvailable`, `available{Icon,Cursor}Themes`, `lock{Fingerprint,U2f}*`,
  …) — DMS sets these at runtime; writing them into `settings.json` does
  nothing.
- Bar widget list-model aliases (`dankBarLeftWidgetsModel` and friends) — those
  are populated from `barConfigs[*].leftWidgets`/`centerWidgets`/`rightWidgets`,
  which we already configure in `bar.nix`.
- Removed/renamed options that the HM module rejects via
  `mkRemovedOptionModule` / `mkRenamedOptionModule`:
  `enableBrightnessControl`, `enableColorPicker`, `enableClipboard`,
  `enableSystemSound`, `enableNightMode`, `default.settings`, `default.session`;
  and the rename `enableSystemd` → `systemd.enable`. Setting any of these
  raises an eval error.

## Verification (drift check)

Diff the live (possibly UI-edited) `settings.json` against the nix-generated one —
lists keys changed in the UI that aren't in nix yet:

```bash
RES=$(nix build --no-link --print-out-paths --impure --expr \
  '(builtins.getFlake (toString ./.)).homeManagerConfigurations.killua.activationPackage')
python3 -c "
import json
a = json.load(open('$HOME/.config/dms/settings.json'))
b = json.load(open('$RES/home-files/.config/dms/.nix/settings.json'))
diff = {k: (a.get(k), b.get(k)) for k in set(a) | set(b) if a.get(k) != b.get(k)}
print('IDENTICAL' if not diff else f'DIFFERS: {diff}')
"
```

Quick variant without a build (compares against the last-activated nix copy):
`diff <(jq -S . ~/.config/dms/.nix/settings.json) <(jq -S . ~/.config/dms/settings.json)`.

If this prints anything other than `IDENTICAL`, either the merge introduced a
drift or the UI changed keys — the diff names exactly which keys disagree.
