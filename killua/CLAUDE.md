# killua — MSI Claw 8 AI+ (Lunar Lake) NixOS host

Handheld NixOS system config on Jovian-NixOS + CachyOS `deckify` kernel (7.3.x). System and Home Manager are separate switches (`nix_switch`). Hardware: Core Ultra 7 258V, Arc 140V (xe driver), BE201 CNVi Wi-Fi (`8086:a840`), BIOS `E1T52IMS.*`, EC `1T52EMS1.*`.

## Files

| File | Purpose |
|---|---|
| `configuration.nix` | Entry point: imports, kernel, networking, desktops (Plasma + Hyprland), audio, BT, scx-loader (scx_lavd), nix settings |
| `hardware-configuration.nix` | Generated; don't edit |
| `boot.nix` | GRUB (EFI) + Windows chainload entry |
| `intel-gpu.nix` | xe in initrd, VA-API/QSV/OpenCL, Intel env vars, X11 panel rotation |
| `handheld-tweaks.nix` | CachyOS-Handheld port: sysctl, kernel params, HID modules, memlock, logind, PipeWire quantum (nix-gaming `pipewireLowLatency`, quantum 256), WirePlumber headroom, LED/HID udev, Plasma handheld defaults |
| `power.nix` | thermald off, `claw-tdp` RAPL tool, charge limit (100 % = effectively off), post-resume fixups |
| `scripts/claw-tdp.sh` | PL1/PL2/Tau via `intel-rapl:0` MSR zone; presets, `reset`, `resume-fix` |
| `wifi-fix.nix` | D3cold off for the Wi-Fi + module unload/reload around suspend |
| `hhd.nix` | Handheld Daemon — **kept disabled** (conflicts with InputPlumber → EBUSY freeze) |
| `gaming/default.nix` | Steam (+ Proton-GE, proton-cachyos, extest), Jovian Steam UI, greetd session dispatcher, InputPlumber 0.86.1 override, lsfg-vk, Sunshine, gaming packages |
| `gaming/decky.nix` | Jovian Decky Loader + declarative plugins (incl. self-packaged SimpleDeckyTDP) |
| `gaming/scripts/` | Session switch / dispatch / steamos-session-select scripts |
| `home.nix` | Standalone HM: cross-platform modules, steam-config-nix, Decky CEF flag file, RetroDECK flatpak, Axidev OSK on-screen keyboard + `axidev-osk-ctl` (wvkbd override commented out, kept for rollback) |
| `axidev-osk/` | Axidev OSK package, patches (multi-touch + space trackpad; wvkbd-style bottom dock with reserved space), flat Lua config, `axidev-osk-ctl` → [`axidev-osk/CLAUDE.md`](axidev-osk/CLAUDE.md) |
| `wvkbd-column.py` | **Unused since 2026-12-21** (wvkbd disabled). wvkbd `postPatch` helper: prepends a narrow action column (`COL` = 6 % of width) to every layout in `layout.mobintl.h` — `✕` Hide in row 1, `Pad` below. Column key width = `COL/(1-COL) × row length` because wvkbd scales each row to full width independently. Add buttons via `COLUMN_KEYS` (one per row, top-down). Needed in fullscreen where the DMS bar toggle is hidden |
| `bluez5-ldac-pin.nix` | Disabled LDAC fallback pin (see memory) |

## One owner per knob (dedupe rules)

- **Scheduler**: `services.scx-loader` (scx_lavd). Jovian's own `scx.service` is `mkForce`d off — two sched_ext loaders race.
- **zram / earlyoom / gaming sysctls** (`vm.max_map_count`, `tcp_fin_timeout`, `split_lock_mitigate`): from Jovian (`jovian.steamos.enableZram/EnableEarlyOOM/enableSysctlConfig`). Don't repeat them in `handheld-tweaks.nix`.
- **Kernel cmdline**: `jovian.steamos.enableDefaultCmdlineConfig = false` (its amdgpu/amd_iommu params are Steam Deck only); `audit=0`, `log_buf_len`, `ttm.pages_min` live in `handheld-tweaks.nix`.
- **Input**: InputPlumber (Jovian-enabled, package overridden to 0.86.1 for hid-msi features). HHD off. `xpad` preloaded (xinput mode). `hid-msi` autoloads.
- **TDP**: `claw-tdp` and SimpleDeckyTDP both write `intel-rapl:0` limits (last writer wins). Steam's TDP slider (steamos-manager) is a no-op on this model — mainline has no firmware-attribute TDP for it yet. Firmware leaves MSR PL1 at 200 W (EC caps), so lower writes bite. MMIO RAPL zone returns ENODATA.
- **Thermal/EPP**: power-profiles-daemon (enabled by Plasma 6, driven by steamos-manager). thermald off (would rewrite RAPL limits). intel-lpmd not used (overlaps scx_lavd).
- **Steam package**: `programs.steam.package` is `mkForce`d to Jovian's steam with extest `LD_PRELOAD` (32- and 64-bit) — Steam Input cursor/keyboard emulation on Hyprland. Don't also set `programs.steam.extest.enable`.

## Freeze-mitigation history

C-state limits (`intel_idle.max_cstate=0`, `processor.max_cstate=1`) and `kernel.io_uring_disabled=2` were disabled 2026-12-20 alongside BIOS `.114` + kernel 7.3.9; they're commented in `handheld-tweaks.nix` with re-enable order (io_uring first). NMI watchdog off, `oops=panic`/`panic=10` and pstore archiving stay.

## Gotchas

- Wi-Fi D3cold rule used the discrete BE200 ID `0x272b` and never matched; fixed to `0xa840`. Reload services kept until confirmed unnecessary.
- `charge_control_end_threshold` reads `0` on BIOS `10D`; if charging ignores a sub-100 % `chargeLimit` after the BIOS update, the firmware doesn't honour it.
- Decky plugin dir is a store symlink — install plugins in `gaming/decky.nix`, not Decky's store. `decky-plugins` flake input is temporary (Jovian PR #500).
- InputPlumber bump: change `version`, `src` hash and `cargoHash` together (use `lib.fakeHash` to get the cargo hash).
- `proton-cachyos-bin_x86_64_v3` (chaotic) — attr was renamed from `proton-cachyos_x86_64_v3`.
- Sunshine `autoStart = false` (battery): `systemctl --user start sunshine`.

## Integration

`flake.nix` → `nixosConfigurations.killua` (modules: `killua/configuration.nix`, quadlet-nix, Jovian, `decky-plugins`, nix-gaming `pipewireLowLatency`, Determinate, nix-cachyos-kernel overlay) and `homeManagerConfigurations.killua` (`killua/home.nix`).
