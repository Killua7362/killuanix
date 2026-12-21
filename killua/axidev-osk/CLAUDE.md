# Axidev OSK (killua on-screen keyboard)

[Axidev OSK](https://github.com/axide-dev/axidev-osk) replaced wvkbd on killua on 2026-12-21. It's a PySide6 keyboard with its whole layout and behaviour in Lua, and it types through `/dev/uinput`, so it reaches terminals, XWayland and games. It isn't in nixpkgs, so it's built here. killua only; the wiring lives in `../home.nix`.

## Files

| File | Purpose |
|---|---|
| `package.nix` | Builds `axidev-osk` (pinned commit, 0.21.0+) plus its native `axidev-io` Python extension. The C library is a git submodule upstream, with an SSH URL, so it's fetched separately and copied into place in `postUnpack`. Qt env (`QT_PLUGIN_PATH` with layer-shell-qt) goes through `makeWrapperArgs`, because the entry point is a Python script, not ELF |
| `patches/touch-input.patch` | Local patch to `components/button/widget.py`, `nodes/kinds.py` and `nodes/registry.py`. See *Touch patch* |
| `patches/dock.patch` | Local patch to `windows/overlay/always_on_top.py` (applied after touch-input). See *Dock patch* |
| `config.lua` | Config, live-symlinked to `~/.config/axidev-osk/config.lua`. Starts from the bundled keyboard and adds the action column, the stdin IPC handlers and a flat wvkbd-style theme. Removes hot corners, the pointer glow, the Ghost key and the title bar, and pins opacity to 1 |
| `axidev-osk-ctl.sh` | Body of `axidev-osk-ctl` (a `writeShellApplication` in `home.nix`): `show`, `hide`, `toggle` (the default), `status` (`off`, `shown` or `hidden`), `quit` |

## IPC (no patch)

Axidev has no show/hide command. Its root config option `stdio = "text"` turns each stdin line into a `stdio.received` event, and `stdio.send` writes stdout lines. `axidev-osk-ctl` uses that:

- It starts the app with stdin opened read-write on the FIFO `$XDG_RUNTIME_DIR/axidev-osk/in`, so stdin never hits EOF.
- stdout goes to `.../state`; the config writes `shown` or `hidden` on every `window.state_changed` of the keyboard, and `status` reads the last line.
- The app log goes to `.../log`.
- The app is launched with `setsid`, so it survives the DMS pill's short-lived shell.
- The process name is `axidev-osk` (set through `prctl`), which `pgrep -x` matches.

## Dock patch

- Turned on by environment variables, which `axidev-osk-ctl` exports with defaults:
  - `AXIDEV_OSK_DOCK=bottom`
  - `AXIDEV_OSK_DOCK_HEIGHT=300` (logical px)
  - `AXIDEV_OSK_DOCK_TITLE` (default `axidev OSK`)
- The window with that title is anchored bottom, left and right with no margins (full width, like wvkbd), and its layer-shell exclusion zone is its real height, so windows shrink above it.
- Hyprland drops the reservation when the keyboard is hidden.
- Moving and resizing are ignored while docked.
- Prompts and other windows have other titles, so they keep floating.
- Qt never shrinks the window below its content's minimum height. That's why the action column's scroll has `min_height = 32`, so the column's full length doesn't set the dock height.
- To change the height: `AXIDEV_OSK_DOCK_HEIGHT=360 axidev-osk-ctl show`, after a quit if it's already running. For a permanent change, edit the default in `axidev-osk-ctl.sh`.

## Theme

The `wvkbd` theme in `config.lua` is the only one offered, so it's also the fallback for any saved theme id:

- Colours: black window, `#2d2d2d` keys, `#646464` for pressed or latched keys, white text.
- `FLAT_QSS` is appended after the bundled rules and removes gradients, borders, rounded corners and hover changes.
- The window's `opacity` is fixed at 1.0, ignoring the saved opacity setting, which the settings strip still shows but which no longer has an effect.

## Touch patch

- **Multi-touch:** every `Button` sets `WA_AcceptTouchEvents` and handles `TouchBegin`/`End` itself, emitting `pressed`/`released`/`clicked`. Qt delivers each finger to the widget it landed on, so one finger can hold Ctrl while another taps C. Without this, Qt only synthesizes a mouse event for the first finger.
  - This depends on buttons being `NoFocus`, which upstream already sets; a FocusOut would release a held button.
- **Scrolling:** a touch inside a scroll area (the action column, dropdowns) that moves 10 px or more vertically cancels the press, without emitting `released`, and scrolls instead. Those buttons act on release, so nothing fires.
- **Space-bar trackpad:**
  - Applies to nodes named in `AXIDEV_OSK_TRACKPAD_KEYS` (default `key:SPCE,key:Space`).
  - Their press is deferred. Moving 16 px or more turns the drag into arrow taps (14 px per Left/Right step, 28 px per Up/Down step), posted as `keyboard.tap` actions through the new `NodeBuilder.act`. A press that doesn't move is an ordinary Space press and release.
  - Works with touch and with the left mouse button.
  - Holding Space no longer auto-repeats.
- Tested headless with `QTest` touch sequences (two-finger hold, space tap, space drag); not yet tried on the real touchscreen.

## Config notes

- **Action column:** edit `ACTIONS` in `config.lua`. Each entry is `{ id, label, on_release }`; helpers are `tap(key, mods)` for key combos and `run(argv)` to spawn a detached process (`hyprctl dispatch …`, scripts).
  - The column is an `axidev_osk.scroll` outside the key grid, so it doesn't change when the layout or shift state does.
- After editing: run `axidev-osk check` (it explores every button and event without starting the UI), then `axidev-osk-ctl quit && axidev-osk-ctl show`.
- Key and modifier names must be axidev_io's official spelling (`Ctrl`, `Shift`, `C`, `Left`); `check` flags anything else.
- Key repeat is built in: held keys stay down on the uinput device, so the compositor repeats them.
- **uinput access:** the `uaccess` udev tag (`../handheld-tweaks.nix` and Steam's rules) gives the session user an ACL on `/dev/uinput`, so `axidev-osk linux setup-permissions` isn't needed.
- The window is a layer surface on the overlay layer (namespace `window`), docked by `dock.patch`. Unset `AXIDEV_OSK_DOCK` to get the upstream floating window back; the title bar is turned off in `config.lua`, so turn `window.chrome` back on too.

## Not covered

- Word prediction, the number pad for number fields, and auto-show on focus aren't possible: Axidev types through uinput and never sees text fields.
- Lock screen: the upstream lock-screen integration is Plasma only; hyprlock is untested.
- The upstream login-screen integration is `axidev-osk linux setup-greeter` (greetd, LightDM or Plasma); it isn't wired here.
- Controller stick as a mouse: use `antimicrox`, already in `home.packages`.

## Integration

`../home.nix` puts `axidev-osk` and `axidev-osk-ctl` in `home.packages` and sets `xdg.configFile."axidev-osk/config.lua"` (an out-of-store symlink). The DMS bar pill `oskToggle` (`modules/common/programs/desktop/qml/osk-toggle/`, killua only through `hyprland/dms/bar.nix`) calls `axidev-osk-ctl toggle` and polls `status`. The old wvkbd override is commented out in `home.nix` (rollback: `../wvkbd-column.py`, `DotFiles/scripts/v1/wvkbd-toggle.sh`).
