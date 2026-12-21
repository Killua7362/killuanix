# Power / thermal / battery for the MSI Claw 8 AI+ (Lunar Lake)
#
# Daemon stack (one owner per knob):
#   - power-profiles-daemon — EPP / platform profile (enabled by Plasma 6;
#     steamos-manager drives it from the Steam QAM). 0.30 auto-retunes
#     intel_pstate on battery.
#   - scx_lavd (scx-loader, configuration.nix) — core compaction / scheduling.
#   - claw-tdp + SimpleDeckyTDP — package power limits via intel-rapl MSR.
#   - thermald OFF: on Lunar Lake it mostly duplicates firmware/EC thermal
#     control, and its passive cooling rewrites the same RAPL limits claw-tdp /
#     SimpleDeckyTDP set, so the three would fight.
#   - intel-lpmd NOT enabled: its cgroup/cpuset LP-core steering overlaps with
#     scx_lavd's own core compaction (two policies moving the same tasks).
{
  lib,
  pkgs,
  ...
}: let
  # Stop charging at this percentage. Mainline has no MSI charge-limit driver
  # for this model; the generic ACPI `charge_control_end_threshold` file is
  # exposed but read back 0 on BIOS 10D. If the battery still charges past
  # this after the BIOS update, the firmware ignores it — drop the block.
  chargeLimit = 100;

  claw-tdp = pkgs.writeShellApplication {
    name = "claw-tdp";
    runtimeInputs = [pkgs.coreutils];
    text = ''
      exec ${pkgs.bash}/bin/bash ${./scripts/claw-tdp.sh} "$@"
    '';
  };
in {
  services.thermald.enable = false;

  environment.systemPackages = [claw-tdp];

  services.udev.extraRules = ''
    # Let wheel users set PL1/PL2/Tau without root (claw-tdp, desktop tools).
    ACTION=="add", SUBSYSTEM=="powercap", KERNEL=="intel-rapl:0", RUN+="${pkgs.coreutils}/bin/chgrp wheel /sys%p/constraint_0_power_limit_uw /sys%p/constraint_1_power_limit_uw /sys%p/constraint_0_time_window_us", RUN+="${pkgs.coreutils}/bin/chmod g+w /sys%p/constraint_0_power_limit_uw /sys%p/constraint_1_power_limit_uw /sys%p/constraint_0_time_window_us"

    # Battery charge limit.
    ACTION=="add", SUBSYSTEM=="power_supply", KERNEL=="BAT1", ATTR{charge_control_end_threshold}="${toString chargeLimit}"
  '';

  # Snapshot the firmware PL1/PL2 at boot so `claw-tdp reset` can restore them.
  systemd.services.claw-tdp-snapshot = {
    description = "Snapshot firmware RAPL limits for claw-tdp reset";
    wantedBy = ["multi-user.target"];
    after = ["systemd-modules-load.service"];
    unitConfig.ConditionPathExists = "/sys/class/powercap/intel-rapl:0";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${lib.getExe claw-tdp} snapshot";
    };
  };

  # After resume: re-apply the charge limit (EC may reset it) and run the
  # Lunar Lake 400 MHz-after-long-s2idle workaround (RAPL Tau reset).
  systemd.services.claw-resume = {
    description = "MSI Claw post-resume fixups";
    after = ["suspend.target" "hibernate.target" "hybrid-sleep.target" "suspend-then-hibernate.target"];
    wantedBy = ["suspend.target" "hibernate.target" "hybrid-sleep.target" "suspend-then-hibernate.target"];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = [
        "-${pkgs.bash}/bin/bash -c 'echo ${toString chargeLimit} > /sys/class/power_supply/BAT1/charge_control_end_threshold'"
        "-${lib.getExe claw-tdp} resume-fix"
      ];
    };
  };
}
