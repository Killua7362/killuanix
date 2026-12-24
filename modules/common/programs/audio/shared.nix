{
  config,
  pkgs,
  lib,
  inputs,
  ...
}: let
  isLinux = pkgs.stdenv.hostPlatform.isLinux;
  # Sony Device Center — Sony WH/WF companion (WH-1000XM5 verified):
  # GUI + `sonyctl` CLI + `sonyd` daemon. Local build, no cache.
  sonyDeviceCenter = pkgs.callPackage ../../../../packages/sony-device-center/package.nix {};
in {
  options.audio.bluetooth.enableMsbc = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Whether to enable mSBC (16 kHz wideband) for HFP/HSP headset calls.
      Disable on hosts where the native HFP backend can't open an mSBC SCO
      transport (observed on the Intel Lunar Lake BT controller — "failed
      to get HFP codec 2"), which leaves HFP unregistered. With this off,
      HFP falls back to CVSD (8 kHz narrowband) and the profile activates
      cleanly. Most controllers handle mSBC fine, so the default is true.
    '';
  };

  config = {
    # ╔══════════════════════════════════════════════════════════════════╗
    # ║  User Packages (managed by Home Manager on BOTH systems)         ║
    # ╚══════════════════════════════════════════════════════════════════╝
    home.packages = with pkgs;
      [
        # Audio GUI tools
        pavucontrol # PulseAudio-compatible GTK mixer
        pwvucontrol # PipeWire-native volume control
        crosspipe # PipeWire patchbay (visual node graph)
        qpwgraph # Alternative Qt-based patchbay

        # Audio CLI tools
        pamixer # CLI volume control
        playerctl # MPRIS media player control
        pulsemixer # TUI mixer

        # Bluetooth GUI
        blueman # Bluetooth manager + applet
      ]
      # Something X — Nothing / CMF earbuds companion (battery, ANC, listening
      # modes over RFCOMM; CMF Buds Pro 2 = B172). Flake input, Linux only.
      ++ lib.optionals isLinux [
        inputs.something-x.packages.${pkgs.stdenv.hostPlatform.system}.default
        sonyDeviceCenter
      ];

    # ╔══════════════════════════════════════════════════════════════════╗
    # ║  User Services (Home Manager managed, both systems)              ║
    # ╚══════════════════════════════════════════════════════════════════╝
    # NOTE: do NOT enable `services.blueman-applet` here. The blueman package
    # already ships its own user unit (share/systemd/user/blueman-applet.service)
    # with `ExecStart=`, and the HM module's drop-in adds a second `ExecStart=`
    # without first clearing it, which systemd refuses ("Service has more than
    # one ExecStart= setting"). The applet is launched by Hyprland's exec-once
    # instead (modules/common/programs/desktop/hyprland/execs.nix).
    services.mpris-proxy.enable = true;
    services.playerctld.enable = true;

    # sonyd — Sony Device Center daemon: owns the RFCOMM link to the Sony
    # headphones, reconnects on its own, and serves a local IPC socket that
    # the GUI and `sonyctl` talk to. Full unit here (not the package's
    # share/systemd/user copy) so it gets enabled; ~/.config wins over it.
    systemd.user.services.sonyd = lib.mkIf isLinux {
      Unit = {
        Description = "Sony Device Center daemon (Sony headphones over Bluetooth)";
        Documentation = "https://github.com/marconvcm/sony-device-center";
        After = ["dbus.socket"];
      };
      Service = {
        Type = "simple";
        ExecStart = "${sonyDeviceCenter}/bin/sonyd";
        Restart = "on-failure";
        RestartSec = 3;
      };
      Install.WantedBy = ["default.target"];
    };

    # ╔══════════════════════════════════════════════════════════════════╗
    # ║  PipeWire Config (drop-ins in ~/.config/pipewire/)               ║
    # ║  Works on both Arch and NixOS — user-level overrides             ║
    # ╚══════════════════════════════════════════════════════════════════╝
    xdg.configFile = {
      # ── PipeWire Core ─────────────────────────────────────────────
      "pipewire/pipewire.conf.d/99-custom.conf".text = ''
        context.properties = {
            default.clock.rate            = 48000
            default.clock.allowed-rates   = [ 44100 48000 96000 ]
            default.clock.quantum         = 1024
            default.clock.min-quantum     = 512 # switch to 32 for lower latency
            default.clock.max-quantum     = 2048
            default.clock.force-quantum   = 0
        }

        context.modules = [
            {   name = libpipewire-module-rt
                args = {
                    nice.level   = -11
                    rt.prio      = 88
                    rt.time.soft = -1
                    rt.time.hard = -1
                }
                flags = [ ifexists nofail ]
            }
        ]
      '';

      # ── PulseAudio Bridge ─────────────────────────────────────────
      "pipewire/pipewire-pulse.conf.d/99-custom.conf".text = ''
        pulse.properties = {
            server.address = [ "unix:native" ]
        }

        pulse.rules = [
            {
                # Browsers & Electron apps (Discord, Slack, etc.)
                matches = [
                    { application.process.binary = "~firefox|chromium|chrome|electron.*|Discord|slack" }
                ]
                actions = {
                    update-props = {
                        pulse.min.req     = 1024/48000
                        pulse.min.quantum = 1024/48000
                    }
                }
            }
            {
                # Gaming — lower latency
                matches = [
                    { application.process.binary = "~steam|gamescope|wine.*|proton.*" }
                ]
                actions = {
                    update-props = {
                        pulse.min.req     = 512/48000
                        pulse.min.quantum = 512/48000
                    }
                }
            }
        ]
      '';

      # ── JACK Bridge ───────────────────────────────────────────────
      "pipewire/pipewire-jack.conf.d/99-custom.conf".text = ''
        jack.properties = {
            rt.prio             = 88
            node.latency        = 256/48000
            jack.short-name     = true
            jack.merge-monitor  = true
            jack.show-monitor   = true
            jack.filter-name    = false
            jack.locked-process = true
        }
      '';

      # ── WirePlumber: Bluetooth ────────────────────────────────────
      "wireplumber/wireplumber.conf.d/50-bluez-config.conf".text = ''
        monitor.bluez.properties = {
            bluez5.enable-sbc-xq    = true
            bluez5.enable-msbc      = ${lib.boolToString config.audio.bluetooth.enableMsbc}
            bluez5.enable-hw-volume = true
            bluez5.hfphsp-backend   = "native"

            bluez5.roles = [
                a2dp_sink a2dp_source
                bap_sink bap_source
                hsp_hs hsp_ag
                hfp_hf hfp_ag
            ]

            bluez5.codecs = [
                ldac
                aptx_hd aptx aptx_ll aptx_ll_duplex
                aac
                sbc_xq sbc
                faststream faststream_duplex
                lc3plus_h3 lc3
                # HFP codecs — pipewire 1.6 unified codec gating through this
                # `bluez5.codecs` dict (see bluez5-dbus.c device_supports_codec).
                # SBC / CVSD / LC3 are hardcoded always-on in that switch, but
                # mSBC and LC3-SWB must be listed here explicitly or
                # `spa_bt_get_hfp_codec(id=2)` returns null and HFP fails with
                # "failed to get HFP codec 2". Pipewire 1.4 didn't have this
                # filter — bumping to 1.6 silently broke mSBC on every host
                # with a curated codec list (Apr 2026 regression).
                msbc cvsd lc3_swb
            ]
        }
      '';

      # ── WirePlumber: Bluetooth auto-switch ────────────────────────
      "wireplumber/wireplumber.conf.d/50-bluez-autoswitch.conf".text = ''
        wireplumber.settings = {
            # When an app requests a microphone (e.g. Google Meet, Discord),
            # automatically switch BT headset from A2DP (music) to
            # HSP/HFP (voice) profile
            bluetooth.autoswitch-to-headset-profile = true
        }

        wireplumber.profiles = {
            main = {
                monitor.bluez.seat-monitoring = required
            }
        }
      '';

      "wireplumber/wireplumber.conf.d/52-bluetooth-nrec.conf".text = ''
        monitor.bluez.rules = [
          {
            matches = [
              {
                device.name = "~bluez_card.*"
              }
            ]
            actions = {
              update-props = {
                bluez5.auto-connect  = [ a2dp_sink ]
                bluez5.hw-volume     = [ hfp_ag hsp_ag a2dp_sink ]
              }
            }
          }
        ]
      '';

      # ── WirePlumber: ALSA tuning ──────────────────────────────────
      "wireplumber/wireplumber.conf.d/50-alsa-config.conf".text = ''
        monitor.alsa.rules = [
            {
                matches = [ { node.name = "~alsa_output.*" } ]
                actions = {
                    update-props = {
                        api.alsa.period-size            = 1024
                        api.alsa.headroom               = 1024
                        resample.quality                = 10
                        session.suspend-timeout-seconds  = 0
                        channelmix.normalize            = false
                        channelmix.mix-lfe              = false
                    }
                }
            }
            {
                matches = [ { node.name = "~alsa_input.*" } ]
                actions = {
                    update-props = {
                        api.alsa.period-size            = 1024
                        api.alsa.headroom               = 1024
                        resample.quality                = 10
                        session.suspend-timeout-seconds  = 0
                    }
                }
            }
            # ── Hide HDMI outputs ──
            {
                matches = [
                    { node.name        = "~alsa_output.*hdmi.*" }
                    { node.description = "~.*HDMI.*" }
                ]
                actions = {
                    update-props = {
                        node.disabled = true
                    }
                }
            }
            # ── Hide Loopback outputs ──
            {
                matches = [
                    { node.name        = "~alsa_output.*[Ll]oopback.*" }
                    { node.description = "~.*[Ll]oopback.*" }
                ]
                actions = {
                    update-props = {
                        node.disabled = true
                    }
                }
            }
        ]
      '';
    };
  };
}
