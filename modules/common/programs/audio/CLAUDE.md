# Audio Module

Home Manager module for audio tooling, PipeWire/WirePlumber configuration, Bluetooth audio, and Spotify (via spicetify-nix).

## Files

| File | Description |
|---|---|
| `default.nix` | Entry point; imports `shared.nix` and `spotify.nix` |
| `shared.nix` | Audio packages, user services, and PipeWire/WirePlumber XDG config drop-ins |
| `spotify.nix` | Spotify client configured through `spicetify-nix` with extensions, custom apps, snippets, and the Dribbblish theme (lunar color scheme) |

## Packages (shared.nix)

**Audio GUI:** pavucontrol, pwvucontrol, crosspipe, qpwgraph

**Audio CLI/TUI:** pamixer, playerctl, pulsemixer

**Bluetooth GUI:** blueman

**Earbud companion (Linux only):** `something-x` from the `something-x` flake input (`github:SoaOaoS/something-x`, follows our `nixpkgs` + `flake-utils`). GTK4 app + CLI (`something-x --battery`, `--anc off|on|transparency`, `--eq …`) for Nothing / CMF earbuds over RFCOMM. CMF Buds Pro 2 (model `B172`, resolved from the serial) gets CMF listening modes (Balanced/Rock/Electronic/Pop/Enhance Vocals/Classical/Custom) instead of the Nothing Ear EQ presets. Per-device profiles live in `~/.config/something-x/profiles.json`. Debug raw frames with `SOMETHING_X_DEBUG=1 something-x`. Upstream flake builds from `src = ./.` with a hardcoded version — no binary cache, small local Python build.

**Sony headphones (Linux only):** `sony-device-center` from `packages/sony-device-center/package.nix` (`github:marconvcm/sony-device-center`, pinned tag + hash — bump `version`/`hash` by hand). Chosen over the archived Plutoberth `SonyHeadphonesClient` (nixpkgs `sony-headphones-client`, protocol V1 only, no XM5) and the mos9527 fork (XM5 untested) because WH-1000XM5 is upstream's verified device. Installs `sony-device-center` (Qt6/QML GUI), `sonyctl` (CLI: `battery`, `anc on|off`, `ambient 1-20|off`, `eq …`, `dsee`, `info`) and `sonyd` (daemon). `shared.nix` defines + enables `systemd.user.services.sonyd` (`WantedBy=default.target`, restart on failure) — it owns the RFCOMM link, auto-reconnects with backoff, and serves `$XDG_RUNTIME_DIR/sony-device-center.sock` that the GUI and `sonyctl` use. The HM unit in `~/.config/systemd/user/` shadows the package's own `share/systemd/user/sonyd.service`. Gotcha: `sonyctl --direct` refuses to run while the daemon is reachable — `systemctl --user stop sonyd` first. `postPatch` drops the legacy ImGui `Client/` target (needs the imgui submodule + glfw) and turns upstream's `QUIET` dbus/libbluetooth lookups into hard errors, since upstream otherwise silently builds a binary with no Bluetooth. Local C++/Qt build on every nixpkgs bump (no cache).

## User Services (shared.nix)

- `mpris-proxy` -- Exposes MPRIS controls over Bluetooth (AVRCP)
- `playerctld` -- Daemon for `playerctl` to track the active media player
- `sonyd` (Linux only) -- Sony Device Center daemon for the Sony headphones; see "Sony headphones" above

`blueman-applet` is **not** managed by Home Manager here. The `blueman` package ships its own user unit with `ExecStart=`, and `services.blueman-applet.enable = true` adds a drop-in that re-declares `ExecStart=` without first clearing it -- systemd then refuses the unit ("Service has more than one ExecStart= setting"). Instead, the applet is launched by Hyprland's `exec-once` in `modules/common/programs/desktop/hyprland/execs.nix`.

## PipeWire / WirePlumber Configuration (shared.nix)

All config is written as XDG config drop-ins under `~/.config/pipewire/` and `~/.config/wireplumber/`, so it works on both NixOS and Arch.

- **PipeWire core** -- 48 kHz default rate (allows 44.1/96 kHz), quantum 1024 (min 512, max 2048), real-time scheduling (nice -11, rt prio 88).
- **PulseAudio bridge** -- Per-application latency rules: browsers/Electron get 1024/48000; gaming processes (Steam, Gamescope, Wine/Proton) get 512/48000.
- **JACK bridge** -- 256/48000 latency, short names, monitor merging enabled. On chrollo/killua `services.pipewire.jack.enable` is commented out (deprecated upstream — global `LD_LIBRARY_PATH` impurity); JACK apps run via `pw-jack <app>` from `pipewire.jack` (in each host's `environment.systemPackages`).
- **Bluetooth (WirePlumber)** -- Enables SBC-XQ, hardware volume, native HFP/HSP backend, auto-switch to HSP/HFP on mic request, preferred codec order (LDAC > aptX HD > aptX > aptX LL > AAC > SBC-XQ > SBC > FastStream > LC3plus > LC3). A separate rule auto-connects `a2dp_sink` and enables hardware volume on `hfp_ag`/`hsp_ag`/`a2dp_sink` for all BlueZ cards.
- **`audio.bluetooth.enableMsbc`** (option, default `true`) -- Toggles `bluez5.enable-msbc`. Originally added because mSBC stopped working after the nixpkgs bump that brought pipewire 1.6.x — wireplumber logged `failed to get HFP codec 2` and HFP refused to register, so the option defaulted off on killua. The real root cause was *not* a Lunar Lake firmware bug. pipewire 1.6 rewrote codec gating: `device_supports_codec` in `bluez5-dbus.c` hardcodes SBC/CVSD/LC3 as always-on but every other codec — including mSBC — must be listed in the `bluez5.codecs` config dict, otherwise `spa_bt_get_hfp_codec(id=2)` returns null and HFP fails. pipewire 1.4 didn't have this filter, so the previous `bluez5.codecs` list (A2DP codecs only) used to be enough. The shared codec list now explicitly includes `msbc cvsd lc3_swb`, so `enable-msbc=true` actually takes effect again. If HFP still fails on a specific controller (codec 2 error after this fix), flip back to `false` per-host — CVSD narrowband stays as the working fallback. The oFono backend isn't a workable alternative — nixpkgs ofono 2.x is built without the `hfp_ag_bluez5` / `hfp_hf_bluez5` plugins.
- **ALSA tuning** -- Period size 1024, headroom 1024, resample quality 10, suspend disabled. HDMI and loopback outputs are hidden.

## Spotify (spotify.nix)

Uses the `spicetify-nix` flake input. Enabled extensions: adblock, hidePodcasts, shuffle+. Custom apps: newReleases, ncsVisualizer. Snippets: rotatingCoverart, pointer. Theme: Dribbblish (lunar).

## Integration

`default.nix` is imported by `modules/common/programs.nix`, which aggregates all per-program Home Manager modules for cross-platform use.
